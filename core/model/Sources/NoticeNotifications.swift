// Port of :core:model NoticeNotifications.kt of the Android version.

/// NotificationManager's level of a notice the 3D view shows (NotificationLevel).
public enum NoticeNotificationLevel: Hashable, Sendable, CaseIterable {
    /// ErrorNotificationLevel: it stays until it is closed.
    case error

    /// RegularNotificationLevel and PrintInfoNotificationLevel: it fades after ten seconds.
    case regular
}

extension SettingsDialog {
    /// The engine's notices OrcaSlicer shows as notifications of the 3D view
    /// rather than message boxes, with their level: load_files()'s
    /// bbl_show_3mf_warn_notification() of a project's invalid values (an error),
    /// _calib_pa_pattern()'s push_notification() of the accelerations or the speed
    /// it took (regular), and the painting a repair removed
    /// (CustomSupportsAndSeamRemovedAfterRepair, print info). Null for a message
    /// box. The ids are the engine's, which a load of several files follows with
    /// the file's place.
    public var notificationLevel: NoticeNotificationLevel? {
        if question {
            nil
        } else if id.hasPrefix("3mf_invalid_values") {
            NoticeNotificationLevel.error
        } else if regularNotices.contains(where: { id.hasPrefix($0) }) {
            NoticeNotificationLevel.regular
        } else {
            nil
        }
    }
}

private let regularNotices = ["pa_pattern_accelerations", "pa_pattern_speeds", "paint_removed"]
