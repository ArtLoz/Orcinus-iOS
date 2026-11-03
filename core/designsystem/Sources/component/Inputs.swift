import SwiftUI
import Synchronization

/// OrcaSlicer's parameter input (Widgets/TextInput): a thin bordered box with an
/// optional unit on the right, then `trailing` content at the edge of the box,
/// such as the drop-down arrow of an editable combo box (Widgets/ComboBox). The
/// border turns to the accent colour on focus. `hint` shows while the box is
/// empty, as a search control's descriptive text does.
///
/// The field is SwiftUI's TextField, which shows `value`, as Compose's does: an
/// edit `onValueChange` turns down goes back to `value` (iOS: FieldAnswers says
/// when the field reads the answer). The Android version's
/// keyboardOptions and keyboardActions are the field's modifiers, which reach
/// it inside, as `.orcaNumberKeyboard(.decimalPad)`, `.submitLabel(.done)` and
/// `.onSubmit { … }`. `textStyle` nil is the theme's body14.
public struct OrcaTextField<Trailing: View>: View {
    private let value: String
    private let onValueChange: (String) -> Void
    private let unit: String?
    private let enabled: Bool
    private let textStyle: Font?
    private let trailing: Trailing?
    private let hint: String?
    @FocusState private var focused: Bool
    // What the field shows: `value`, and an edit until onValueChange answers it.
    @State private var shown: String
    // The edits sent to onValueChange and the caller's answers to them.
    @State private var answers: FieldAnswers
    // Which of the caller's updates made this field (FieldAnswers.made()).
    private let made = FieldAnswers.made()
    @Environment(\.orcaTheme) private var theme

    public init(
        _ value: String,
        onValueChange: @escaping (String) -> Void,
        unit: String? = nil,
        enabled: Bool = true,
        textStyle: Font? = nil,
        @ViewBuilder trailing: () -> Trailing,
        hint: String? = nil
    ) {
        self.value = value
        self.onValueChange = onValueChange
        self.unit = unit
        self.enabled = enabled
        self.textStyle = textStyle
        self.trailing = trailing()
        self.hint = hint
        _shown = State(initialValue: value)
        _answers = State(initialValue: FieldAnswers(value))
    }

