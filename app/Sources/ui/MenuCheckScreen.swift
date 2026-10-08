import CoreDesignSystem
import SwiftUI

// A temporary screen of stage M2: does OrcaContextMenu open iOS's own menu at
// a point of a view without a long press, as the plate view asks for its
// object's menu? A tap opens it there; -OpenMenuAt x,y (in points) opens it at
// once, for a screenshot. Launch with -OrcinusMenuCheck.

struct MenuCheckScreen: View {
    @State private var expanded = false
    @State private var position = CGPoint.zero
    @State private var checked = true
    @State private var chosen = "Nothing chosen"
    @Environment(\.displayScale) private var displayScale
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ZStack(alignment: .top) {
            theme.colors.canvas
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    open(at: point)
                }
                .orcaContextMenu(expanded: expanded, position: position, onDismissRequest: { expanded = false }) {
                    OrcaMenuItem("Add instance", onClick: { chosen = "Add instance" })
                    OrcaMenuItem("Remove instance", onClick: {}, enabled: false)
                    OrcaMenuSeparator()
                    OrcaMenuCheckItem("Printable", checked: checked, onClick: { checked.toggle() })
                    OrcaSubmenu("Change filament") {
                        for slot in 1...3 {
                            OrcaMenuItem("Filament \(slot)", onClick: { chosen = "Filament \(slot)" }, leading: .filamentSlot(slot, slot == 2 ? .yellow : nil))
                        }
                    }
                    OrcaMenuSeparator()
                    OrcaMenuItem("Split to objects", onClick: { chosen = "Split" }, leading: .icon(.menuSplitObjects))
                    OrcaSubmenu("Disabled submenu", enabled: false) {
                        OrcaMenuItem("Hidden", onClick: {})
                    }
                }
            Text("\(chosen) · menu \(expanded ? "open" : "closed")")
                .font(theme.typography.body14)
                .padding(12)
        }
        .onAppear {
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-OpenMenuAt"), let value = arguments.dropFirst(index + 1).first {
                let parts = value.split(separator: ",").compactMap { Double($0) }
                if parts.count == 2 {
                    // After the first layout, as a finger would open it.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { open(at: CGPoint(x: parts[0], y: parts[1])) }
                }
            }
        }
    }

    private func open(at point: CGPoint) {
        // OrcaContextMenu takes pixels, as Compose's IntOffset.
        position = CGPoint(x: point.x * displayScale, y: point.y * displayScale)
        expanded = true
    }
}
