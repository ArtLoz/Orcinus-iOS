// Port of :storage:api SystemFonts.kt of the Android version.

/// The fonts the phone has, which OrcaSlicer's text tool offers, as the
/// desktop app offers the fonts the computer has (wxFontEnumerator).
///
/// `fontFiles`: The font files, each once.
public typealias SystemFonts = @Sendable () async -> [String]
