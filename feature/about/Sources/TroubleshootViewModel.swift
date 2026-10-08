// Port of :feature:about TroubleshootViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation

/// A message box of the Troubleshoot Center that waits for the user.
public enum TroubleshootPrompt: Hashable, Sendable {
    /// PackAll(): "The current project has unsaved changes, save it before continue?"
    case saveChanges

    /// PackAll(): "No project file on current session. Only logs will be included to package"
    case noProject

    /// RebuildSystemProfiles(): "Restart Required" and "Do you want to continue?"
    case cleanSystemProfiles

    /// RebuildSystemProfiles(): "Failed to delete system folder..."
    case cleanFailed

    /// ExportAsJson() and ExportAsZip(): "Export successful", or why not.
    case exported(Exported)

    public struct Exported: Hashable, Sendable {
        public var written: Bool

        public init(written: Bool) {
            self.written = written
        }
    }
}

/// A file dialog the Troubleshoot Center waits to open, with the name it offers.
public struct TroubleshootPicker: Hashable, Sendable {
    public var target: Target
    public var name: String

    public init(target: Target, name: String) {
        self.target = target
        self.name = name
    }

    public enum Target: Hashable, Sendable, CaseIterable { case pack, profilesOverview }
}

public struct TroubleshootUiState: Hashable, Sendable {
    /// Null while it is gathered.
    public var system: SystemInformation?
    /// "Report issue", with the system information; null without a public source.
    public var reportIssueUrl: String?
    /// m_sys_panel_mode: every line of the system information, or its type alone.
    public var systemShown: Bool
    /// Null until the engine answers.
    public var profiles: ProfilesOverview?
    public var prompt: TroubleshootPrompt?
    public var picker: TroubleshootPicker?
    /// A save or an export runs.
    public var busy: Bool

    public init(
        system: SystemInformation? = nil,
        reportIssueUrl: String? = nil,
        systemShown: Bool = true,
        profiles: ProfilesOverview? = nil,
        prompt: TroubleshootPrompt? = nil,
        picker: TroubleshootPicker? = nil,
        busy: Bool = false
    ) {
        self.system = system
        self.reportIssueUrl = reportIssueUrl
        self.systemShown = systemShown
        self.profiles = profiles
        self.prompt = prompt
        self.picker = picker
        self.busy = busy
    }
}

/// TroubleshootDialog: what it shows, and its buttons.
@MainActor
@Observable
public final class TroubleshootViewModel {
    private let troubleshoot: TroubleshootUseCase
    private let setPreference: SetPreferenceUseCase

    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it.
    public private(set) var state = TroubleshootUiState()

    /// create_item_log_level_combo(): the level the Preferences keep; null until the engine has answered.
    ///
    /// iOS: Kotlin's stateIn(Eagerly) on the main thread reads the
    /// Preferences at once, so the level starts as they have it now.
    public private(set) var logLevel: String?

    public init(
        troubleshoot: TroubleshootUseCase,
        preferences: AppPreferences,
        setPreference: SetPreferenceUseCase
    ) {
        self.troubleshoot = troubleshoot
        self.setPreference = setPreference
        let values = preferences.values
        logLevel = Self.logLevel(values.value)
        viewModelScope.launch { @MainActor [weak self] in
            for await level in values.changes(of: { Self.logLevel($0) }) { self?.logLevel = level }
        }

        viewModelScope.launch { @MainActor [weak self, troubleshoot] in
            let system = await troubleshoot.systemInformation()
            guard let self, !Task.isCancelled else { return }
            state.system = system
            state.reportIssueUrl = troubleshoot.reportIssueUrl(system)
        }
        refreshProfiles()
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// The Hide and Show button.
    public func toggleSystem() {
        state.systemShown = !state.systemShown
    }

    /// The level's combo box writes the Preferences' value, which the engine logs with at once.
    public func setLogLevel(_ level: String) {
        setPreference(AppConfigKeys.logSeverityLevel, level)
    }

    /// "Pack...": PackAll()'s questions, then its file dialog.
    public func pack() {
        switch troubleshoot.packQuestion() {
        case .none: pick(.pack)
        case .saveChanges: state.prompt = .saveChanges
        case .noProject: state.prompt = .noProject
        }
    }

    /// The save question's Yes saves the project before the pack goes on; No and Cancel leave it.
    public func answerSaveChanges(_ save: Bool) {
        state.prompt = nil
        if !save { return }
        viewModelScope.launch { @MainActor [weak self, troubleshoot] in
            self?.state.busy = true
            await troubleshoot.saveProject()
            guard let self else { return }
            state.busy = false
            pick(.pack)
        }
    }

    /// OK of "No project file on current session": the log is packed alone.
    public func packWithoutProject() {
        state.prompt = nil
        pick(.pack)
    }

    /// "Export..." of "Loaded profiles overview".
    public func exportProfilesOverview() {
        pick(.profilesOverview)
    }

    /// The file dialog has opened.
    public func pickerShown() {
        state.picker = nil
    }

    /// The document the file dialog of [target] gave; null when it was cancelled.
    public func picked(_ target: TroubleshootPicker.Target, _ document: ExternalDocumentReference?) {
        guard let document else { return }
        viewModelScope.launch { @MainActor [weak self, troubleshoot] in
            self?.state.busy = true
            let written = switch target {
            case .pack: await troubleshoot.pack(document)
            case .profilesOverview: await troubleshoot.exportProfilesOverview(document)
            }
            guard let self, !Task.isCancelled else { return }
            state.busy = false
            state.prompt = .exported(TroubleshootPrompt.Exported(written: written))
        }
    }

    /// "Clean": RebuildSystemProfiles()'s question first.
    public func cleanSystemProfiles() {
        state.prompt = .cleanSystemProfiles
    }

    public func answerCleanSystemProfiles(_ clean: Bool) {
        state.prompt = nil
        if !clean { return }
        viewModelScope.launch { @MainActor [weak self, troubleshoot] in
            let cleaned = await troubleshoot.cleanSystemProfiles()
            guard let self, !Task.isCancelled else { return }
            if cleaned {
                refreshProfiles()
            } else {
                state.prompt = .cleanFailed
            }
        }
    }

    public func dismissPrompt() {
        state.prompt = nil
    }

    private func pick(_ target: TroubleshootPicker.Target) {
        let name = switch target {
        case .pack: troubleshoot.packName()
        case .profilesOverview: troubleshoot.profilesOverviewName
        }
        state.picker = TroubleshootPicker(target: target, name: name)
    }

    private func refreshProfiles() {
        viewModelScope.launch { @MainActor [weak self, troubleshoot] in
            let profiles = await troubleshoot.profilesOverview()
            guard let self, !Task.isCancelled else { return }
            state.profiles = profiles
        }
    }

    /// The map of logLevel: null while the Preferences are not read, the level otherwise.
    private nonisolated static func logLevel(_ values: LinkedHashMap<String, String>) -> String? {
        values.isEmpty ? nil : values[AppConfigKeys.logSeverityLevel] ?? ""
    }
}
