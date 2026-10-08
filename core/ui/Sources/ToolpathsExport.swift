// Port of :core:ui ToolpathsExport.kt of the Android version.

import SwiftUI

/// What writes the toolpaths: given the path of an OBJ file, it writes the file
/// with its materials beside it, and answers whether it could.
public typealias ToolpathsWriter = @MainActor (_ path: String) async -> Bool

extension EnvironmentValues {
    /// The writer of the toolpaths the preview shows, which the File menu's
    /// "Export toolpaths as OBJ" uses (GCodeViewer::export_toolpaths_to_obj()): it
    /// writes an OBJ file at the path it is given, with its materials beside it,
    /// and answers whether it could. The preview sets it while it shows toolpaths
    /// (MainFrame::can_export_toolpaths()) and clears it when it goes.
    ///
    /// LocalToolpathsExport, a MutableState the app's root provides: here the
    /// binding of the root's state, `.environment(\.toolpathsExport, $writer)`.
    @Entry public var toolpathsExport: Binding<ToolpathsWriter?> = .constant(nil)
}
