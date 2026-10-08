// Port of :core:ui plate/NoticeNotification.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// A notice of the engine that OrcaSlicer shows on the 3D view rather than as
/// a message box (SettingsDialog.notificationLevel), with its close button: an
/// error stays until it is closed, a regular one fades after its ten seconds
/// (NotificationManager::get_standard_duration()).
public struct NoticeNotification: View {
    private let notice: SettingsDialog
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(notice: SettingsDialog, onClose: @escaping () -> Void) {
        self.notice = notice
        self.onClose = onClose
    }

    public var body: some View {
        if let level = notice.notificationLevel {
            OrcaNotification(level: level == .error ? .error : .regular, onClose: onClose) {
                OrcaNotificationText(catalog.format(notice.text))
            }
            .task(id: notice) {
                guard level == .regular else { return }
                do { try await Task.sleep(for: .milliseconds(regularNotificationMillis)) } catch { return }
                onClose()
            }
        }
    }
}

private let regularNotificationMillis = 10_000
