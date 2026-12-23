// Port of :feature:preferences PreferencesScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

struct PreferencesRoute: View {
    let viewModel: PreferencesViewModel
    let onBack: () -> Void
    var onOpenNetworkTest: () -> Void = {}

    var body: some View {
        let viewModel = self.viewModel
        PreferencesScreen(
            values: viewModel.values,
            problem: viewModel.problem,
            onSet: { viewModel.set($0, $1) },
            onSelectLanguage: { viewModel.selectLanguage($0) },
            onDismissProblem: { viewModel.dismissProblem() },
            onBack: onBack,
            onOpenNetworkTest: onOpenNetworkTest
        )
    }
}

/// PreferencesDialog: its tabs along the top, or down the side on a large
/// window, and every item of the tab with the value it holds. An item's
/// label shows its tooltip when tapped, as the desktop label shows it under the
/// pointer; what changes is written at once.
///
/// iOS: OrcaPageTopBar is iOS's navigation bar in the tab bar's colours, as the
/// app's pages have it (the app's OrcaPage), whose back button and gesture
/// close the page, as Kotlin's back button calls `onBack`. The list keeps clear
/// of the safe area, as Kotlin's safeDrawing insets keep it.
struct PreferencesScreen: View {
    let values: LinkedHashMap<String, String>
    let problem: String?
    let onSet: (_ key: String, _ value: String) -> Void
    let onSelectLanguage: (OrcaLanguage) -> Void
    let onDismissProblem: () -> Void
    let onBack: () -> Void
    /// "Network test"'s "Test...": NetworkTestDialog.
    let onOpenNetworkTest: () -> Void
    @State private var page = 0
    @State private var tooltip: PreferenceItem?
    @State private var confirmingMixedTemperatures = false
    @State private var confirmingLanguage: OrcaLanguage?
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        values: LinkedHashMap<String, String>,
        problem: String?,
        onSet: @escaping (_ key: String, _ value: String) -> Void,
        onSelectLanguage: @escaping (OrcaLanguage) -> Void,
        onDismissProblem: @escaping () -> Void,
        onBack: @escaping () -> Void,
        onOpenNetworkTest: @escaping () -> Void = {}
    ) {
        self.values = values
        self.problem = problem
        self.onSet = onSet
        self.onSelectLanguage = onSelectLanguage
        self.onDismissProblem = onDismissProblem
        self.onBack = onBack
        self.onOpenNetworkTest = onOpenNetworkTest
    }

    var body: some View {
        let colors = theme.colors
        // The app's language as iOS gives it, which a chosen language is.
        let language = orcaLanguageOf(appLocale())
        // Nothing can be changed before the engine has read the configuration.
        let enabled = !values.isEmpty
        let titles = preferencePages.map { catalog.translate($0.title) }
        VStack(spacing: 0) {
            if layout == .expanded {
                // A large window lists the tabs (m_pref_tabs) down the side of the items.
                OrcaListDetailPanes {
                    OrcaPageList(titles: titles, selectedIndex: page, onSelect: { page = $0 })
                } content: {
                    pageItems(language: language, enabled: enabled)
                }
            } else {
                OrcaUnderlineTabs(titles, selectedIndex: page, onSelect: { page = $0 })
                    .orcaContentWidth(OrcaPageWidth.settings)
                pageItems(language: language, enabled: enabled)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.window)
        .navigationTitle(catalog.translate("Preferences"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(colors.tabBar, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .settingTooltipDialog(
            label: tooltip.map { catalog.translate($0.title) },
            tooltip: tooltip.map { item in
                switch item {
                // The delay field's tooltip, which the desktop field shows under the pointer, follows the checkbox's.
                case .checkSeconds(let check): [OrcaText(msgid: check.tooltip), OrcaText(msgid: paragraph), OrcaText(msgid: check.secondsTooltip)]
                // An item without a tooltip shows its title (create_item_label()).
                default: [OrcaText(msgid: item.tooltip.ifEmpty(item.title))]
                }
            },
            onDismiss: { tooltip = nil },
            // create_item_label(): the label of an item with a page of the wiki opens it.
            wikiUrl: tooltip.flatMap { $0.wiki.isEmpty ? nil : wiki + $0.wiki }
        )
        .languageDialog(
            confirmingLanguage,
            onContinue: { chosen in
                confirmingLanguage = nil
                onSelectLanguage(chosen)
            },
            onCancel: { confirmingLanguage = nil }
        )
        .mixedTemperatureDialog(
            isPresented: confirmingMixedTemperatures,
            onEnable: {
                confirmingMixedTemperatures = false
                onSet(AppConfigKeys.enableHighLowTempMixedPrinting, "true")
            },
            onDismiss: { confirmingMixedTemperatures = false }
        )
        // AlertDialog of the message, with OK alone.
        .dialogAlert("", value: problem) { _ in
            Button(catalog.translate("OK"), action: onDismissProblem)
        } message: { message in
            Text(message)
        }
    }

    /// The items of the page, no wider than PreferencesDialog lays them out
    /// (DESIGN_TITLE_SIZE beside DESIGN_LARGE_COMBOBOX_SIZE).
    private func pageItems(language: OrcaLanguage, enabled: Bool) -> some View {
        OrcaCentredContent(OrcaPageWidth.settings) { padding in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(preferencePages[page].sections, id: \.title) { section in
                        SectionTitle(catalog.translate(section.title))
                            .id("section:\(section.title)")
                        ForEach(section.items, id: \.key) { item in
                            PreferenceRow(
                                item: item,
                                values: values,
                                enabled: enabled,
                                language: language,
                                onTooltip: { tooltip = item },
                                onOpen: onOpenNetworkTest
                            ) { key, value in
                                // create_item_checkbox(): turning the restriction off asks first.
                                if key == AppConfigKeys.enableHighLowTempMixedPrinting && value == "true" {
                                    confirmingMixedTemperatures = true
                                } else if key == AppConfigKeys.language {
                                    // create_item_language_combobox(): another language asks first.
                                    if let chosen = orcaLanguages.first(where: { $0.catalog == value }), chosen != language {
                                        confirmingLanguage = chosen
                                    }
                                } else {
                                    onSet(key, value)
                                }
                            }
                        }
                    }
                }
                .padding(padding)
            }
        }
    }
}

/// create_item_title(): the heading of a group of items.
private struct SectionTitle: View {
    let title: String
    @Environment(\.orcaTheme) private var theme

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .foregroundStyle(colors.text)
                .font(theme.typography.head14)
                .padding(EdgeInsets(top: 16, leading: 16, bottom: 6, trailing: 16))
            // HorizontalDivider
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// An item: its label, which shows the tooltip, and its control, which writes the key it names.
private struct PreferenceRow: View {
    let item: PreferenceItem
    let values: LinkedHashMap<String, String>
    let enabled: Bool
    let language: OrcaLanguage
    let onTooltip: () -> Void
    /// The button of an item that opens a dialog of its own.
    let onOpen: () -> Void
    let onChange: (_ key: String, _ value: String) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let value = values[item.key] ?? ""
        HStack(alignment: .center, spacing: 0) {
            Button(action: onTooltip) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(catalog.translate(item.title))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                    // create_item_spinctrl()'s second title, beside the input on the desktop.
                    if case .spin(let spin) = item, !spin.note.isEmpty {
                        Text(catalog.translate(spin.note))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.clickable)
            Spacer()
                .frame(width: 12)
            switch item {
            case .check(let check):
                OrcaSwitch(
                    checked: AppConfigKeys.bool(value: value),
                    onCheckedChange: { onChange(check.key, $0 ? "true" : "false") },
                    enabled: enabled
                )
            case .checkSeconds(let check):
                let checked = AppConfigKeys.bool(value: value)
                // The field shows "0" while no seconds are set.
                SecondsField(value: (values[check.secondsKey] ?? "").ifEmpty("0"), enabled: enabled && checked) { onChange(check.secondsKey, $0) }
                Spacer()
                    .frame(width: 12)
                OrcaSwitch(
                    checked: checked,
                    onCheckedChange: { onChange(check.key, $0 ? "true" : "false") },
                    enabled: enabled
                )
            case .choice(let choice):
                let labels = choice.labels.enumerated().map { index, label in catalog.translate(label) + (choice.suffixes?[index] ?? "") }
                OrcaComboBox(
                    items: Array(labels.indices),
                    selected: choice.selected(value),
                    label: { labels[$0] },
                    onSelect: { onChange(choice.key, choice.valueOf($0)) },
                    enabled: enabled
                )
                .frame(width: controlWidth)
            case .spin(let spin):
                OrcaSpinInput(
                    // stoi() of the value, which SpinInput shows within its range.
                    min(max(value.toIntOrNull() ?? 0, spin.range.lowerBound), spin.range.upperBound),
                    onValueChange: { onChange(spin.key, String($0)) },
                    range: spin.range,
                    decreaseDescription: PreferencesStrings.preferencesDecrease,
                    increaseDescription: PreferencesStrings.preferencesIncrease,
                    unit: catalog.translate(spin.unit),
                    enabled: enabled && (spin.enabledBy.map { AppConfigKeys.bool(value: values[$0]) } ?? true)
                )
                .frame(width: controlWidth)
            case .decimal(let decimal):
                DecimalField(item: decimal, value: value, enabled: enabled) { onChange(decimal.key, $0) }
            case .digits(let digits):
                DigitsField(value: value, enabled: enabled) { onChange(digits.key, $0) }
            case .language:
                OrcaComboBox(
                    items: Array(orcaLanguages.indices),
                    // Kotlin's indexOf(): the app's language is always one of them.
                    selected: orcaLanguages.firstIndex(of: language) ?? -1,
                    label: { orcaLanguages[$0].name },
                    onSelect: { onChange(item.key, orcaLanguages[$0].catalog) },
                    enabled: enabled
                )
                .frame(width: controlWidth)
            case .clear(let clear):
                OrcaButton(catalog.translate("Clear"), onClick: { onChange(clear.key, "") }, style: .regular, enabled: enabled)
            case .open(let open):
                OrcaButton(catalog.translate(open.button) + " " + dots, onClick: onOpen, style: .regular)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 48)
    }
}

/// create_camera_orbit_mult_input(): a number the field writes when it is done
/// or loses the focus, kept within the item's range with two decimals; text
/// that is not a number writes nothing.
private struct DecimalField: View {
    let item: PreferenceItem.Decimal
    let value: String
    let enabled: Bool
    let onChange: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(item: PreferenceItem.Decimal, value: String, enabled: Bool, onChange: @escaping (String) -> Void) {
        self.item = item
        self.value = value
        self.enabled = enabled
        self.onChange = onChange
        _text = State(initialValue: value)
    }

    var body: some View {
        OrcaTextField(text, onValueChange: { text = $0 }, enabled: enabled)
            .numberKeyboard()
            .onSubmit { focused = false }
            .focused($focused)
            .frame(width: controlWidth)
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused && !isFocused { commit() }
            }
            // remember(value): the field shows a value that changed.
            .onChange(of: value) { text = value }
    }

    private func commit() {
        guard let number = text.trim().toDoubleOrNull() else { return }
        onChange(formatFixed(coerceIn(number, item.min, item.max), 2))
    }
}

/// create_item_input(): digits only (wxFILTER_DIGITS), written as they are when it is done or loses the focus.
private struct DigitsField: View {
    let value: String
    let enabled: Bool
    let onChange: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(value: String, enabled: Bool, onChange: @escaping (String) -> Void) {
        self.value = value
        self.enabled = enabled
        self.onChange = onChange
        _text = State(initialValue: value)
    }

    var body: some View {
        OrcaTextField(text, onValueChange: { typed in text = String(typed.filter(\.isKotlinDigit)) }, enabled: enabled)
            .numberKeyboard()
            .onSubmit { focused = false }
            .focused($focused)
            .frame(width: controlWidth)
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused && !isFocused && text != value { onChange(text) }
            }
            // remember(value): the field shows a value that changed.
            .onChange(of: value) { text = value }
    }
}

