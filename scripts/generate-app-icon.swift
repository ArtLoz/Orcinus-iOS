// Draws the app icon's asset catalog from the Android version's launcher icon.
//
//     xcrun swift scripts/generate-app-icon.swift [--check]
//
// The Android version's adaptive icon (upstream/android, which
// scripts/update-android.sh brings in) has three layers:
// app/src/main/res/mipmap-anydpi-v33/ic_launcher.xml names a background colour
// (values/launcher_colors.xml), a foreground and a monochrome vector drawable
// (drawable/ic_launcher_foreground.xml), each on a 108-unit grid of which a
// launcher shows the middle part that branding/icon.svg's viewBox gives.
//
// The iOS icon is one 1024-pixel image per appearance, of that part, in
// app/Resources/Assets.xcassets/AppIcon.appiconset:
//
// - any: the foreground over the background, as branding/icon.svg shows it;
// - dark: the foreground over transparency, which the system's dark
//   background shows through, as Xcode asks of a dark icon;
// - tinted: the monochrome layer in white over black, the grayscale image the
//   system tints, as an Android launcher draws the monochrome layer in the
//   theme's colour.
//
// The background colour is LaunchBackground.colorset too, the background of
// the launch screen (app/Info.plist) and of the splash screen that goes on
// from it (app/Sources/SplashScreen.swift), as windowSplashScreenBackground is
// the launcher's.
//
// The vector drawables are drawn with Core Graphics. Run it after
// scripts/update-android.sh brings a changed icon; --check only compares the
// generated files with what is on disk.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let android = repository.appendingPathComponent("upstream/android")
let resources = android.appendingPathComponent("app/src/main/res")
let catalog = repository.appendingPathComponent("app/Resources/Assets.xcassets")
let iconSet = catalog.appendingPathComponent("AppIcon.appiconset")
let colorSet = catalog.appendingPathComponent("LaunchBackground.colorset")
let pixels = 1024

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("generate-app-icon: \(message)\n".utf8))
    exit(1)
}

// MARK: - Android resources

/// An XML element with its attributes, children and text.
final class Element {
    let name: String
    let attributes: [String: String]
    var children: [Element] = []
    var text = ""

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    func attribute(_ name: String) -> String? { attributes["android:\(name)"] }
}

final class TreeBuilder: NSObject, XMLParserDelegate {
    private var stack: [Element] = []
    var root: Element?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let element = Element(name: name, attributes: attributes)
        if let parent = stack.last { parent.children.append(element) } else { root = element }
        stack.append(element)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        stack.removeLast()
    }
}

func readXML(_ url: URL) -> Element {
    guard let parser = XMLParser(contentsOf: url) else { fail("cannot read \(url.path)") }
    let builder = TreeBuilder()
    parser.delegate = builder
    guard parser.parse(), let root = builder.root else { fail("cannot parse \(url.path)") }
    return root
}

/// A colour of a resource file: #RGB, #ARGB, #RRGGBB or #AARRGGBB.
struct Colour {
    var red, green, blue, alpha: CGFloat

    init(_ text: String) {
        var digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard digits.hasPrefix("#") else { fail("not a colour: \(text)") }
        digits.removeFirst()
        if digits.count == 3 || digits.count == 4 { digits = String(digits.flatMap { [$0, $0] }) }
        guard let value = UInt64(digits, radix: 16), digits.count == 6 || digits.count == 8 else { fail("not a colour: \(text)") }
        let argb = digits.count == 6 ? value | 0xFF00_0000 : value
        alpha = CGFloat((argb >> 24) & 0xFF) / 255
        red = CGFloat((argb >> 16) & 0xFF) / 255
        green = CGFloat((argb >> 8) & 0xFF) / 255
        blue = CGFloat(argb & 0xFF) / 255
    }

    static let white = Colour("#FFFFFF")
}

