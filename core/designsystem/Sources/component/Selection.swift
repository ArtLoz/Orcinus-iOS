import SwiftUI

// The switch of the desktop app is 48 x 18 points with its dots 15 points
// apart; on a phone it takes a finger-sized area around that track.
private let modeSwitchModes = 3
private let modeSwitchTrackWidth: CGFloat = 48
private let modeSwitchDotCentre: CGFloat = 9
private let modeSwitchDotStep: CGFloat = 15
private let modeSwitchTouchWidth: CGFloat = 96
private let modeSwitchTouchHeight: CGFloat = 40

// A tap on a check box, radio button, or switch ripples in a circle around the
// box or the thumb, as Material's own do, not over the square that takes it.
private let selectionRipple = OrcaRipple(bounded: false, radius: 20)

/// OrcaSlicer's check box, drawn with its own check_on / check_off /
/// check_half icons. A nil `checked` shows the mixed state.
public struct OrcaCheckBox: View {
    private let checked: Bool?
    private let onCheckedChange: ((Bool) -> Void)?
    private let enabled: Bool
    @Environment(\.orcaTheme) private var theme

    public init(checked: Bool?, onCheckedChange: ((Bool) -> Void)?, enabled: Bool = true) {
        self.checked = checked
        self.onCheckedChange = onCheckedChange
        self.enabled = enabled
    }

    public var body: some View {
        let icon: OrcaIconName = switch checked {
        case true?: enabled ? .checkOn : .checkOnDisabled
        case false?: enabled ? .checkOff : .checkOffDisabled
        case nil: enabled ? .checkHalf : .checkHalfDisabled
        }
        let box = OrcaIconView(icon, size: theme.dimensions.checkBox)
            .orcaMinimumTouchTarget()
        if let onCheckedChange {
            OrcaToggle(isOn: checked, ripple: selectionRipple, onToggle: { onCheckedChange(checked != true) }) { box }
                .disabled(!enabled)
        } else {
            box
        }
    }
}

/// OrcaSlicer's radio button (Widgets/RadioBox), drawn with its own radio_on /
/// radio_off icons: one choice of a group.
public struct OrcaRadioButton: View {
    private let selected: Bool
    private let onClick: (() -> Void)?
    private let enabled: Bool
    @Environment(\.orcaTheme) private var theme

    public init(selected: Bool, onClick: (() -> Void)?, enabled: Bool = true) {
        self.selected = selected
        self.onClick = onClick
        self.enabled = enabled
    }

    public var body: some View {
        let icon: OrcaIconName = if !enabled { .radioDisabled } else if selected { .radioOn } else { .radioOff }
        let circle = OrcaIconView(icon, size: theme.dimensions.checkBox)
            .orcaMinimumTouchTarget()
        if let onClick {
            Button(action: onClick) { circle }
                .buttonStyle(OrcaClickableButtonStyle(selectionRipple))
                .disabled(!enabled)
                .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            circle
        }
    }
}

/// OrcaSlicer's toggle switch (Widgets/SwitchButton): grey track, accent thumb
/// when on. A `mixed` switch stands for values that differ, as the half-checked
/// check box (CheckBox::SetHalfChecked()) does: the thumb in the middle, and a
/// tap switches it on. Without `onCheckedChange` it only shows the state, for a
/// row that toggles as a whole.
public struct OrcaSwitch: View {
    private let checked: Bool
    private let onCheckedChange: ((Bool) -> Void)?
    private let enabled: Bool
    private let mixed: Bool
    @Environment(\.orcaTheme) private var theme

    public init(checked: Bool, onCheckedChange: ((Bool) -> Void)?, enabled: Bool = true, mixed: Bool = false) {
        self.checked = checked
        self.onCheckedChange = onCheckedChange
        self.enabled = enabled
        self.mixed = mixed
    }

    public var body: some View {
        let colors = theme.colors
        let on = checked && !mixed
        let thumbOffset: CGFloat = if mixed { 10 } else if on { 18 } else { 2 }
        // The track is not clipped, so the ripple of the thumb spreads past it.
        let track = Capsule(style: .circular)
            .fill(on && enabled ? colors.accent.opacity(0.35) : colors.switchTrack)
            .frame(width: 36, height: 20)
            .overlay(alignment: .topLeading) {
                Circle()
                    .fill(!enabled ? colors.textDisabledOnBox : on ? colors.accent : colors.switchThumb)
                    .frame(width: 16, height: 16)
                    // A switch without its own toggle ripples nothing: the row around it does.
                    .modifier(ThumbIndication(shown: onCheckedChange != nil))
                    .offset(x: thumbOffset, y: 2)
                    .animation(.composeSpring, value: thumbOffset)
            }
            .orcaMinimumTouchTarget()
        if let onCheckedChange {
            OrcaToggle(isOn: mixed ? nil : checked, ripple: nil, onToggle: { onCheckedChange(mixed ? true : !checked) }) { track }
                .disabled(!enabled)
        } else {
            track
        }
    }
}