/// The seconds of create_item_auto_reslice() and create_item_backup(): digits only (wxFILTER_DIGITS), written
/// when it is done or loses the focus as a whole number of seconds, 0 for text
/// that is none; "sec" beside it.
private struct SecondsField: View {
    let value: String
    let enabled: Bool
    let onChange: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.orcaCatalog) private var catalog

    init(value: String, enabled: Bool, onChange: @escaping (String) -> Void) {
        self.value = value
        self.enabled = enabled
        self.onChange = onChange
        _text = State(initialValue: value)
    }

    var body: some View {
        OrcaTextField(text, onValueChange: { typed in text = String(typed.filter(\.isKotlinDigit)) }, unit: catalog.translate("sec"), enabled: enabled)
            .numberKeyboard()
            .onSubmit { focused = false }
            .focused($focused)
            .frame(width: secondsWidth)
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused && !isFocused {
                    // wxString::ToLong(), and "%ld" of what it read.
                    let seconds = String(text.toLongOrNull() ?? 0)
                    text = seconds
                    onChange(seconds)
                }
            }
            // remember(value): the field shows a value that changed.
            .onChange(of: value) { text = value }
    }
}

extension View {
    /// KeyboardOptions(keyboardType = KeyboardType.Number or Decimal, imeAction =
    /// ImeAction.Done): iOS's number pad has no return key, which Done needs, so
    /// the field takes the keyboard of numbers and punctuation, as the settings'
    /// fields do; KeyboardActions(onDone) is the caller's onSubmit.
    fileprivate func numberKeyboard() -> some View {
        keyboardType(.numbersAndPunctuation)
            .submitLabel(.done)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}

/// create_item_language_combobox()'s question before another language: the
/// app's screen is built again in it. Its title is OrcaSlicer's L(), which
/// leaves it untranslated.
///
/// iOS's alert, shown while `language` is set: OK and Cancel. iOS shows the app
/// in the language from its next start, as the question says.
private struct LanguageDialog: ViewModifier {
    let language: OrcaLanguage?
    let onContinue: (OrcaLanguage) -> Void
    let onCancel: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert("Language selection", value: language) { chosen in
            Button(catalog.translate("OK")) { onContinue(chosen) }
            Button(catalog.translate("Cancel"), role: .cancel, action: onCancel)
        } message: { _ in
            Text(catalog.translate("Switching languages requires the application to restart.\n") + "\n" + catalog.translate("Do you want to continue?"))
        }
    }
}