    public var body: some View {
        let colors = theme.colors
        let style = textStyle ?? theme.typography.body14
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if let hint, shown.isEmpty {
                    Text(hint)
                        .font(style)
                        .foregroundStyle(colors.textSide)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                // The hint above is the placeholder; the label names the field to VoiceOver.
                TextField(text: $shown, prompt: Text(verbatim: "")) { Text(hint ?? "") }
                    .font(style)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .tint(colors.accent)
                    .focused($focused)
                    .disabled(!enabled)
                    .onChange(of: shown) {
                        guard let edit = answers.send(shown) else { return }
                        onValueChange(shown)
                        // An edit the caller turns down leaves its value as it was, and makes no update.
                        Task {
                            do { try await Task.sleep(for: FieldAnswers.patience) } catch { return }
                            if let kept = answers.turnedDown(edit), shown != kept { shown = kept }
                        }
                    }
                    // The caller's update, with its answer: an edit it turned
                    // down or changed goes back to `value`, as does the field
                    // whose value the caller changed itself.
                    .onChange(of: made) {
                        if let answer = answers.answer(value, made: made, shown: shown), shown != answer { shown = answer }
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let unit {
                Text(unit)
                    .font(theme.typography.body12)
                    .foregroundStyle(colors.textSide)
                    .padding(.leading, 6)
            }
            if let trailing {
                trailing
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, trailing == nil ? 8 : 0)
        .frame(height: theme.dimensions.parameterControlHeight)
        .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
        .overlay(theme.shapes.control.strokeBorder(focused ? colors.accent : colors.border, lineWidth: 1))
        // A tap anywhere in the box edits it, as the whole box is the field on Android.
        .contentShape(Rectangle())
        .onTapGesture {
            if enabled { focused = true }
        }
        #if os(iOS)
        .onAppear { NumberKeyboardTraits.install() }
        #endif
    }
}

extension OrcaTextField where Trailing == EmptyView {
    public init(
        _ value: String,
        onValueChange: @escaping (String) -> Void,
        unit: String? = nil,
        enabled: Bool = true,
        textStyle: Font? = nil,
        hint: String? = nil
    ) {
        self.value = value
        self.onValueChange = onValueChange
        self.unit = unit
        self.enabled = enabled
        self.textStyle = textStyle
        self.trailing = nil
        self.hint = hint
        _shown = State(initialValue: value)
        _answers = State(initialValue: FieldAnswers(value))
    }
}

#if os(iOS)
extension View {
    /// KeyboardOptions(keyboardType = KeyboardType.Number or Decimal) of an
    /// OrcaTextField: iOS's keyboard `type`, which suggests and corrects
    /// nothing, as Android's keyboards of numbers do. iOS's keyboard of numbers
    /// and punctuation, and a tablet's of numbers, have the letters too, with
    /// the bar of suggested words over the keys, the corrections of text and
    /// the smart dashes and quotes ("1--2" became "1–2", '3' became ‘3’): they
    /// are off (the dashes and quotes by NumberKeyboardTraits).
    public func orcaNumberKeyboard(_ type: UIKeyboardType) -> some View {
        keyboardType(type)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
    }
}

/// iOS: SwiftUI's TextField has no setting of the smart dashes and quotes, and
/// `autocorrectionDisabled()` leaves them on: once an OrcaTextField has shown,
/// a field of a keyboard of numbers has them turned off as it begins editing,
/// and its keyboard takes them anew.
@MainActor
private enum NumberKeyboardTraits {
    private static var installed = false
    private static let numberKeyboards: Set<UIKeyboardType> = [.numberPad, .decimalPad, .numbersAndPunctuation]

    static func install() {
        if installed { return }
        installed = true
        NotificationCenter.default.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: .main) { note in
            // Posted on the main queue, by the field of the main thread.
            nonisolated(unsafe) let object = note.object
            MainActor.assumeIsolated {
                guard let field = object as? UITextField, numberKeyboards.contains(field.keyboardType) else { return }
                if field.smartDashesType == .no && field.smartQuotesType == .no { return }
                field.smartDashesType = .no
                field.smartQuotesType = .no
                field.smartInsertDeleteType = .no
                field.reloadInputViews()
            }
        }
    }
}
#endif

/// iOS: when an OrcaTextField reads its caller's answer to an edit.
///
/// The caller answers onValueChange with the `value` of the field it makes in
/// its next update, which SwiftUI may run after the field's own. A field in a
/// dialog sheet stands in the sheet's NavigationStack, whose hosting controller
/// is another than the one of the caller holding its value: it updates first,
/// the field the caller made before the edit, with the value from before it.
/// Taken for the answer, that value took the edit back, and the keyboard lost
/// the keys it was typing meanwhile (the measuring tool's Edit to scale read
/// 23138 or 28 for 23.138). Each field the caller makes is numbered, and only a
/// field made after the edit brings its answer. An edit the caller turns down
/// makes no field: the field goes back to the caller's value once no answer
/// has come for a while.
@MainActor
private final class FieldAnswers {
    /// How long the field waits for the answer to an edit before it takes the edit as turned down.
    static let patience = Duration.milliseconds(300)

    /// How many fields the callers have made.
    private nonisolated static let count = Atomic<Int>(0)

    /// The number of a field a caller makes: the fields made before it have smaller ones.
    nonisolated static func made() -> Int {
        count.add(1, ordering: .relaxed).newValue
    }

    /// The text the field and its caller last agreed on: the latest edit
    /// sent, or the caller's value the field took. A text the field shows
    /// that differs from it is an edit the field has not sent yet.
    private var agreed: String
    /// The caller's value, from the latest field it made after the edits.
    private var value: String
    /// How many edits were sent.
    private var edits = 0
    /// The number of the latest field made when the latest edit was sent, nil once that edit has its answer.
    private var sentAfter: Int?

    init(_ value: String) {
        agreed = value
        self.value = value
    }

    /// The field shows `shown`: the number of the edit to hand on to
    /// onValueChange, nil when the caller holds that text already.
    func send(_ shown: String) -> Int? {
        if shown == agreed { return nil }
        agreed = shown
        edits &+= 1
        sentAfter = Self.count.load(ordering: .relaxed)
        return edits
    }

    /// The caller made the field number `made` with `value`: the text the
    /// field shows from now on, or nil while it keeps `shown`, as that field
    /// was made before the latest edit, or the user typed after that edit.
    func answer(_ value: String, made: Int, shown: String) -> String? {
        if let sentAfter, made <= sentAfter { return nil }
        sentAfter = nil
        self.value = value
        if shown != agreed { return nil }
        agreed = value
        return value
    }

