// Port of :app AndroidAppLanguage.kt of the Android version.

import Domain
import Foundation

/// The app's language as iOS keeps it: its per-app language, which the
/// Settings app shows too, on the app's page (Language), as Android 13 keeps
/// the per-app language its system settings show (LocaleManager).
///
/// iOS reads the per-app language as the app starts, where Android builds its
/// activities again in a new one: a language chosen here is iOS's choice for
/// the app from its next start, as the Preferences' question says
/// ("Switching the language requires application restart."), and until then
/// the app goes on in the language it started in. Settings keeps the choice in
/// the app's own defaults, the list of languages AppleLanguages, which this
/// writes. Android's choice of the app's own before Android 13, which [wrap]
/// gave the activity and [changes] rebuilt it with, has no counterpart: every
/// iOS the app runs on has the per-app language.
///
/// AppLanguage is a function: [port] is select(tag).
final class AppleAppLanguage: Sendable {
    func select(_ tag: String) {
        UserDefaults.standard.set([tag], forKey: appleLanguages)
    }

    /// The port.
    var port: AppLanguage {
        { tag in self.select(tag) }
    }
}

/// The key of the languages in the order the app prefers them, the per-app
/// language first, which Settings writes into the app's defaults.
private let appleLanguages = "AppleLanguages"
