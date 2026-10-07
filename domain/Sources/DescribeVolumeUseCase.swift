import CoreModel
import SlicingAPI

/// Selection::get_bounding_sphere() and the boxes of the volume [volume]
/// (ModelObject::volumes) of [plateObject] selected alone, where its copy
/// [instance] stands.
public final class DescribeVolumeUseCase: Sendable {
    private let inspector: any PlateInspector

    public init(inspector: any PlateInspector) {
        self.inspector = inspector
    }

    public func callAsFunction(
        _ plateObject: PlateObject,
        _ instance: PlateInstance,
        _ volume: Int,
        _ profiles: SlicingProfileSelection
    ) async -> VolumeDescriptionOutcome {
        await inspector.describeVolume(plateObject: plateObject.placed(), profiles: profiles, placement: instance.inspection.placement, volume: volume)
    }
}