    /// No answer has come to the edit number `edit`: the caller's value the
    /// field goes back to, nil once the edit has its answer or another edit
    /// was sent.
    func turnedDown(_ edit: Int) -> String? {
        guard edit == edits, sentAfter != nil else { return nil }
        sentAfter = nil
        agreed = value
        return value
    }
}

/// The closed state of OrcaSlicer's combo box: bordered field, selected text, and
/// its drop_down arrow. `leading` holds content such as a filament colour slot.
///
/// The Android version opens a DropdownMenu under the field from its onClick;
/// here the field can take that menu itself (`menu`), iOS's menu of
/// OrcaSlicer's items, which a tap on the field opens.
public struct OrcaComboField<Leading: View>: View {
    private let text: String
    private let enabled: Bool
    private let onClick: (() -> Void)?
    private let menu: [OrcaMenuElement]?
    private let leading: Leading
    @Environment(\.orcaTheme) private var theme

    public init(_ text: String, enabled: Bool = true, onClick: (() -> Void)? = nil, @ViewBuilder leading: () -> Leading) {
        self.text = text
        self.enabled = enabled
        self.onClick = onClick
        self.menu = nil
        self.leading = leading()
    }

    /// The field whose tap opens `menu`: OrcaComboField with the DropdownMenu its onClick expands.
    public init(
        _ text: String,
        enabled: Bool = true,
        @OrcaMenuBuilder menu: () -> [OrcaMenuElement],
        @ViewBuilder leading: () -> Leading
    ) {
        self.text = text
        self.enabled = enabled
        self.onClick = nil
        self.menu = menu()
        self.leading = leading()
    }

    public var body: some View {
        if let menu {
            Menu {
                OrcaMenuContent(menu)
            } label: {
                ComboFieldBody(text: text, enabled: enabled, arrow: true, leading: leading)
            }
            .menuStyle(.button)
            // A menu hands its label's button style to its items too, whose
            // picks a ripple's style loses: the field's body ripples itself.
            .buttonStyle(.orcaPlain)
            .disabled(!enabled)
        } else if let onClick {
            Button(action: onClick) {
                ComboFieldBody(text: text, enabled: enabled, arrow: true, leading: leading)
            }
            .buttonStyle(.orcaPlain)
            .disabled(!enabled)
        } else {
            ComboFieldBody(text: text, enabled: enabled, arrow: false, leading: leading)
        }
    }
}

extension OrcaComboField where Leading == EmptyView {
    public init(_ text: String, enabled: Bool = true, onClick: (() -> Void)? = nil) {
        self.init(text, enabled: enabled, onClick: onClick) { EmptyView() }
    }

    /// The field whose tap opens `menu`, with nothing before its text.
    public init(_ text: String, enabled: Bool = true, @OrcaMenuBuilder menu: () -> [OrcaMenuElement]) {
        self.init(text, enabled: enabled, menu: menu) { EmptyView() }
    }
}

/// What OrcaComboField draws, and OrcaComboBox in its menu's place.
private struct ComboFieldBody<Leading: View>: View {
    let text: String
    let enabled: Bool
    let arrow: Bool
    let leading: Leading
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            leading
            Text(text)
                .font(theme.typography.body14)
                .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if arrow {
                OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.iconSmall)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: theme.dimensions.controlHeight)
        .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
        // clip(shapes.control).clickable(): the field that opens something ripples.
        .modifier(ComboFieldIndication(shown: arrow, shape: theme.shapes.control))
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/// The ripple of a field whose tap opens its list.
private struct ComboFieldIndication: ViewModifier {
    let shown: Bool
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if shown {
            content.indication(in: shape)
        } else {
            content
        }
    }
}

/// OrcaSlicer's combo box: OrcaComboField with a drop-down list, the checked
/// item marked. The list is iOS's own menu, which marks the selected item with
/// its check mark.
public struct OrcaComboBox<T: Hashable, Leading: View>: View {
    private let items: [T]
    private let selected: T
    private let label: (T) -> String
    private let onSelect: (T) -> Void
    private let enabled: Bool
    private let leading: Leading
    private let itemLeading: ((T) -> Image)?
    @Environment(\.orcaTheme) private var theme

    /// `itemLeading` is what stands before every item of the list, as
    /// OrcaSlicer's BitmapComboBox draws an icon: an image, which iOS's menu
    /// draws beside the item's text.
    public init(
        items: [T],
        selected: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void,
        enabled: Bool = true,
        @ViewBuilder leading: () -> Leading,
        itemLeading: ((T) -> Image)? = nil
    ) {
        self.items = items
        self.selected = selected
        self.label = label
        self.onSelect = onSelect
        self.enabled = enabled
        self.leading = leading()
        self.itemLeading = itemLeading
    }

