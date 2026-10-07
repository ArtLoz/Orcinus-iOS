// Port of :domain PlateUseCases.kt of the Android version: PlacePlateObjectsUseCase.

import CoreConcurrency
import CoreModel
import Synchronization

/// OrientJob and ArrangeJob: OrcaSlicer places several objects of the plate at
/// once. A job starts from settled placements; the objects it places stand
/// where they were until it answers, and the plate cannot be sliced meanwhile.
/// The answer applies to every object that still stands where it stood when the
/// job began, so an object the user moved or deleted meanwhile keeps the user's
/// change. G-code sliced before no longer applies once an object moved.
///
/// While ArrangeJob, OrientJob or FillBedJob runs, the plate shows its progress
/// as its notification does (NotificationProgressIndicator), and [cancel] is
/// the notification's Cancel. Judging the fit for another printer is no job.
public final class PlacePlateObjectsUseCase: Sendable {
    private let placeModels: PlaceModelsUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    /// The number of the last job, which its Cancel names.
    private let jobs = Atomic<Int64>(0)

    /// The number of the job that runs; 0 while none runs.
    private let running = Atomic<Int64>(0)

    public init(placeModels: PlaceModelsUseCase, repository: any PlateRepository, applicationScope: AppScope) {
        self.placeModels = placeModels
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// Worker::cancel() of the job that runs: it stops and its finalize() places nothing.
    public func cancel() {
        let job = running.load(ordering: .sequentiallyConsistent)
        if job != 0 { placeModels.cancel(job) }
    }

    /// [skipLockedPlates] off when the job works on the current plate alone
    /// (OrientJob's prepare_partplate()), which leaves no plate out.
    public func callAsFunction(_ asked: PlateManipulation, skipLockedPlates: Bool = true) {
        start(asked, skipLockedPlates: skipLockedPlates) { $0 }
    }

    /// EnginePlateSync: the engine knows [plate], which the state takes, and in
    /// the same step the objects start being judged against the build volume of
    /// the current plate, so the plate never looks settled before they are.
    public func judgeOn(_ plate: EnginePlate) {
        start(.updatePrintVolume, skipLockedPlates: true) { state in
            guard EnginePlate(index: state.currentPlate, count: state.plates.count) == plate && state.enginePlate != plate else { return nil }
            var judged = state
            judged.enginePlate = plate
            return judged
        }
    }

    /// Starts the job on the state [settle] makes of the plate's; nothing changes when it makes none.
    private func start(_ asked: PlateManipulation, skipLockedPlates: Bool, settle: (PlateState) -> PlateState?) {
        var request: ([PlateObject], Set<ScenePath>, SlicingProfileSelection)?
        var manipulation = asked
        let kind = asked.job()
        let job = kind != nil ? jobs.wrappingAdd(1, ordering: .sequentiallyConsistent).newValue : 0
        repository.update { current in
            request = nil
            guard let state = settle(current) else { return }
            let locked = skipLockedPlates ? state.lockedPlates() : []
            // The plates' wipe towers, which arranging keeps clear of.
            let plateSettings = state.partPlates().map { $0.settings }
            switch asked {
            case .autoOrient(var autoOrient):
                autoOrient.lockedPlates = locked
                manipulation = .autoOrient(autoOrient)
            case .arrange(var arrange):
                arrange.lockedPlates = locked
                arrange.plateSettings = plateSettings
                manipulation = .arrange(arrange)
            case .arrangePlate(var arrangePlate):
                arrangePlate.lockedPlates = locked
                arrangePlate.plateSettings = plateSettings
                manipulation = .arrangePlate(arrangePlate)
            case .fillBed(var fillBed):
                fillBed.lockedPlates = locked
                fillBed.plateSettings = plateSettings
                manipulation = .fillBed(fillBed)
            case .updatePrintVolume:
                manipulation = asked
            }
            guard !state.busy, let profiles = state.profiles, !state.objects.isEmpty, !state.objects.contains(where: { $0.placing }) else {
                current = state
                return
            }
            // ArrangeJob and OrientJob warn when the locked plates leave them nothing to work on.
            if let warning = state.lockedWarning(asked, locked) {
                var warned = state
                warned.problem = PlateProblem(kind: warning)
                current = warned
                return
            }
            let targets = manipulation.targets(state.objects)
            request = (state.objects, targets, profiles)
            // The jobs take "Arrange" and "Orient"; judging the fit for another printer changes no placement.
            var placing = manipulation == .updatePrintVolume ? state : state.recorded()
            placing.objects = state.objects.map { target in
                if !targets.contains(target.mesh) { return target }
                return target.withInstances(
                    target.instances.map { instance in
                        var copy = instance
                        copy.placing = true
                        return copy
                    }
                )
            }
            current = kind.map { placing.startingJob($0, job) } ?? placing
        }
        guard let request else { return }
        let (plate, targets, profiles) = request
        if kind != nil { running.store(job, ordering: .sequentiallyConsistent) }
        applicationScope.launch { [manipulation] in
            let progress: (@Sendable (PlateJobProgress) -> Void)? = if kind != nil { { told in self.progress(job, told) } } else { nil }
            let outcome = await self.placeModels(plate.map { $0.placed() }, profiles, manipulation, job, progress)
            // Kotlin rethrows the CancellationException the call threw.
            if Task.isCancelled { return }
            if self.running.load(ordering: .sequentiallyConsistent) == job { self.running.store(0, ordering: .sequentiallyConsistent) }
            self.repository.update { state in
                var moved = false
                let inspections: [[ModelInspection]]? = if case .success(let success) = outcome { success.inspections } else { nil }
                let objects = state.objects.map { current -> PlateObject in
                    let index = plate.firstIndex { $0.mesh == current.mesh } ?? -1
                    guard let before = plate.getOrNull(index) else { return current }
                    let placements = before.instances.map { $0.inspection.placement }
                    if !targets.contains(before.mesh) || current.instances.map({ $0.inspection.placement }) != placements {
                        return current
                    }
                    let placed = inspections?.getOrNull(index)
                    // FillBedJob adds copies, which are printed and drop by themselves as a new ModelInstance does.
                    let added = (placed ?? []).dropFirst(current.instances.count).map { PlateInstance(inspection: $0) }
                    if !added.isEmpty { moved = true }
                    return current.withInstances(
                        current.instances.enumerated().map { (copy: Int, instance: PlateInstance) -> PlateInstance in
                            let inspection = placed?.getOrNull(copy)
                            if let inspection, inspection.placement != before.instances[copy].inspection.placement { moved = true }
                            var settled = instance
                            settled.inspection = inspection ?? instance.inspection
                            settled.placing = false
                            return settled
                        } + added
                    )
                }
                // rebuild_plates_after_arrangement(): the objects sorted by their first
                // copy's arrange order; one added meanwhile stays after them.
                let order: [Int] = if case .success(let success) = outcome { success.objectOrder } else { [] }
                let sorted: [PlateObject]
                if order.count == plate.count {
                    let rank = LinkedHashMap(order.enumerated().map { position, index in (plate[index].mesh, position) })
                    sorted = objects.stableSorted(by: { rank[$0.mesh] ?? Int.max })
                } else {
                    sorted = objects
                }
                var placed = state
                placed.objects = sorted
                placed.result = moved ? nil : state.result
                if case .failure(let failure) = outcome {
                    placed.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                }
                // ArrangeJob::finalize(): the plates added for what the others
                // did not hold, then rebuild_plates_after_arrangement() recycles
                // the empty ones at the end.
                let plates: Int? = if case .success(let success) = outcome { success.plates } else { nil }
                let arranged = if case .arrange = manipulation, let plates { placed.withArrangedPlates(plates) } else { placed }
                state = kind == nil ? arranged : arranged.finishingJob(job, outcome)
            }
        }
    }

    /// Ctl::update_status() of the job numbered [job] while it runs. A bed fill
    /// goes on as an arrangement (FillBedJob::finalize()), whose prepare()
    /// pushes "Arranging..." and closes the plate's info notifications.
    private func progress(_ job: Int64, _ told: PlateJobProgress) {
        if running.load(ordering: .sequentiallyConsistent) != job { return }
        repository.update { state in
            guard let shown = state.plateJob else { return }
            let arranging = told.job == .arrange && shown.job != .arrange
            let problem = state.problem
            state.plateJob = told
            state.arrangeOngoing = arranging ? job : state.arrangeOngoing
            state.zeroSizeObjects = arranging ? [] : state.zeroSizeObjects
            state.problem = arranging && problem.map({ plateInfo.contains($0.kind) }) == true ? nil : problem
        }
    }
}

// PlacePlateObjectsUseCase's own extensions, which Kotlin declares inside the class.

private extension PlateState {
    /// The progress of the job numbered [job] shows from its start. ArrangeJob's
    /// prepare() pushes "Arranging...", and it and OrientJob's close the plate's
    /// info notifications (bbl_close_plateinfo_notification()).
    func startingJob(_ kind: PlateJob, _ job: Int64) -> PlateState {
        let closesInfo = kind != .fillBed
        var state = self
        state.plateJob = PlateJobProgress(job: kind)
        state.arrangeOngoing = kind == .arrange ? job : arrangeOngoing
        state.zeroSizeObjects = closesInfo ? [] : zeroSizeObjects
        state.problem = closesInfo && problem.map({ plateInfo.contains($0.kind) }) == true ? nil : problem
        return state
    }

