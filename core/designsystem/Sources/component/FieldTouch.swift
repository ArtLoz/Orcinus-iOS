import SwiftUI

extension View {
    /// The box of a text field: a tap anywhere in it edits the field, as the
    /// whole box is the field on Android. `focused` is the field's focus.
    ///
    /// iOS: the TextField takes the touches on its text alone, and SwiftUI may
    /// turn down the focus the rest of the box asks for. After the preview had
    /// been visited twice with a dialog's field edited in between, `focused =
    /// true` left it false for good, until a touch on some field's text. The
    /// field inside the box is therefore given the focus as that touch gives it,
    /// by UIKit, and SwiftUI follows.
    public func editsFieldOnTap(_ focused: FocusState<Bool>.Binding, enabled: Bool = true) -> some View {
        modifier(FieldTouch(focused: focused, enabled: enabled))
    }
}

private struct FieldTouch: ViewModifier {
    let focused: FocusState<Bool>.Binding
    let enabled: Bool
    #if os(iOS)
    @State private var box = FieldBox()
    #endif

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            #if os(iOS)
            .background { FieldBoxView(box: box).accessibilityHidden(true) }
            #endif
            .onTapGesture {
                if !enabled { return }
                #if os(iOS)
                if box.edit() { return }
                #endif
                focused.wrappedValue = true
            }
    }
}

#if os(iOS)
/// Where the box of a field stands among UIKit's views.
@MainActor
private final class FieldBox {
    weak var view: UIView?

    /// Gives the keyboard to the text field in the box; false when there is none to take it.
    func edit() -> Bool {
        guard let view, view.window != nil else { return false }
        // The nearest view that holds both the box and a field in it.
        var holder = view.superview
        while let candidates = holder {
            if let field = field(in: candidates, of: view) { return field.isFirstResponder || field.becomeFirstResponder() }
            holder = candidates.superview
        }
        return false
    }

    /// The text field under `holder` whose middle lies in the box.
    private func field(in holder: UIView, of box: UIView) -> UIView? {
        for child in holder.subviews where child !== box && !child.isHidden {
            if child is UITextField || child is UITextView {
                let middle = child.convert(CGPoint(x: child.bounds.midX, y: child.bounds.midY), to: box)
                if box.bounds.contains(middle) { return child }
            } else if let field = field(in: child, of: box) {
                return field
            }
        }
        return nil
    }
}

/// A clear view as large as the box, which takes no touches.
private struct FieldBoxView: UIViewRepresentable {
    let box: FieldBox

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        box.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { box.view = view }
}
#endif
