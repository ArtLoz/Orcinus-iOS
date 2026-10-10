// Port of :feature:preferences PreferencesViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import CoreUI
import Domain
import Observation

/// PreferencesDialog: the values of the app configuration, which an item writes
/// the moment it changes, as the desktop dialog's controls do.
@MainActor
@Observable
public final class PreferencesViewModel {
    private let setPreference: SetPreferenceUseCase
    private let appLanguage: AppLanguage
    @ObservationIgnored private let viewModelScope = AppScope()

    /// Empty until the engine has answered, which leaves the items disabled.
    ///
    /// iOS: Kotlin's `preferences.values`, which the screen collects, kept
    /// current here for the view model's life.
    public private(set) var values: LinkedHashMap<String, String>

    @ObservationIgnored private let failure = StateFlow<String?>(nil)

    /// Why the last value could not be written.
    ///
    /// iOS: `failure.asStateFlow()`, which the screen collects, kept current
    /// here: the use case reports a failure from the application's scope.
    public private(set) var problem: String?

    public init(preferences: AppPreferences, setPreference: SetPreferenceUseCase, appLanguage: @escaping AppLanguage) {
        self.setPreference = setPreference
        self.appLanguage = appLanguage
        values = preferences.values.value
        problem = failure.value
        viewModelScope.launch { @MainActor [weak self, values = preferences.values] in
            for await next in values.values() { self?.values = next }
        }
        viewModelScope.launch { @MainActor [weak self, failure] in
            for await next in failure.values() { self?.problem = next }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    public func set(_ key: String, _ value: String) {
        setPreference(key, value) { [failure] message in failure.update { $0 = message } }
    }

    /// The Language combo box's choice once confirmed: OrcaSlicer.conf keeps its
    /// name, and the app is shown in it (GUI_App::switch_language()).
    public func selectLanguage(_ language: OrcaLanguage) {
        setPreference(AppConfigKeys.language, language.canonicalName) { [failure] message in failure.update { $0 = message } }
        appLanguage(language.tag)
    }

    public func dismissProblem() {
        failure.update { $0 = nil }
    }
}
