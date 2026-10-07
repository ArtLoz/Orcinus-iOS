import SwiftUI

extension EnvironmentValues {
    /// The language a number is written in: the locale of the view hierarchy,
    /// which a view reads with `@Environment(\.textLocale)`. It follows the
    /// phone's settings and the locale a preview or a test gives the views;
    /// `Locale.current` would not follow the latter, and a view that formats
    /// with a locale it keeps would keep the old one.
    public var textLocale: Locale { locale }
}
