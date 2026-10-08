// Port of :core:ui plate/PlateNotifications.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

// The notifications of the plate that the 3D editor and the preview both show
// (NotificationManager keeps them while the preview shows, set_in_preview()).

/// Plater::priv::process_validation_warning() and push_validate_error_notification():
/// "WARNING:" or "Error:" (`title`) over the message, and "Jump to" with the
/// name of the object it is about (`objectName`) and its setting (`option`).
/// Closed, it stays away until the desktop app would push it again: after the
/// next change it validates (`pushed` changes), or with another message.
public struct ValidationNotification: View {
    private let level: OrcaNotificationLevel
    private let title: String
    private let text: String
    private let objectName: String?
    private let option: String
    private let pushed: AnyHashable?
    private let onJumpTo: () -> Void
    @State private var closed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    public init(
        level: OrcaNotificationLevel,
        title: String,
        text: String,
        objectName: String?,
        option: String,
        pushed: AnyHashable? = nil,
        onJumpTo: @escaping () -> Void
    ) {
        self.level = level
        self.title = title
        self.text = text
        self.objectName = objectName
        self.option = option
        self.pushed = pushed
        self.onJumpTo = onJumpTo
    }

    public var body: some View {
        let keys: [AnyHashable?] = [title, text, objectName, option, pushed]
        let _ = redraws
        if !closed.value(keys) {
            let link: String? = if objectName != nil || !option.isEmpty {
                catalog.translate("Jump to") + (objectName.map { " [\($0)]" } ?? "") + (option.isEmpty ? "" : " (\(option))")
            } else {
                nil
            }
            OrcaNotification(level: level, onClose: { closed.set(true, keys); redraws += 1 }) {
                OrcaNotificationText(title, emphasized: true)
                OrcaNotificationText(text.trimEnd())
                if let link { OrcaNotificationLink(link, onClick: onJumpTo) }
            }
        }
    }
}

/// GLCanvas3D::EWarning::ObjectClashed, push_plater_error_notification() of
/// construct_error_string(): the objects laid over the plate's boundary or
/// above its height, by name. Closed, it stays away until the scene is loaded
/// again (`pushed` changes) or other objects clash.
public struct ObjectClashedNotification: View {
    private let names: [String]
    private let pushed: AnyHashable?
    @State private var closed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    public init(names: [String], pushed: AnyHashable? = nil) {
        self.names = names
        self.pushed = pushed
    }

    public var body: some View {
        let keys: [AnyHashable?] = [names, pushed]
        let _ = redraws
        if !closed.value(keys) {
            OrcaNotification(level: .error, onClose: { closed.set(true, keys); redraws += 1 }) {
                OrcaNotificationText(catalog.translate("Error:"), emphasized: true)
                OrcaNotificationText(
                    (
                        catalog.translate("Following objects are laid over the boundary of plate or exceeds the height limit:\n") +
                            names.map { $0 + "\n" }.joined() +
                            catalog.translate("Please solve the problem by moving it totally on or off the plate, and confirming that the height is within the build volume.\n")
                    ).trimEnd()
                )
            }
        }
    }
}

/// NotificationManager::push_plater_warning_notification(): "Warning:" above
/// `text`, and the notification's own link. Closed, it hides while it is pushed
/// again (PlaterWarningNotification::close()), until its cause is gone.
public struct PlaterWarningNotification<Link: View>: View {
    private let text: String
    private let link: Link
    @State private var closed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    public init(text: String, @ViewBuilder link: () -> Link = { EmptyView() }) {
        self.text = text
        self.link = link()
    }

    public var body: some View {
        let keys: [AnyHashable?] = [text]
        let _ = redraws
        if !closed.value(keys) {
            OrcaNotification(level: .warning, onClose: { closed.set(true, keys); redraws += 1 }) {
                OrcaNotificationText(catalog.translate("Warning:"), emphasized: true)
                OrcaNotificationText(text.trimEnd())
                link
            }
        }
    }
}

/// GLCanvas3D::reload_scene()'s warnings of the plate's filaments, "Warning:"
/// above the text, with "Click Wiki for help." of BBLMixUsePLAAndPETG: the
/// dual-nozzle PLA and PETG guide, in Chinese for a Chinese language.
public struct PlateNoticeNotification: View {
    private let notice: PlateNotice
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog

    public init(notice: PlateNotice) {
        self.notice = notice
    }

    public var body: some View {
        // The language the app shows, as Android's configuration gives it.
        let wikiRegion = appLocale().language.languageCode?.identifier == "zh" ? "zh" : "en"
        PlaterWarningNotification(text: notice.text) {
            if notice.kind == .mixPlaPetg {
                OrcaNotificationLink(catalog.translate("Click Wiki for help."), onClick: {
                    if let url = URL(string: "https://wiki.bambulab.com/\(wikiRegion)/filament-acc/filament/pla-and-petg-dual-extrusion") {
                        openURL(url)
                    }
                })
            }
        }
    }
}

/// The plate's `problem` with its close button: a slicing error as
/// push_slicing_error_notification() shows it, "Error:" above its text and
/// "Jump to" the objects it names that are still on the plate (`objectNames`);
/// the plater error and warning of the meshes' boolean operations under
/// "Error:" and "Warning:"; the plates' information of arranging and
/// orienting, and the app's own problems, with their text.
public struct PlateProblemNotification: View {
    private let problem: PlateProblem
    private let objectNames: [String]
    private let onJumpTo: () -> Void
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(problem: PlateProblem, objectNames: [String], onJumpTo: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.problem = problem
        self.objectNames = objectNames
        self.onJumpTo = onJumpTo
        self.onClose = onClose
    }

    public var body: some View {
        let kind = problem.kind
        let header: String? = if kind.error {
            catalog.translate("Error:")
        } else if kind == .meshBooleanFailed {
            catalog.translate("Warning:")
        } else {
            nil
        }
        let level: OrcaNotificationLevel = if kind.error {
            .error
        } else if kind.warning {
            .warning
        } else {
            .regular
        }
        OrcaNotification(level: level, onClose: onClose) {
            if let header {
                OrcaNotificationText(header, emphasized: true)
                OrcaNotificationText(problem.title(catalog: catalog).trimEnd())
            } else {
                OrcaNotificationText(problem.title(catalog: catalog), emphasized: true)
                if let detail = problem.detail, !detail.isBlank { OrcaNotificationText(detail) }
            }
            if !objectNames.isEmpty {
                OrcaNotificationLink(catalog.translate("Jump to") + " [" + objectNames.joined(separator: ", ") + "]", onClick: onJumpTo)
            }
        }
    }
}