    /// The job's progress closes at its end. ArrangeJob::finalize() closes
    /// "Arranging..." unless the job was cancelled or failed, and
    /// check_unprintable() told of every object without area.
    func finishingJob(_ job: Int64, _ outcome: PlateInspectionOutcome) -> PlateState {
        let success: PlateInspectionOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        var state = self
        state.plateJob = nil
        state.arrangeOngoing = arrangeOngoing == job && success != nil ? nil : arrangeOngoing
        state.zeroSizeObjects = zeroSizeObjects + (success?.zeroSizeObjects ?? [])
        return state
    }
}

private extension PlateManipulation {
    func job() -> PlateJob? {
        switch self {
        case .autoOrient: .orient
        case .arrange, .arrangePlate: .arrange
        case .fillBed: .fillBed
        case .updatePrintVolume: nil
        }
    }

    /// OrientJob places the selected objects, or all of them when none of the plate's is selected;
    /// ArrangeJob and FillBedJob place all, and another printer judges the fit of all.
    func targets(_ objects: [PlateObject]) -> Set<ScenePath> {
        let meshes = Set(objects.map { $0.mesh })
        switch self {
        case .autoOrient(let autoOrient):
            let selected = autoOrient.selected.intersection(meshes)
            return selected.isEmpty ? meshes : selected
        case .arrange, .updatePrintVolume, .arrangePlate, .fillBed:
            return meshes
        }
    }
}
