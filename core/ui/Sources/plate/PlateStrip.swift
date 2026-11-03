// Port of :core:ui plate/PlateStrip.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The plates of the project under the thumb. OrcaSlicer writes every plate's
/// number beside it (PartPlate::render_only_numbers) and draws its actions as
/// icons over it (render_icons), which a mouse hovers; on a phone the plates
/// are small and the icons smaller, so the numbers stand in a strip, a locked
/// plate's with the lock its icon shows. A tap on one selects the plate, as a
/// click on the plate does; holding one opens the plate's `actions`, as its
/// icons offer them.
///
/// The menu is iOS's context menu of the plate held, which iOS closes itself.
public struct PlateStrip<Leading: View, ItemBackground: View>: View {
    private let count: Int
    private let current: Int
    private let onSelect: (Int) -> Void
    private let enabled: Bool
    private let locked: Set<Int>
    private let leading: Leading
    private let itemBackground: (Int) -> ItemBackground
    private let actions: ((Int) -> [OrcaMenuElement])?
    @Environment(\.orcaTheme) private var theme

    public init(
        count: Int,
        current: Int,
        onSelect: @escaping (Int) -> Void,
        enabled: Bool,
        /// The locked plates, by index (PartPlate::is_locked).
        locked: Set<Int> = [],
        /// An item before the plates, such as the preview's all plates stats item.
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        /// What the plate at an index shows under its number, such as the preview's slice state of the plate.
        @ViewBuilder itemBackground: @escaping (_ index: Int) -> ItemBackground = { _ in EmptyView() },
        /// The actions of the plate at an index, the items of its menu.
        actions: ((_ index: Int) -> [OrcaMenuElement])? = nil
    ) {
        self.count = count
        self.current = current
        self.onSelect = onSelect
        self.enabled = enabled
        self.locked = locked
        self.leading = leading()
        self.itemBackground = itemBackground
        self.actions = actions
    }

    public var body: some View {
        let colors = theme.colors
        let lockedState = CoreUIStrings.plateLocked
        OrcaCanvasToolbar {
            leading
            ForEach(0..<count, id: \.self) { index in
                let selected = index == current
                let plate = Button { if !selected { onSelect(index) } } label: {
                    ZStack {
                        itemBackground(index)
                        Text(
                            // GLTexture::generate_from_text_string() for PartPlateList::m_idx_textures.
                            index < 9 ? "0\(index + 1)" : "\(index + 1)"
                        )
                        .foregroundStyle(enabled ? colors.onCanvasPanel : colors.textDisabledOnBox)
                        .font(theme.typography.head15)
                        if locked.contains(index) {
                            OrcaIconView(.plateLocked, size: 12)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        }
                    }
                    .frame(width: theme.dimensions.minimumTouchTarget - 8, height: theme.dimensions.minimumTouchTarget - 8)
                    .background(selected ? colors.accentSelected : Color.clear, in: theme.shapes.control)
                    .overlay(theme.shapes.control.strokeBorder(selected ? colors.accent : Color.clear, lineWidth: 1))
                    .contentShape(theme.shapes.control)
                }
                // The tile ripples within its rounded border.
                .buttonStyle(.clickable(in: theme.shapes.control))
                .disabled(!enabled)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityValue(locked.contains(index) ? lockedState : "")
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
                if enabled, let actions {
                    plate.orcaContextMenu { actions(index) }
                } else {
                    plate
                }
            }
        }
    }
}

/// What a plate's icons do (Plater::select_plate_by_hover_id), and whether each can.
public final class PlateIconActions: @unchecked Sendable {
    public let delete: () -> Void
    public let orient: () -> Void
    public let arrange: () -> Void
    public let lock: () -> Void
    public let settings: () -> Void
    public let moveToFront: () -> Void
    public let rename: () -> Void