    public var body: some View {
        Menu {
            Picker(selection: Binding(get: { selected }, set: { onSelect($0) })) {
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]
                    if let itemLeading {
                        Label {
                            Text(label(item))
                        } icon: {
                            itemLeading(item)
                        }
                        .tag(item)
                    } else {
                        Text(label(item)).tag(item)
                    }
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            ComboFieldBody(text: label(selected), enabled: enabled, arrow: true, leading: leading)
        }
        .menuStyle(.button)
        // The field's body ripples, as OrcaComboField's menu does.
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
    }
}

extension OrcaComboBox where Leading == EmptyView {
    public init(
        items: [T],
        selected: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void,
        enabled: Bool = true,
        itemLeading: ((T) -> Image)? = nil
    ) {
        self.init(items: items, selected: selected, label: label, onSelect: onSelect, enabled: enabled, leading: { EmptyView() }, itemLeading: itemLeading)
    }
}

/// Above this a swatch is pale enough to take dark text.
private let lightSwatch: Float = 0.45

/// The numbered square of a filament slot, filled with the filament colour;
/// `color` nil is the theme's accent.
public struct OrcaFilamentSlot: View {
    private let number: Int
    private let color: Color?
    @Environment(\.orcaTheme) private var theme
    @Environment(\.self) private var environment

    public init(_ number: Int, color: Color? = nil) {
        self.number = number
        self.color = color
    }

    public var body: some View {
        let fill = color ?? theme.colors.accent
        // A pale filament needs dark text over it, as OrcaSlicer's own colour
        // fields pick the ink for the swatch they stand on.
        Text(String(number))
            .font(theme.typography.body13)
            .foregroundStyle(luminance(of: fill) > lightSwatch ? Color.black : Color.white)
            .frame(width: 22, height: 22)
            .background(fill)
    }

    /// Compose's Color.luminance(): the relative luminance of the linear components.
    private func luminance(of color: Color) -> Float {
        let resolved = color.resolve(in: environment)
        let luminance = 0.2126 * resolved.linearRed + 0.7152 * resolved.linearGreen + 0.0722 * resolved.linearBlue
        return min(max(luminance, 0), 1)
    }
}

/// A leading icon for combo fields, spaced like OrcaSlicer's preset icons.
public struct OrcaFieldIcon: View {
    private let icon: OrcaIconName
    @Environment(\.orcaTheme) private var theme

    public init(_ icon: OrcaIconName) {
        self.icon = icon
    }

    public var body: some View {
        OrcaIconView(icon, tint: theme.colors.textSide, size: theme.dimensions.iconSmall)
            .padding(.trailing, 8)
    }
}

/// OrcaSlicer's SpinInput (Widgets/SpinInput): a whole number with its unit
/// between the decrease and increase arrows, kept within `range` and moved by
/// `step`. A disabled one only shows its value.
public struct OrcaSpinInput: View {
    private let value: Int
    private let onValueChange: (Int) -> Void
    private let range: ClosedRange<Int>
    private let decreaseDescription: String
    private let increaseDescription: String
    private let step: Int
    private let unit: String?
    private let enabled: Bool
    @Environment(\.orcaTheme) private var theme

    public init(
        _ value: Int,
        onValueChange: @escaping (Int) -> Void,
        range: ClosedRange<Int>,
        decreaseDescription: String,
        increaseDescription: String,
        step: Int = 1,
        unit: String? = nil,
        enabled: Bool = true
    ) {
        self.value = value
        self.onValueChange = onValueChange
        self.range = range
        self.decreaseDescription = decreaseDescription
        self.increaseDescription = increaseDescription
        self.step = step
        self.unit = unit
        self.enabled = enabled
    }

    public var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            SpinArrow(icon: .spinDec, description: decreaseDescription, enabled: enabled && value > range.lowerBound) {
                onValueChange((value - step).clamped(to: range))
            }
            Text(unit.map { "\(value) \($0)" } ?? String(value))
                .font(theme.typography.body14)
                .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                .multilineTextAlignment(.center)
                .orcaFirstLine(alignment: .center)
                .frame(maxWidth: .infinity)
            SpinArrow(icon: .spinInc, description: increaseDescription, enabled: enabled && value < range.upperBound) {
                onValueChange((value + step).clamped(to: range))
            }
        }
        .frame(height: theme.dimensions.parameterControlHeight)
        .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
    }
}

private struct SpinArrow: View {
    let icon: OrcaIconName
    let description: String
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            OrcaIconView(icon, tint: enabled ? colors.textSide : colors.textDisabled, size: theme.dimensions.iconSmall)
                .frame(width: theme.dimensions.parameterControlHeight, height: theme.dimensions.parameterControlHeight)
        }
        .buttonStyle(.clickable)
        .disabled(!enabled)
        .accessibilityLabel(description)
    }
}

private extension Int {
    /// Kotlin's coerceIn(range).
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