/// The colour a value names: a literal or @color/<name> of values/launcher_colors.xml.
func colour(_ value: String) -> Colour {
    guard value.hasPrefix("@color/") else { return Colour(value) }
    let name = String(value.dropFirst("@color/".count))
    let colours = readXML(resources.appendingPathComponent("values/launcher_colors.xml"))
    guard let entry = colours.children.first(where: { $0.name == "color" && $0.attributes["name"] == name }) else {
        fail("no colour \(name) in values/launcher_colors.xml")
    }
    return Colour(entry.text)
}

/// The vector drawable a value names: @drawable/<name>.
func drawable(_ value: String?) -> Element {
    guard let value, value.hasPrefix("@drawable/") else { fail("not a drawable: \(value ?? "nothing")") }
    return readXML(resources.appendingPathComponent("drawable/\(value.dropFirst("@drawable/".count)).xml"))
}

// MARK: - Path data

/// An SVG path, as a vector drawable's pathData writes it, as a Core Graphics path.
func path(_ data: String) -> CGPath {
    var scanner = PathScanner(data)
    let path = CGMutablePath()
    var current = CGPoint.zero
    var start = CGPoint.zero
    var lastControl: CGPoint?
    var command: Character = "M"
    while let next = scanner.command(after: command) {
        command = next
        let relative = command.isLowercase
        let origin = relative ? current : .zero
        func point() -> CGPoint {
            let x = scanner.number(), y = scanner.number()
            return CGPoint(x: origin.x + x, y: origin.y + y)
        }
        var control: CGPoint?
        switch command.lowercased() {
        case "m":
            current = point()
            start = current
            path.move(to: current)
            // Further pairs after a move are lines.
            command = relative ? "l" : "L"
        case "l":
            current = point()
            path.addLine(to: current)
        case "h":
            current.x = (relative ? current.x : 0) + scanner.number()
            path.addLine(to: current)
        case "v":
            current.y = (relative ? current.y : 0) + scanner.number()
            path.addLine(to: current)
        case "c":
            let first = point(), second = point(), end = point()
            path.addCurve(to: end, control1: first, control2: second)
            control = second
            current = end
        case "s":
            let first = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
            let second = point(), end = point()
            path.addCurve(to: end, control1: first, control2: second)
            control = second
            current = end
        case "q":
            let first = point(), end = point()
            path.addQuadCurve(to: end, control: first)
            current = end
        case "a":
            let rx = scanner.number(), ry = scanner.number(), rotation = scanner.number()
            let large = scanner.flag(), sweep = scanner.flag()
            let end = point()
            addArc(path, from: current, to: end, rx: rx, ry: ry, degrees: rotation, large: large, sweep: sweep)
            current = end
        case "z":
            path.closeSubpath()
            current = start
        default:
            fail("path command \(command) is not supported: \(data)")
        }
        lastControl = control
    }
    return path
}

/// The tokens of path data: commands, numbers and arc flags.
struct PathScanner {
    private let characters: [Character]
    private var index = 0

    init(_ text: String) { characters = Array(text) }

    private mutating func skipSeparators() {
        while index < characters.count, characters[index].isWhitespace || characters[index] == "," { index += 1 }
    }

    /// The next command, or `previous` again where numbers follow without one; nil at the end.
    mutating func command(after previous: Character) -> Character? {
        skipSeparators()
        guard index < characters.count else { return nil }
        let character = characters[index]
        if character.isLetter {
            index += 1
            return character
        }
        return previous
    }

    mutating func number() -> CGFloat {
        skipSeparators()
        let begin = index
        if index < characters.count, "+-".contains(characters[index]) { index += 1 }
        var seenDot = false, seenExponent = false
        while index < characters.count {
            let character = characters[index]
            if character.isNumber {
                index += 1
            } else if character == ".", !seenDot, !seenExponent {
                seenDot = true
                index += 1
            } else if "eE".contains(character), !seenExponent {
                seenExponent = true
                index += 1
                if index < characters.count, "+-".contains(characters[index]) { index += 1 }
            } else {
                break
            }
        }
        guard let value = Double(String(characters[begin..<index])) else { fail("a number is missing in the path data") }
        return CGFloat(value)
    }

