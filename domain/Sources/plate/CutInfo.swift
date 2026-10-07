import CoreModel

/// ObjectList::invalidate_cut_info_for_object() ("Invalidate cut info"): the
/// object with the [mesh] file and the other parts of its cut are no longer
/// parts of it, nor their volumes connectors, so they can be changed one by one.
public final class InvalidateCutInfoUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ mesh: ScenePath) {
        repository.update { state in
            let cutId = state.objects.withMesh(mesh)?.cutId
            guard !state.busy, let cutId else { return }
            var recorded = state.recorded()
            recorded.objects = state.objects.withoutCut(cutId)
            state = recorded
        }
    }

    /// The question of ObjectList::del_from_cut_object() answered: "Invalidate cut info", or Cancel.
    public func answer(_ yes: Bool) {
        guard case .invalidateCut(let request)? = repository.state.value.plateQuestion?.request else { return }
        repository.update { $0.plateQuestion = nil }
        if yes { callAsFunction(request.mesh) }
    }
}

/// The object list's "Cut connectors" item of a part of a cut: picking it
/// selects the object's connectors (ObjectList::update_selections_on_canvas()),
/// and deleting it asks del_from_cut_object() of a connector, whose answers
/// invalidate the cut info or delete every connector of the cut
/// (delete_all_connectors_for_object()).
public final class CutConnectorsUseCase: Sendable {
    private let repository: PlateRepository
    private let invalidateCutInfo: InvalidateCutInfoUseCase

    public init(repository: PlateRepository, invalidateCutInfo: InvalidateCutInfoUseCase) {
        self.repository = repository
        self.invalidateCutInfo = invalidateCutInfo
    }

    public func select(_ copy: PlateInstanceId) {
        repository.update { state in
            let target = state.objects.withMesh(copy.mesh)
            guard let target, target.parts.contains(where: { $0.cutInfo.connector }) else { return }
            state.selectedInstances = [copy]
            state.selectedPart = nil
            state.selectedRange = nil
            state.selectedConnectors = copy
        }
    }

    /// ObjectList::del_info_item() of the item: the question first.
    public func delete(_ mesh: ScenePath) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let target, target.isCut else { return }
            state.plateQuestion = connectorsQuestion(mesh)
        }
    }

    /// Its answer: "Invalidate cut info", or "Delete all connectors".
    public func answer(_ yes: Bool) {
        guard case .deleteCutConnectors(let request)? = repository.state.value.plateQuestion?.request else { return }
        repository.update { $0.plateQuestion = nil }
        if yes { invalidateCutInfo(request.mesh) } else { deleteAll(request.mesh) }
    }

    /// ObjectList::delete_all_connectors_for_object(): every object of the
    /// cut loses its connectors (ModelObject::delete_connectors()), one step
    /// of Undo.
    public func deleteAll(_ mesh: ScenePath) {
        repository.update { state in
            let cutId = state.objects.withMesh(mesh)?.cutId
            guard !state.busy, let cutId else { return }
            let objects = state.objects.map { plateObject in
                plateObject.cutId?.isEqual(cutId) == true ? plateObject.withParts(plateObject.parts.filter { !$0.cutInfo.connector }) : plateObject
            }
            if objects == state.objects { return }
            var recorded = state.recorded()
            recorded.objects = objects
            recorded.selectedPart = nil
            recorded.selectedConnectors = nil
            recorded.result = nil
            state = recorded
        }
    }

    private func connectorsQuestion(_ mesh: ScenePath) -> PendingPlateQuestion {
        PendingPlateQuestion(
            request: .deleteCutConnectors(PlateRequest.DeleteCutConnectors(mesh: mesh)),
            question: SettingsDialog(
                id: "delete_connector_from_cut_object",
                icon: .warning,
                title: [OrcaText(msgid: "Delete connector from object which is a part of cut")],
                text: [
                    OrcaText(
                        msgid: "This action will break a cut correspondence.\n" +
                            "After that model consistency can't be guaranteed.\n" +
                            "\n" +
                            "To manipulate with solid parts or negative volumes you have to invalidate cut information first."
                    ),
                    OrcaText(msgid: "%s", args: ["\n"]),
                    OrcaText(msgid: "To save cut correspondence you can delete all connectors from all related objects."),
                ],
                question: true,
                yes: OrcaText(msgid: "Invalidate cut info"),
                no: OrcaText(msgid: "Delete all connectors"),
                cancel: OrcaText(msgid: "Cancel")
            ),
            answers: [:],
            shown: []
        )
    }
}

extension Array where Element == PlateObject {
    /// Every object of the cut [cutId] (CutObjectBase::is_equal()) no longer a part of it.
    func withoutCut(_ cutId: CutId) -> [PlateObject] {
        map { $0.cutId?.isEqual(cutId) == true ? $0.withoutCut() : $0 }
    }

    /// synchronize_model_after_cut(): the other parts of the cut [cutId] was made
    /// from take the cut as it now stands.
    func synchronizedAfterCut(_ cutId: CutId) -> [PlateObject] {
        map { plateObject in
            let own = plateObject.cutId
            if let own, own.hasSameId(cutId), !own.isEqual(cutId) { return plateObject.withCutId(cutId) }
            return plateObject
        }
    }
}

extension PlateObject {
    /// ObjectList::del_subobject_from_object() for a volume of a part of a cut: a
    /// solid part or a negative volume stays, and the user is asked whether to
    /// invalidate the cut info first (del_from_cut_object()); null when the
    /// volume may go.
    func cutVolumeQuestion(_ type: VolumeType) -> PendingPlateQuestion? {
        if !isCut || (type != .part && type != .negative) { return nil }
        let title = if type == .part {
            "Delete solid part from object which is a part of cut"
        } else {
            "Delete negative volume from object which is a part of cut"
        }
        let dialog = SettingsDialog(
            id: "delete_from_cut_object",
            icon: .warning,
            title: [OrcaText(msgid: title)],
            text: [
                OrcaText(
                    msgid: "This action will break a cut correspondence.\n" +
                        "After that model consistency can't be guaranteed.\n" +
                        "\n" +
                        "To manipulate with solid parts or negative volumes you have to invalidate cut information first."
                ),
            ],
            question: true,
            yes: OrcaText(msgid: "Invalidate cut info"),
            no: OrcaText(msgid: "Cancel")
        )
        return PendingPlateQuestion(
            request: .invalidateCut(PlateRequest.InvalidateCut(mesh: instances.first!.inspection.mesh)),
            question: dialog,
            answers: [:],
            shown: []
        )
    }
}

/// Plater::priv::delete_object_from_model()'s warning before a part of a cut goes.
func deleteCutObjectQuestion(_ request: PlateRequest) -> PendingPlateQuestion {
    PendingPlateQuestion(
        request: request,
        question: SettingsDialog(
            id: "delete_cut_object",
            icon: .warning,
            title: [OrcaText(msgid: "Delete object which is a part of cut object")],
            text: [
                OrcaText(
                    msgid: "You try to delete an object which is a part of a cut object.\n" +
                        "This action will break a cut correspondence.\n" +
                        "After that model consistency can't be guaranteed."
                ),
            ],
            question: true,
            yes: OrcaText(msgid: "Delete"),
            no: OrcaText(msgid: "Cancel")
        ),
        answers: [:],
        shown: []
    )
}
