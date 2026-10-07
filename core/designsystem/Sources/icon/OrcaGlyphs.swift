import SwiftUI

/// Small line glyphs for the preview's touch controls, which OrcaSlicer's
/// desktop GUI has no icons for. Drawn on a 24 unit grid; tint them.
enum OrcaGlyphs {
    static let play = glyph { path in
        path.move(to: CGPoint(x: 8, y: 5.5))
        path.addLine(to: CGPoint(x: 18.5, y: 12))
        path.addLine(to: CGPoint(x: 8, y: 18.5))
        path.closeSubpath()
    }

    static let pause = glyph { path in
        path.move(to: CGPoint(x: 8, y: 5.5))
        path.addLine(to: CGPoint(x: 8, y: 18.5))
        path.move(to: CGPoint(x: 16, y: 5.5))
        path.addLine(to: CGPoint(x: 16, y: 18.5))
    }

    static let chevronUp = glyph { path in
        path.move(to: CGPoint(x: 6.5, y: 14.5))
        path.addLine(to: CGPoint(x: 12, y: 9))
        path.addLine(to: CGPoint(x: 17.5, y: 14.5))
    }

    static let chevronDown = glyph { path in
        path.move(to: CGPoint(x: 6.5, y: 9.5))
        path.addLine(to: CGPoint(x: 12, y: 15))
        path.addLine(to: CGPoint(x: 17.5, y: 9.5))
    }

    static let plus = glyph { path in
        path.move(to: CGPoint(x: 12, y: 6.5))
        path.addLine(to: CGPoint(x: 12, y: 17.5))
        path.move(to: CGPoint(x: 6.5, y: 12))
        path.addLine(to: CGPoint(x: 17.5, y: 12))
    }

    static let minus = glyph { path in
        path.move(to: CGPoint(x: 6.5, y: 12))
        path.addLine(to: CGPoint(x: 17.5, y: 12))
    }

    /// One layer: a single slab.
    static let singleLayer = glyph { path in
        path.move(to: CGPoint(x: 4.5, y: 12))
        path.addLine(to: CGPoint(x: 12, y: 8.5))
        path.addLine(to: CGPoint(x: 19.5, y: 12))
        path.addLine(to: CGPoint(x: 12, y: 15.5))
        path.closeSubpath()
    }

    /// Every layer: stacked slabs.
    static let layers = glyph { path in
        path.move(to: CGPoint(x: 4.5, y: 9))
        path.addLine(to: CGPoint(x: 12, y: 5.5))
        path.addLine(to: CGPoint(x: 19.5, y: 9))
        path.addLine(to: CGPoint(x: 12, y: 12.5))
        path.closeSubpath()
        path.move(to: CGPoint(x: 4.5, y: 13))
        path.addLine(to: CGPoint(x: 12, y: 16.5))
        path.addLine(to: CGPoint(x: 19.5, y: 13))
        path.move(to: CGPoint(x: 4.5, y: 17))
        path.addLine(to: CGPoint(x: 12, y: 20.5))
        path.addLine(to: CGPoint(x: 19.5, y: 17))
    }

    private static func glyph(_ commands: (inout Path) -> Void) -> OrcaGlyph {
        var lines = Path()
        commands(&lines)
        return OrcaGlyph(lines: lines)
    }
}

/// A glyph of OrcaGlyphs: its lines on the 24 unit grid stroked 2 units wide
/// with round caps and joins, as the Android version's ImageVector draws them,
/// and scaled to the frame. Filling the shape with a colour tints it, as
/// Compose's Icon does.
struct OrcaGlyph: Shape {
    private let outline: Path

    fileprivate init(lines: Path) {
        outline = lines.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    func path(in rect: CGRect) -> Path {
        outline.applying(CGAffineTransform(a: rect.width / 24, b: 0, c: 0, d: rect.height / 24, tx: rect.minX, ty: rect.minY))
    }
}