    /// An arc flag, which may be written without a separator before the next number.
    mutating func flag() -> Bool {
        skipSeparators()
        guard index < characters.count, "01".contains(characters[index]) else { fail("an arc flag is missing in the path data") }
        index += 1
        return characters[index - 1] == "1"
    }
}

/// An SVG elliptical arc (SVG 1.1, appendix F.6.5: from endpoints to centre).
func addArc(_ path: CGMutablePath, from start: CGPoint, to end: CGPoint, rx: CGFloat, ry: CGFloat, degrees: CGFloat, large: Bool, sweep: Bool) {
    var rx = abs(rx), ry = abs(ry)
    if rx == 0 || ry == 0 || start == end {
        path.addLine(to: end)
        return
    }
    let phi = degrees * .pi / 180
    let cosPhi = cos(phi), sinPhi = sin(phi)
    let dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2
    let x1 = cosPhi * dx + sinPhi * dy
    let y1 = -sinPhi * dx + cosPhi * dy
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
    if lambda > 1 {
        rx *= sqrt(lambda)
        ry *= sqrt(lambda)
    }
    let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
    var factor = sqrt(max(0, numerator / denominator))
    if large == sweep { factor = -factor }
    let cx1 = factor * rx * y1 / ry
    let cy1 = -factor * ry * x1 / rx
    let center = CGPoint(
        x: cosPhi * cx1 - sinPhi * cy1 + (start.x + end.x) / 2,
        y: sinPhi * cx1 + cosPhi * cy1 + (start.y + end.y) / 2
    )
    func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
        atan2(ux * vy - uy * vx, ux * vx + uy * vy)
    }
    let theta = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
    var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
    if !sweep && delta > 0 { delta -= 2 * .pi }
    if sweep && delta < 0 { delta += 2 * .pi }
    // A unit circle at the origin, scaled to the radii, turned and moved to the centre.
    let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: phi).scaledBy(x: rx, y: ry)
    path.addRelativeArc(center: .zero, radius: 1, startAngle: theta, delta: delta, transform: transform)
}

// MARK: - Drawing

/// How a layer's fills are painted.
enum Paint {
    /// In the drawable's own colours.
    case own
    /// All in one colour, as a launcher draws a monochrome layer.
    case single(Colour)
}

/// Draws a vector drawable scaled from its viewport to the 108-unit grid the context is in.
func draw(_ vector: Element, _ context: CGContext, _ paint: Paint) {
    guard vector.name == "vector",
          let width = vector.attribute("viewportWidth").flatMap(Double.init),
          let height = vector.attribute("viewportHeight").flatMap(Double.init)
    else { fail("not a vector drawable") }
    context.saveGState()
    context.scaleBy(x: 108 / width, y: 108 / height)
    drawChildren(of: vector, context, paint)
    context.restoreGState()
}

func drawChildren(of element: Element, _ context: CGContext, _ paint: Paint) {
    for child in element.children {
        switch child.name {
        case "group":
            if child.attributes.keys.contains(where: { ["android:rotation", "android:translateX", "android:translateY", "android:scaleX", "android:scaleY"].contains($0) }) {
                fail("transformed groups are not supported")
            }
            // A clip-path clips what follows it in its group.
            context.saveGState()
            drawChildren(of: child, context, paint)
            context.restoreGState()
        case "clip-path":
            guard let data = child.attribute("pathData") else { fail("clip-path without pathData") }
            context.addPath(path(data))
            context.clip()
        case "path":
            guard let data = child.attribute("pathData") else { fail("path without pathData") }
            if child.attribute("strokeColor") != nil { fail("strokes are not supported") }
            guard let fill = child.attribute("fillColor") else { continue }
            var colour = colour(fill)
            if case .single(let single) = paint { colour = Colour(red: single.red, green: single.green, blue: single.blue, alpha: colour.alpha) }
            colour.alpha *= child.attribute("fillAlpha").flatMap(Double.init).map { CGFloat($0) } ?? 1
            context.setFillColor(CGColor(srgbRed: colour.red, green: colour.green, blue: colour.blue, alpha: colour.alpha))
            context.addPath(path(data))
            if child.attribute("fillType") == "evenOdd" { context.fillPath(using: .evenOdd) } else { context.fillPath() }
        default:
            fail("element <\(child.name)> is not supported")
        }
    }
}