/// The thumb's ripple, the press of the switch's own toggle.
private struct ThumbIndication: ViewModifier {
    let shown: Bool

    func body(content: Content) -> some View {
        if shown {
            content.indication(selectionRipple)
        } else {
            content
        }
    }
}

/// OrcaSlicer's two-state switch board, as "Global | Objects" above the
/// process settings: the selected option is filled with the accent colour. The
/// option at `modifiedIndex` takes the modified label colour while it is not
/// selected (SwitchButton::SetTextColor2()).
public struct OrcaSegmentedSwitch: View {
    private let options: [String]
    private let selectedIndex: Int
    private let onSelect: (Int) -> Void
    private let enabled: Bool
    private let modifiedIndex: Int?
    @Environment(\.orcaTheme) private var theme

    public init(
        _ options: [String],
        selectedIndex: Int,
        onSelect: @escaping (Int) -> Void,
        enabled: Bool = true,
        modifiedIndex: Int? = nil
    ) {
        self.options = options
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        self.enabled = enabled
        self.modifiedIndex = modifiedIndex
    }

    public var body: some View {
        let colors = theme.colors
        let shape = RoundedRectangle(cornerRadius: 12, style: .circular)
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let selected = index == selectedIndex
                Button { onSelect(index) } label: {
                    Text(options[index])
                        .font(theme.typography.body12)
                        .foregroundStyle(
                            !enabled ? colors.textDisabledOnBox
                                : selected ? colors.onAccent
                                : index == modifiedIndex ? colors.labelModified
                                : colors.textLabel
                        )
                        .orcaFirstLine()
                        .padding(.horizontal, 10)
                        .frame(maxHeight: .infinity)
                        .background(selected && enabled ? colors.accent : Color.clear, in: shape)
                }
                .buttonStyle(.orcaPlain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(height: 24)
        .background(colors.separator, in: shape)
        .disabled(!enabled)
        .accessibilityElement(children: .contain)
    }
}

/// OrcaSlicer's settings visibility switch (ModeSwitchButton): three dots on a
/// grey track that the accent fills up to the selected mode, simple, advanced,
/// or expert. In `developer` mode the switch shows "DEV" and selects nothing.
///
/// The desktop app picks the mode under the pointer; a phone has one small
/// switch and a wide finger, so a tap anywhere on it steps to the next mode and
/// round again. The dots move at once and the engine's answer confirms them.
public struct OrcaModeSwitch: View {
    private let selection: Int
    private let onSelect: (Int) -> Void
    private let contentDescription: String
    private let enabled: Bool
    private let developer: Bool
    // The mode the switch was last told to show, until the answer for it
    // arrives: a second tap steps on from there, not from the mode on screen.
    @State private var asked: Int?
    @Environment(\.orcaTheme) private var theme

    public init(
        selection: Int,
        onSelect: @escaping (Int) -> Void,
        contentDescription: String,
        enabled: Bool = true,
        developer: Bool = false
    ) {
        self.selection = selection
        self.onSelect = onSelect
        self.contentDescription = contentDescription
        self.enabled = enabled
        self.developer = developer
    }

    public var body: some View {
        let colors = theme.colors
        let track = colors.isDark ? Color(0xFF4A_4A51) : Color(0xFFD9_D9D9)
        let shown = asked ?? selection
        // The switch answers with its dot, as the desktop app does; the buttons
        // of OrcaSlicer have no highlight either.
        Button {
            let next = (shown + 1) % modeSwitchModes
            asked = next
            onSelect(next)
        } label: {
            ZStack(alignment: .topLeading) {
                if developer {
                    Text(verbatim: "DEV")
                        .font(theme.typography.body10)
                        .foregroundStyle(colors.textDimmed)
                        .frame(width: modeSwitchTrackWidth, height: 18)
                } else {
                    // The track to the selected dot, and the dots: the selected one larger.
                    Capsule(style: .circular)
                        .fill(colors.accent)
                        .frame(width: 18 + modeSwitchDotStep * CGFloat(shown), height: 18)
                    ForEach(0..<modeSwitchModes, id: \.self) { index in
                        let dot: CGFloat = index == shown ? 11.5 : 5.75
                        Circle()
                            .fill(index <= shown ? Color(0xFFFF_FEFE) : Color(0xFFEE_EEEE))
                            .frame(width: dot, height: dot)
                            .offset(x: modeSwitchDotCentre + modeSwitchDotStep * CGFloat(index) - dot / 2, y: 9 - dot / 2)
                    }
                }
            }
            .frame(width: modeSwitchTrackWidth, height: 18, alignment: .topLeading)
            .background(track)
            .clipShape(Capsule(style: .circular))
            .frame(width: modeSwitchTouchWidth, height: modeSwitchTouchHeight)
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled || developer)
        .accessibilityLabel(contentDescription)
        .onChange(of: selection) { asked = nil }
    }
}
