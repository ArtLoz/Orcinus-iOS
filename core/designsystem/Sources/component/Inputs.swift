import SwiftUI

/// OrcaSlicer's parameter input (Widgets/TextInput): a thin bordered box with an
/// optional unit on the right, then `trailing` content at the edge of the box,
/// such as the drop-down arrow of an editable combo box (Widgets/ComboBox). The
/// border turns to the accent colour on focus. `hint` shows while the box is
/// empty, as a search control's descriptive text does.
///
/// The field is SwiftUI's TextField, which shows `value`, as Compose's does: an
/// edit `onValueChange` turns down goes back to `value`. The Android version's
/// keyboardOptions and keyboardActions are the field's modifiers, which reach
/// it inside, as `.keyboardType(.decimalPad)`, `.submitLabel(.done)` and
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
    // Counts the edits sent to onValueChange, so that the field reads each answer.
    @State private var edits = 0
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
                        guard shown != value else { return }
                        onValueChange(shown)
                        edits &+= 1
                    }
                    // The answer has come with the next update: an edit
                    // onValueChange turned down goes back to `value`.
                    .onChange(of: edits) {
                        if shown != value { shown = value }
                    }
                    .onChange(of: value) {
                        if shown != value { shown = value }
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
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        .contentShape(Rectangle())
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
        .buttonStyle(.orcaPlain)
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
