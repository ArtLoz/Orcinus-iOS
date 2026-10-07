import CoreModel
import NativeBridge
import SlicingAPI

// PlateMeasurer of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: PlateMeasurer {
    public func beginMeasure(
        plate: [PlacedModel],
        volumes: [MeasuredVolume],
        profiles: SlicingProfileSelection,
        assemblyView: Bool
    ) async -> MeasureOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.beginMeasure(
                plate: nativePlate(plate),
                selection: volumes.flatMap { [Int32($0.objectIndex), Int32($0.instanceIndex), Int32($0.volumeIndex ?? -1)] },
                profiles: nativeProfilesWithAllFilaments(profiles),
                assemblyView: assemblyView
            ).toMeasureOutcome()
        }
    }

    public func hoverMeasure(ray: MeasureRay) async -> MeasureHoverOutcome {
        await thread.perform {
            do throws(NativeEngineError) {
                return try NativeBindings.hoverMeasure(ray: nativeMeasureRay(ray)).toMeasureHoverOutcome()
            } catch {
                return .failure(.init(message: error.message))
            }
        }
    }

    public func selectMeasure(ray: MeasureRay) async -> MeasureOutcome {
        await thread.perform {
            do throws(NativeEngineError) {
                return try NativeBindings.selectMeasure(ray: nativeMeasureRay(ray)).toMeasureOutcome()
            } catch {
                return .failure(.init(message: error.message))
            }
        }
    }

    public func resetMeasure(reset: MeasureReset) async -> MeasureOutcome {
        let selection: Int32 = switch reset {
        case .all: 0
        case .first: 1
        case .second: 2
        }
        return await thread.perform {
            do throws(NativeEngineError) {
                return try NativeBindings.resetMeasure(selection: selection).toMeasureOutcome()
            } catch {
                return .failure(.init(message: error.message))
            }
        }
    }

    public func scaleMeasure(plate: [PlacedModel], ratio: Double, profiles: SlicingProfileSelection, prefix: ScenePath) async -> MeasureEditOutcome {
        await measureEdit { () throws(NativeEngineError) in
            try NativeBindings.scaleMeasure(
                plate: nativePlate(plate),
                ratio: ratio,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func assembleMeasure(
        plate: [PlacedModel],
        action: AssemblyAction,
        values: [Double],
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> MeasureEditOutcome {
        await measureEdit { () throws(NativeEngineError) in
            try NativeBindings.assembleMeasure(
                plate: nativePlate(plate),
                action: NativeAssemblyAction(rawValue: Int64(action.ordinal)) ?? .distance,
                values: values,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    private func measureEdit(_ call: @escaping @Sendable () throws(NativeEngineError) -> NativeMeasureEdit) async -> MeasureEditOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let edited = try call()
            switch edited.measure.toMeasureOutcome() {
            case .failure(let measured):
                return .failure(.init(message: measured.message))
            case .success(let measured):
                return .success(.init(edit: MeasureEdit(
                    measurement: measured.measurement,
                    objects: edited.edit.toEditOutcome(),
                    objectIndexes: edited.objectIndexes.map { Int($0) }
                )))
            }
        }
    }

    public func endMeasure() async {
        await thread.perform { _ = try? NativeBindings.endMeasure() }
    }
}

/// The ray as native_bridge.cpp's to_measure_ray() hands it to the facade.
private func nativeMeasureRay(_ ray: MeasureRay) -> NativeMeasureRay {
    var native = NativeMeasureRay()
    native.origin = ray.origin.values()
    native.direction = ray.direction.values()
    native.pointSelection = ray.pointSelection
    native.onlySelectPlane = ray.onlySelectPlane
    native.sphereRadius = ray.sphereRadius
    native.assemblyMode = Int32(ray.assemblyModeValue())
    return native
}
