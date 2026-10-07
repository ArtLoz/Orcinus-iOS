import CoreModel
import NativeBridge
import SlicingAPI

// BrimEarsEditor of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: BrimEarsEditor {
    public func beginBrimEars(plate: [PlacedModel], index: Int, instance: Int, profiles: SlicingProfileSelection) async -> BrimEarsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let ears = try NativeBindings.beginBrimEars(
                plate: nativePlate(plate),
                index: Int32(index),
                instance: Int32(instance),
                profiles: nativeProfilesWithAllFilaments(profiles)
            )
            if ears.status != .success {
                return .failure(.init(message: ears.message.ifBlank("OrcaSlicer could not open the brim ears")))
            }
            return .success(.init(setup: BrimEarsSetup(
                detectionRadiusMax: ears.detectionRadiusMax,
                defaultHeadDiameter: ears.defaultHeadDiameter,
                painted: ears.painted
            )))
        }
    }

    public func hitBrimEars(origin: Vector3, direction: Vector3, clipping: ClippingPlane?) async -> BrimEarHit? {
        await thread.perform {
            guard let hit = try? NativeBindings.hitBrimEars(origin: origin.values(), direction: direction.values(), clippingPlane: clipping.values()) else {
                return nil
            }
            // native_bridge.cpp: the hit's position and the ear's, one after the other; empty without a hit.
            let values = hit.hit ? hit.position + hit.ear : []
            return values.count >= 6
                ? BrimEarHit(position: Vector3(x: values[0], y: values[1], z: values[2]), ear: Vector3(x: values[3], y: values[4], z: values[5]))
                : nil
        }
    }

    public func generateBrimEars(points: [BrimPoint], maxAngle: Double, detectionRadius: Double, headDiameter: Double) async -> [BrimPoint] {
        await thread.perform {
            guard let generated = try? NativeBindings.generateBrimEars(
                points: points.values(),
                maxAngle: maxAngle,
                detectionRadius: detectionRadius,
                headDiameter: headDiameter
            ) else {
                return points
            }
            return BrimPoint.of(generated)
        }
    }

    public func checkBrimEars(points: [BrimPoint]) async -> [Int] {
        await thread.perform { ((try? NativeBindings.checkBrimEars(points: points.values())) ?? []).map { Int($0) } }
    }

    public func endBrimEars() async {
        await thread.perform { _ = try? NativeBindings.endBrimEars() }
    }
}