extension View {
    /// LanguageDialog while `language` is set.
    fileprivate func languageDialog(_ language: OrcaLanguage?, onContinue: @escaping (OrcaLanguage) -> Void, onCancel: @escaping () -> Void) -> some View {
        modifier(LanguageDialog(language: language, onContinue: onContinue, onCancel: onCancel))
    }
}

/// create_item_checkbox() for "Remove mixed temperature restriction": the
/// warning, with its link to Bambu Lab's wiki; only Yes turns the restriction off.
///
/// DialogSheet, shown while `isPresented`, as an alert has no room for the
/// link: Cancel at the start of its bar and Yes at its end, No under the
/// warning; a swipe down is Cancel.
private struct MixedTemperatureDialog: ViewModifier {
    let isPresented: Bool
    let onEnable: () -> Void
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            MixedTemperatureContent(onEnable: onEnable, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// MixedTemperatureDialog while `isPresented`.
    fileprivate func mixedTemperatureDialog(isPresented: Bool, onEnable: @escaping () -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(MixedTemperatureDialog(isPresented: isPresented, onEnable: onEnable, onDismiss: onDismiss))
    }
}

private struct MixedTemperatureContent: View {
    let onEnable: () -> Void
    let onDismiss: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // The wiki in Chinese for an app in Chinese, in English otherwise.
        let region = orcaLanguageOf(appLocale()).canonicalName.contains("zh") ? "zh" : "en"
        DialogSheet(
            catalog.translate("Bed Temperature Difference Warning"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("Yes"), action: onEnable)
        ) {
            Text(
                catalog.translate(
                    "Using filaments with significantly different temperatures may cause:\n" +
                        "• Extruder clogging\n" +
                        "• Nozzle damage\n" +
                        "• Layer adhesion issues\n\n" +
                        "Continue with enabling this feature?"
                )
            )
            .font(theme.typography.body14)
            // String.format(region) of the wiki's address.
            OrcaLink(catalog.translate("Click Wiki for help.")) { openInBrowser(openURL, mixedTemperatureWiki.replacingOccurrences(of: "%s", with: region)) }
            OrcaButton(catalog.translate("No"), onClick: onDismiss, style: .regular)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)
        }
    }
}

/// Kotlin's Double.coerceIn(): the bounds for a value beyond them, the value
/// otherwise, NaN as it is.
private func coerceIn(_ value: Double, _ minimumValue: Double, _ maximumValue: Double) -> Double {
    if value < minimumValue { return minimumValue }
    if value > maximumValue { return maximumValue }
    return value
}

private let controlWidth: CGFloat = 150
private let secondsWidth: CGFloat = 97

/// The break between the two tooltips of an item.
private let paragraph = "\n\n"
private let mixedTemperatureWiki = "https://wiki.bambulab.com/%s/filament-acc/filament/h2d-filament-config-limit"

/// create_item_label(): the wiki's pages, which an item names.
private let wiki = "https://www.orcaslicer.com/wiki/"

private let dots = "..."
