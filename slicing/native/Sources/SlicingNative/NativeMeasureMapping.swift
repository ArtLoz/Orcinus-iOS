import CoreModel
import NativeBridge

// The Android version's NativeMeasureMapping.kt: the measuring tool's state as
// the app's model. native_bridge.cpp hands Kotlin the angle and the distances
// flattened, which Kotlin reads; the generated bridge gives the facade's
// MeasureState itself, which `angleValues` and `distanceValues` flatten the
// same way for the reading to stay Kotlin's.

extension NativeMeasureState {
    func toMeasureOutcome() -> MeasureOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not measure")))
        }
        let angle = angleValues
        return .success(.init(measurement: Measurement(
            first: first.toSelection(),
            second: second.toSelection(),
            result: MeasureResult(
                angle: angle.count >= 18 ? MeasureAngle(
                    angle: angle[0],
                    center: angle.vector(3),
                    edge1: (angle.vector(6), angle.vector(9)),
                    edge2: (angle.vector(12), angle.vector(15)),
                    radius: angle[1],
                    coplanar: angle[2] != 0.0
                ) : nil,
                distanceInfinite: distanceValues(hasInfinite, infinite, infiniteFrom, infiniteTo).toDistance(),
                distanceStrict: distanceValues(hasStrict, strict, strictFrom, strictTo).toDistance(),
                distanceXyz: distanceXyz.count >= 3 ? distanceXyz.vector(0) : nil
            ),
            assembly: MeasureAssembly(
                canSetToParallel: canSetToParallel,
                canSetToCenterCoincidence: canSetToCenterCoincidence,
                canSetFeature1ReverseRotation: canSetFeature1ReverseRotation,
                canSetFeature2ReverseRotation: canSetFeature2ReverseRotation,
                canAroundCenterOfFaces: canAroundCenterOfFaces,
                hasParallelDistance: hasParallelDistance,
                parallelDistance: parallelDistance
            ),
            canSetXyzDistance: canSetXyzDistance,
            hitVolumes: Int(hitVolumes),
            sameObject: sameObject,
            showResetFirstTip: showResetFirstTip,
            hovered: hovered.toFeature(),
            wrongFeatureTip: wrongFeatureTip
        )))
    }

    /// The angle as native_bridge.cpp flattens it: the angle, the radius,
    /// whether it is coplanar, the centre, then the two edges' ends; empty for none.
    private var angleValues: [Double] {
        hasAngle ? [angle, angleRadius, angleCoplanar ? 1.0 : 0.0] + angleCenter + angleEdge1 + angleEdge2 : []
    }
}

/// A distance as native_bridge.cpp flattens it: the distance and its ends; empty for none.
private func distanceValues(_ has: Bool, _ value: Double, _ from: [Double], _ to: [Double]) -> [Double] {
    has ? [value] + from + to : []
}

extension MeasureRay {
    /// The engine's AssemblyMode of a ray: 0 for the measuring tool.
    func assemblyModeValue() -> Int {
        switch assemblyMode {
        case nil: 0
        case .faceFace: 1
        case .pointPoint: 2
        }
    }
}

extension NativeMeasureState {
    func toMeasureHoverOutcome() -> MeasureHoverOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not measure")))
        }
        return .success(.init(hover: MeasureHover(
            feature: hovered.toFeature(),
            unchanged: hoveredUnchanged,
            point: hoveredPoint.count >= 3 ? hoveredPoint.vector(0) : nil,
            sphere: Int(hoveredSphere)
        )))
    }
}

extension NativeMeasureItem {
    fileprivate func toSelection() -> MeasureSelection? {
        if !selected { return nil }
        guard let selectedFeature = feature.toFeature() else { return nil }
        return MeasureSelection(
            isCenter: isCenter,
            source: source.toFeature() ?? selectedFeature,
            feature: selectedFeature,
            objectIndex: Int(objectIndex),
            volumeIndex: Int(volumeIndex)
        )
    }
}

extension NativeMeasureFeature {
    fileprivate func toFeature() -> MeasureFeature? {
        let featureType: MeasureFeatureType
        switch type {
        case 1: featureType = .point
        case 2: featureType = .edge
        case 4: featureType = .circle
        case 8: featureType = .plane
        default: return nil
        }
        return MeasureFeature(
            type: featureType,
            pt1: pt1.vector(0),
            pt2: pt2.vector(0),
            pt3: pt3.count >= 3 ? pt3.vector(0) : nil,
            value: value,
            planeMesh: planeTriangles.isEmpty ? nil : MeasurePlaneMesh(vertices: planeTriangles)
        )
    }
}

extension [Double] {
    fileprivate func toDistance() -> MeasureDistance? {
        count >= 7 ? MeasureDistance(distance: self[0], from: vector(1), to: vector(4)) : nil
    }

    fileprivate func vector(_ at: Int) -> Vector3 {
        Vector3(x: getOrNull(at) ?? 0.0, y: getOrNull(at + 1) ?? 0.0, z: getOrNull(at + 2) ?? 0.0)
    }
}

extension Vector3 {
    func values() -> [Double] { [x, y, z] }
}