    public init(
        delete: @escaping () -> Void,
        orient: @escaping () -> Void,
        arrange: @escaping () -> Void,
        lock: @escaping () -> Void,
        settings: @escaping () -> Void,
        moveToFront: @escaping () -> Void,
        rename: @escaping () -> Void
    ) {
        self.delete = delete
        self.orient = orient
        self.arrange = arrange
        self.lock = lock
        self.settings = settings
        self.moveToFront = moveToFront
        self.rename = rename
    }
}

/// The icons over a plate (PartPlate::render_icons) as a menu, with their
/// tooltips: remove, orient, arrange, lock, move to the front, and the name's
/// edit icon. `locked` shows the lock's state; orienting and arranging are
/// always there, as the desktop icons are, and warn on a locked plate;
/// removing needs a plate that is not the last one, and moving one that is not
/// the first.
public struct PlateMenuItems: OrcaMenuComponent {
    private let actions: PlateIconActions
    private let enabled: Bool
    private let locked: Bool
    private let deletable: Bool
    private let first: Bool
    private let customized: Bool
    private let catalog: OrcaCatalog

    public init(
        actions: PlateIconActions,
        enabled: Bool,
        locked: Bool,
        deletable: Bool,
        first: Bool,
        /// The plate has settings of its own, which its settings icon shows.
        customized: Bool,
        catalog: OrcaCatalog
    ) {
        self.actions = actions
        self.enabled = enabled
        self.locked = locked
        self.deletable = deletable
        self.first = first
        self.customized = customized
        self.catalog = catalog
    }

    private func item(_ icon: OrcaIconName, _ text: String, _ isEnabled: Bool, _ action: @escaping () -> Void) -> OrcaMenuItem {
        OrcaMenuItem(catalog.translate(text), onClick: action, enabled: enabled && isEnabled, leading: .icon(icon))
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        item(.plateClose, "Remove current plate (if not last one)", deletable, actions.delete)
        item(.plateOrient, "Auto orient objects on current plate", enabled, actions.orient)
        item(.plateArrange, "Arrange objects on current plate", enabled, actions.arrange)
        if locked {
            item(.plateLocked, "Unlock current plate", true, actions.lock)
        } else {
            item(.plateUnlocked, "Lock current plate", true, actions.lock)
        }
        item(customized ? .plateSettingsChanged : .plateSettings, "Customize current plate", true, actions.settings)
        item(.plateMoveFront, "Move plate to the front", !first, actions.moveToFront)
        item(.plateNameEdit, "Edit current plate name", true, actions.rename)
    }
}

/// PlateNameEditDialog: the plate's name, at most 250 characters, taken with OK.
///
/// A sheet, shown while `name` is set, with Cancel and OK in its bar.
public struct PlateNameDialog: ViewModifier {
    let name: String?
    let onDismiss: () -> Void
    let onConfirm: (String) -> Void

    public init(name: String?, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) {
        self.name = name
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: name, onDismissRequest: onDismiss) { name in
            PlateNameContent(name: name, onDismiss: onDismiss, onConfirm: onConfirm)
        }
    }
}

extension View {
    /// PlateNameDialog while `name` is set.
    public func plateNameDialog(name: String?, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) -> some View {
        modifier(PlateNameDialog(name: name, onDismiss: onDismiss, onConfirm: onConfirm))
    }
}

private struct PlateNameContent: View {
    let onDismiss: () -> Void
    let onConfirm: (String) -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(name: String, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) {
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        _text = State(initialValue: name)
    }

    var body: some View {
        DialogSheet(
            catalog.translate("Edit Plate Name"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK")) { onConfirm(text) }
        ) {
            Text(catalog.translate("Plate name"))
                .font(theme.typography.body14)
            OrcaTextField(text, onValueChange: { value in text = value.take(plateNameLength) })
                .submitLabel(.done)
                .onSubmit { onConfirm(text) }
                .padding(.top, 8)
        }
    }
}

/// The length PlateNameEditDialog's field takes.
private let plateNameLength = 250
