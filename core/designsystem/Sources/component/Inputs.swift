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
    // What the field shows: `value`, and an edit until onValueChange answers it;
    // with the edits sent to onValueChange and the caller's answers to them.
    @State private var answers: FieldAnswers
    // Draws the field again after an edit, and once the caller has turned one down.
    @State private var redraws = 0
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
        _answers = State(initialValue: FieldAnswers(value))
    }

    public var body: some View {
        let colors = theme.colors
        let style = textStyle ?? theme.typography.body14
        let _ = redraws
        // The caller's update, with its answer: an edit it turned down or changed
        // goes back to `value`, as does the field whose value the caller changed
        // itself. It is read here and not from an onChange of `made`: SwiftUI runs
        // an onChange once in a frame ("action tried to update multiple times per
        // frame"), and with two updates of the caller in one frame the field kept
        // the first's value, as the scale window's fields did.
        let shown = answers.text(value, made: made)
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if let hint, shown.isEmpty {
                    Text(hint)
                        .font(style)
                        .foregroundStyle(colors.textSide)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                // The hint above is the placeholder, so the field's own prompt is empty,
                // and an empty prompt takes the label's place for VoiceOver: it is named again.
                TextField(text: Binding(get: { answers.shown }, set: { edit($0) }), prompt: Text(verbatim: "")) { Text(hint ?? "") }
                    .font(style)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .tint(colors.accent)
                    .focused($focused)
                    .disabled(!enabled)
                    .accessibilityLabel(Text(hint ?? ""), isEnabled: hint != nil)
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
        .editsFieldOnTap($focused, enabled: enabled)
        #if os(iOS)
        .onAppear { NumberKeyboardTraits.install() }
        #endif
    }

    private func edit(_ text: String) {
        guard let edit = answers.send(text) else { return }
        redraws &+= 1
        onValueChange(text)
        // An edit the caller turns down leaves its value as it was, and makes no update.
        Task {
            do { try await Task.sleep(for: FieldAnswers.patience) } catch { return }
            if answers.turnedDown(edit) { redraws &+= 1 }
        }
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

    /// What the field shows: the latest edit sent, or the caller's value the field took.
    private(set) var shown: String
    /// The caller's value, from the latest field it made after the edits.
    private var value: String
    /// How many edits were sent.
    private var edits = 0
    /// The number of the latest field made when the latest edit was sent, nil once that edit has its answer.
    private var sentAfter: Int?

    init(_ value: String) {
        shown = value
        self.value = value
    }

    /// `text` was typed: the number of the edit to hand on to onValueChange,
    /// nil when the field shows that text already.
    func send(_ text: String) -> Int? {
        if text == shown { return nil }
        shown = text
        edits &+= 1
        sentAfter = Self.count.load(ordering: .relaxed)
        return edits
    }

    /// The caller made the field number `made` with `value`: the text the
    /// field shows from now on, which stays the latest edit while that field
    /// was made before it.
    func text(_ value: String, made: Int) -> String {
        if let sentAfter, made <= sentAfter { return shown }
        sentAfter = nil
        self.value = value
        shown = value
        return value
    }

    /// Whether the edit number `edit` has had no answer: the field is back at
    /// the caller's value. Not once the edit has its answer or another edit was sent.
    func turnedDown(_ edit: Int) -> Bool {
        guard edit == edits, sentAfter != nil else { return false }
        sentAfter = nil
        shown = value
        return true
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
    /// The colours of the filament, and whether they fade; nil for the slot of `color`.
    private let filament: (colors: [Color], gradient: Bool)?
    @Environment(\.orcaTheme) private var theme
    @Environment(\.self) private var environment

    public init(_ number: Int, color: Color? = nil) {
        self.number = number
        self.color = color
        filament = nil
    }

    /// The numbered swatch of a filament with its `colors`, as OrcaSlicer's
    /// sidebar draws it (get_extruder_color_icons()): an opaque colour as the
    /// slot of one colour, a translucent one over a checkerboard; two colours
    /// halve it, three and four split it into thirds and quarters, and more, or a
    /// `gradient`, fade from left to right (create_filament_bitmap()). The number
    /// over several colours is white with a dark outline.
    public init(_ number: Int, colors: [Color], gradient: Bool) {
        self.number = number
        color = nil
        filament = (colors, gradient)
    }

    public var body: some View {
        if let filament {
            if filament.colors.count == 1, filament.colors[0].resolve(in: environment).opacity >= 1 {
                slot(filament.colors[0])
            } else {
                several(filament.colors, gradient: filament.gradient)
            }
        } else {
            slot(color ?? theme.colors.accent)
        }
    }

    private func slot(_ fill: Color) -> some View {
        // A pale filament needs dark text over it, as OrcaSlicer's own colour
        // fields pick the ink for the swatch they stand on.
        Text(String(number))
            .font(theme.typography.body13)
            .foregroundStyle(luminance(of: fill) > lightSwatch ? Color.black : Color.white)
            .frame(width: 22, height: 22)
            .background(fill)
    }

    private func several(_ colors: [Color], gradient: Bool) -> some View {
        let single = colors.count == 1 ? colors[0].resolve(in: environment) : nil
        return ZStack {
            if let single {
                // get_extruder_color_icon(): the ink suits the colour over the checkerboard's average shade.
                let composite = { (channel: Float) -> Float in (channel * 255 * single.opacity + 236 * (1 - single.opacity)) / 255 }
                let luminance = 0.299 * composite(single.red) + 0.587 * composite(single.green) + 0.114 * composite(single.blue)
                Text(String(number)).foregroundStyle(luminance < 0.51 ? Color.white : Color.black)
            } else {
                // A thin dark outline in four directions, then the white number over it.
                ForEach(numberOutlineDirections, id: \.self) { direction in
                    Text(String(number))
                        .foregroundStyle(numberOutline)
                        .offset(x: direction.x * 0.75, y: direction.y * 0.75)
                        .accessibilityHidden(true)
                }
                Text(String(number)).foregroundStyle(Color.white)
            }
        }
        .font(theme.typography.body13)
        .frame(width: 22, height: 22)
        .background { OrcaFilamentSwatch(colors.isEmpty ? [defaultFilamentColor] : colors, gradient: gradient) }
    }

    /// Compose's Color.luminance(): the relative luminance of the linear components.
    private func luminance(of color: Color) -> Float {
        let resolved = color.resolve(in: environment)
        let luminance = 0.2126 * resolved.linearRed + 0.7152 * resolved.linearGreen + 0.0722 * resolved.linearBlue
        return min(max(luminance, 0), 1)
    }
}

/// A filament's colours without a number, as create_filament_bitmap() draws
/// them for FilamentPickerDialog; no colours leave it empty (wxNullColour).
/// It fills the frame it is given.
public struct OrcaFilamentSwatch: View {
    private let colors: [Color]
    private let gradient: Bool

    public init(_ colors: [Color], gradient: Bool) {
        self.colors = colors
        self.gradient = gradient
    }

    public var body: some View {
        Canvas { context, size in
            if !colors.isEmpty { drawFilamentColors(context, size, colors, gradient) }
        }
        .accessibilityHidden(true)
    }
}

/// create_filament_bitmap(), over BitmapDC's checkerboard where a colour is translucent.
private func drawFilamentColors(_ context: GraphicsContext, _ size: CGSize, _ colors: [Color], _ gradient: Bool) {
    let drawRect = { (color: Color, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) in
        context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
    }
    let width = size.width
    let height = size.height
    if colors.contains(where: { $0.resolve(in: context.environment).opacity < 1 }) {
        // checkerboard_brush(): squares of a fifth of the height, white and (217, 217, 217).
        let square = max(1, height / 5)
        drawRect(.white, 0, 0, width, height)
        var y: CGFloat = 0
        var row = 0
        while y < height {
            var x = row % 2 == 0 ? square : 0
            while x < width {
                drawRect(checkerGrey, x, y, min(square, width - x), min(square, height - y))
                x += 2 * square
            }
            y += square
            row += 1
        }
    }
    if colors.count == 1 {
        drawRect(colors[0], 0, 0, width, height)
    } else if gradient || colors.count > 4 {
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
        )
    } else if colors.count == 2 {
        let half = (width / 2).rounded(.down)
        drawRect(colors[0], 0, 0, half, height)
        drawRect(colors[1], half, 0, width - half, height)
    } else if colors.count == 3 {
        let third = (width / 3).rounded(.down)
        drawRect(colors[0], 0, 0, third, height)
        drawRect(colors[1], third, 0, third, height)
        drawRect(colors[2], 2 * third, 0, width - 2 * third, height)
    } else {
        let halfWidth = (width / 2).rounded(.up)
        let halfHeight = (height / 2).rounded(.up)
        drawRect(colors[0], 0, 0, halfWidth, halfHeight)
        drawRect(colors[1], halfWidth, 0, width - halfWidth, halfHeight)
        drawRect(colors[2], 0, halfHeight, halfWidth, height - halfHeight)
        drawRect(colors[3], halfWidth, halfHeight, width - halfWidth, height - halfHeight)
    }
}

/// get_extruder_color_icon()'s colour for a filament without colours.
private let defaultFilamentColor = Color(0xFF63_6363)

/// The outline of a multi-colour swatch's number, "#262E30".
private let numberOutline = Color(0xFF26_2E30)
private let numberOutlineDirections = [CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1)]

/// BitmapCache's checkerboard grey, (217, 217, 217).
private let checkerGrey = Color(0xFFD9_D9D9)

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
