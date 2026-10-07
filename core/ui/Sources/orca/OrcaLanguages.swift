import Foundation

/// A language of PreferencesDialog::create_item_language_combobox(): its
/// catalogue (localization/i18n/<catalog>), the locale the app takes for it,
/// the name the combo box shows, and wxLanguageInfo::CanonicalName, which
/// OrcaSlicer.conf keeps as "language".
public struct OrcaLanguage: Hashable, Sendable {
    public var catalog: String
    public var tag: String
    public var name: String
    public var canonicalName: String

    public init(_ catalog: String, _ tag: String, _ name: String, _ canonicalName: String) {
        self.catalog = catalog
        self.tag = tag
        self.name = name
        self.canonicalName = canonicalName
    }
}

/// English and the languages OrcaSlicer has a catalogue of and lists
/// (supported_languages), under the names the combo box gives them, in the
/// order of their English descriptions (wxLanguageInfo::Description).
public let orcaLanguages = [
    OrcaLanguage("ca", "ca", "Catalan", "ca_ES"),
    // wxLANGUAGE_CHINESE ("Chinese") is the catalogue zh_TW.
    OrcaLanguage("zh_TW", "zh-TW", "中文(繁體)", "zh_TW"),
    OrcaLanguage("zh_CN", "zh-CN", "中文(简体)", "zh_CN"),
    OrcaLanguage("cs", "cs", "Czech", "cs_CZ"),
    OrcaLanguage("nl", "nl", "Nederlands", "nl_NL"),
    OrcaLanguage("en", "en", "English", "en_GB"),
    OrcaLanguage("fr", "fr", "Français", "fr_FR"),
    OrcaLanguage("de", "de", "Deutsch", "de_DE"),
    OrcaLanguage("hu", "hu", "Magyar", "hu_HU"),
    OrcaLanguage("it", "it", "italiano", "it_IT"),
    OrcaLanguage("ja", "ja", "日本語", "ja_JP"),
    OrcaLanguage("ko", "ko", "한국어", "ko_KR"),
    OrcaLanguage("lt", "lt", "Lietuvių", "lt_LT"),
    OrcaLanguage("pl", "pl", "Polski", "pl_PL"),
    OrcaLanguage("pt_BR", "pt-BR", "Português (Brasil)", "pt_BR"),
    OrcaLanguage("ru", "ru", "Русский", "ru_RU"),
    OrcaLanguage("es", "es", "Español", "es_ES"),
    OrcaLanguage("sv", "sv", "Svenska", "sv_SE"),
    OrcaLanguage("th", "th", "ไทย", "th_TH"),
    OrcaLanguage("tr", "tr", "Turkish", "tr_TR"),
    OrcaLanguage("uk", "uk", "Ukrainian", "uk_UA"),
    OrcaLanguage("vi", "vi", "Tiếng Việt", "vi_VN"),
]

/// GUI_App::load_language(): the language of `locale` among OrcaSlicer's, by
/// its region where OrcaSlicer's catalogues differ by one (Chinese), English
/// for a language OrcaSlicer does not translate.
public func orcaLanguageOf(_ locale: Locale) -> OrcaLanguage {
    let language = locale.language.languageCode?.identifier ?? ""
    let catalog: String = switch language {
    case "zh":
        if locale.language.script?.identifier == "Hant" || ["TW", "HK", "MO"].contains(locale.region?.identifier ?? "") {
            "zh_TW"
        } else {
            "zh_CN"
        }
    case "pt": "pt_BR"
    default: language
    }
    return orcaLanguages.first { $0.catalog == catalog } ?? orcaLanguages.first { $0.catalog == "en" }!
}

/// The language the app shows: the localization iOS picked for it from the
/// user's languages, the per-app one included, as Android's configuration
/// gives the activity its locale.
public func appLocale(bundle: Bundle = .main) -> Locale {
    Locale(identifier: bundle.preferredLocalizations.first ?? "en")
}