extension Colour {
    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

/// A 1024-pixel PNG of the launcher's part of the grid: `background` (none for
/// transparency) and then the layer.
func render(background: Colour?, layer: Element, paint: Paint, crop: CGRect) -> Data {
    let alpha: CGImageAlphaInfo = background == nil ? .premultipliedLast : .noneSkipLast
    guard let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue
    ) else { fail("cannot make a bitmap") }
    // The drawables' y axis points down.
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: CGFloat(pixels) / crop.width, y: -CGFloat(pixels) / crop.height)
    context.translateBy(x: -crop.minX, y: -crop.minY)
    if let background {
        context.setFillColor(CGColor(srgbRed: background.red, green: background.green, blue: background.blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 108, height: 108))
    } else {
        context.clear(CGRect(x: 0, y: 0, width: 108, height: 108))
    }
    draw(layer, context, paint)
    guard let image = context.makeImage() else { fail("cannot make the image") }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { fail("cannot write PNG") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write PNG") }
    return data as Data
}

// MARK: - The asset catalog

let adaptive = readXML(resources.appendingPathComponent("mipmap-anydpi-v33/ic_launcher.xml"))
func layer(_ name: String) -> String? {
    adaptive.children.first { $0.name == name }?.attribute("drawable")
}
guard let backgroundValue = layer("background") else { fail("the adaptive icon has no background") }
let background = colour(backgroundValue)
let foreground = drawable(layer("foreground"))
let monochrome = drawable(layer("monochrome"))

// The part of the grid a launcher shows, as branding/icon.svg's viewBox gives it.
let svg = (try? String(contentsOf: android.appendingPathComponent("branding/icon.svg"), encoding: .utf8)) ?? ""
let viewBox = try Regex(#"viewBox="([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)""#)
guard let match = svg.firstMatch(of: viewBox) else { fail("branding/icon.svg has no viewBox") }
let box = (1...4).map { Double(match.output[$0].substring.map(String.init) ?? "") ?? .nan }
let crop = CGRect(x: box[0], y: box[1], width: box[2], height: box[3])

let contents = """
{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "filename" : "AppIcon-dark.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "tinted"
        }
      ],
      "filename" : "AppIcon-tinted.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
let catalogContents = """
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""

func byte(_ component: CGFloat) -> String { String(format: "0x%02X", Int((component * 255).rounded())) }
let launchBackground = """
{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "\(byte(background.blue))",
          "green" : "\(byte(background.green))",
          "red" : "\(byte(background.red))"
        }
      },
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""

let files: [(URL, Data)] = [
    (catalog.appendingPathComponent("Contents.json"), Data(catalogContents.utf8)),
    (iconSet.appendingPathComponent("Contents.json"), Data(contents.utf8)),
    (colorSet.appendingPathComponent("Contents.json"), Data(launchBackground.utf8)),
    (iconSet.appendingPathComponent("AppIcon.png"), render(background: background, layer: foreground, paint: .own, crop: crop)),
    (iconSet.appendingPathComponent("AppIcon-dark.png"), render(background: nil, layer: foreground, paint: .own, crop: crop)),
    (iconSet.appendingPathComponent("AppIcon-tinted.png"), render(background: Colour("#000000"), layer: monochrome, paint: .single(.white), crop: crop)),
]

let stale = files.filter { (try? Data(contentsOf: $0.0)) != $0.1 }
if CommandLine.arguments.dropFirst().contains("--check") {
    if !stale.isEmpty {
        fail("the app icon is out of date: run scripts/generate-app-icon.swift (\(stale.map(\.0.lastPathComponent).joined(separator: ", ")))")
    }
    print("The app icon is up to date")
    exit(0)
}
for folder in [iconSet, colorSet] {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
}
for (url, data) in stale {
    try data.write(to: url)
}
print("Wrote \(stale.count) of \(files.count) files to \(catalog.path.replacingOccurrences(of: repository.path + "/", with: ""))")
