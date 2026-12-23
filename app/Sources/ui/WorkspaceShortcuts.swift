// Port of :app ui/WorkspaceShortcuts.kt of the Android version.

import CoreModel
import CoreUI
import SwiftUI

/// What MainFrame and the plater do with the shortcuts of the window itself:
/// the tab bar's Ctrl+Tab, the canvases' Tab and Shift+Tab, the char hook's
/// Ctrl+R and Ctrl+P, "?" with Help's "Keyboard Shortcuts", which opens
/// KBShortcutsDialog, and Space, which opens the Speed Dial. [page] is the tab
/// shown, which the keys go by.
///
/// iOS: a view that draws nothing, which the workspace places behind its
/// content; the dialog is presented from it.
struct WorkspaceShortcuts: View {
    let page: ShortcutPage
    /// The notebook's page after or before the one shown ("Switch table page"), as the tab bar selects it.
    let onSwitchTab: (_ forward: Bool) -> Void
    /// Plater::priv::select_next_view_3D(): Prepare and Preview, one for the other.
    let onSwitchPrepareAndPreview: () -> Void
    /// Plater::collapse_sidebar(!is_sidebar_collapsed())
    let onToggleSidebar: () -> Void
    /// m_slice_enable, and EVT_GLTOOLBAR_SLICE_PLATE with the Preview tab selected.
    let sliceEnabled: Bool
    let onSlicePlate: () -> Void
    let onOpenPreferences: () -> Void
    /// "Open the Speed Dial from the keyboard" (enable_speed_dial), without which Space goes on to the views.
    var speedDialEnabled = false
    /// GUI_App::open_speed_dial()
    var onOpenSpeedDial: () -> Void = {}
    @Environment(\.keyboardShortcuts) private var shortcuts
    @State private var shown = false

    var body: some View {
        // SideEffect { shortcuts?.page = page }
        let _ = (shortcuts?.page = page)
        Color.clear
            .shortcutHandler { action in
                switch action {
                case .switchTab(let tab): onSwitchTab(tab.forward)
                case .switchPrepareAndPreview: if page == .other { return false } else { onSwitchPrepareAndPreview() }
                case .collapseSidebar: onToggleSidebar()
                // MainFrame's char hook takes Ctrl+R whether the slice is enabled or not.
                case .slicePlate: if sliceEnabled { onSlicePlate() }
                case .preferences: onOpenPreferences()
                case .showShortcuts: shown = true
                // MainFrame's Shortcut::SpeedDial, while the Preferences let Space open it.
                case .openSpeedDial: if speedDialEnabled { onOpenSpeedDial() } else { return false }
                default: return false
                }
                return true
            }
            .keyboardShortcutsDialog(isPresented: shown, onDismiss: { shown = false })
    }
}
