import SwiftUI

// iOS: a stand-in for the port of Android's PageLayout.kt, which is on its
// way: the two members Home and Project use, with the port's signatures.

/// The widest a page's content gets on a large window.
public enum OrcaPageWidth {
    /// A settings page.
    public static let settings: CGFloat = 600

    /// A page of text and lists, such as About: lines a reader can follow.
    public static let text: CGFloat = 720

    /// The list of pages beside a page.
    public static let pageList: CGFloat = 240
}

extension View {
    /// Keeps a column of content at most `maxWidth` wide, in the middle of the width it has.
    public func orcaContentWidth(_ maxWidth: CGFloat) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}
