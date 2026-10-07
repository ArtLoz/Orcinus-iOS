// Port of :render:scene PlateLabels.kt of the Android version.

import CoreGraphics
import CoreText
import Foundation

/// The number OrcaSlicer writes beside every plate (PartPlate::render_only_numbers):
/// "01" to "36" in bold, in its orange, on nothing, at the right of the
/// plate's front edge.
enum PlateLabels {
    // PartPlate.cpp
    private static let partplateIconSize = 16.0
    private static let partplateIconGapLeft = 3.0
    private static let partplateTextOffsetX2 = 1.0
    private static let partplateTextOffsetY = 1.0

    private static let partplateEditPlateNameIconSize = 9.0

    /// PartPlateList::generate_icon_textures(): wxGetApp().em_unit() * PARTPLATE_ICON_SIZE at 100 %.
    private static let fontSize: Float = 10 * 16

    /// PartPlate::generate_plate_name_texture(): wxGetApp().em_unit() * PARTPLATE_EDIT_PLATE_NAME_ICON_SIZE.
    private static let nameFontSize: Float = 10 * 9

    /// The foreground generate_from_text_string() is given.
    private static let red = 0xF2
    private static let green = 0x75
    private static let blue = 0x4E

    /// GLTexture::generate_from_text(): the text drawn white on black in a
    /// power-of-two bitmap, its top left corner; the texture takes the
    /// foreground colour, with the text's whiteness as its alpha.
    static func image(_ index: Int) -> TextureImage {
        textImage(index < 9 ? "0\(index + 1)" : "\(index + 1)", fontSize)
    }

    /// PartPlate::generate_plate_name_texture(): the plate's name, as the numbers are written.
    static func nameImage(_ name: String) -> TextureImage {
        textImage(name, nameFontSize)
    }

    private static func textImage(_ text: String, _ fontSize: Float) -> TextureImage {
        // Typeface.DEFAULT_BOLD at textSize pixels, in Color.WHITE: the system's bold face.
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, CGFloat(fontSize), nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, CGFloat(fontSize), nil)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(
                string: text,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                ]
            )
        )
        // paint.fontMetrics: the ascent above the baseline and the descent below it.
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let textWidth = max(Int(ceil(CTLineGetTypographicBounds(line, nil, nil, nil))), 1)
        let textHeight = max(Int(ceil(descent + ascent)), 1)
        let width = nextPowerOfTwo(textWidth)
        let height = nextPowerOfTwo(textHeight)
        // Bitmap.Config.ARGB_8888: premultiplied, as a CGContext of RGBA takes it; the
        // black under the text keeps every pixel opaque, its colour its whiteness.
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { bitmap in
            guard let canvas = CGContext(
                data: bitmap.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            // drawColor(Color.BLACK)
            canvas.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // drawText(text, 0f, -metrics.ascent, paint): the baseline the ascent below the
            // top, which Core Graphics counts from the bottom; its first row is the top one.
            canvas.textPosition = CGPoint(x: 0, y: CGFloat(height) - ascent)
            CTLineDraw(line, canvas)
        }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for pixel in 0..<(width * height) {
            rgba[pixel * 4] = UInt8(red)
            rgba[pixel * 4 + 1] = UInt8(green)
            rgba[pixel * 4 + 2] = UInt8(blue)
            // Color.red(pixel)
            rgba[pixel * 4 + 3] = pixels[pixel * 4]
        }
        return TextureImage(width: width, height: height, rgba: rgba)
    }

    /// PartPlate::calc_vertex_for_number() "in the bottom": a square of
    /// PARTPLATE_ICON_SIZE scaled by the plate's depth over 200 mm, right of
    /// the plate's front right corner, textured as init_model_from_poly() maps
    /// its bounding box; x, y, z, u, v per vertex.
    static func quad(_ area: Box3) -> [Float] {
        let factor = (area.max.y - area.min.y) / 200.0
        let size = partplateIconSize * factor
        let offsetX = partplateTextOffsetX2 * factor
        let offsetY = partplateTextOffsetY * factor
        let x = area.max.x + partplateIconGapLeft * factor
        let y = area.min.y
        let x0 = x + offsetX
        let x1 = x + size - offsetX
        let y0 = y + offsetY
        let y1 = y + size - offsetY
        let corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y0), (x1, y1), (x0, y1)]
        return GlVertexArray.floatBuffer(
            (0..<(corners.count * 5)).map { index in
                let (px, py) = corners[index / 5]
                switch index % 5 {
                case 0: return Float(px)
                case 1: return Float(py)
                case 2: return groundZ
                case 3: return Float((px - x0) / (x1 - x0))
                default: return Float(-(py - y0) / (y1 - y0))
                }
            }
        )
    }

    /// generate_plate_name_texture(): over the plate's back left corner, as tall
    /// as PARTPLATE_EDIT_PLATE_NAME_ICON_SIZE scaled by the plate's depth over
    /// 200 mm and as wide as the texture's proportions make it.
    static func nameQuad(_ area: Box3, _ image: TextureImage) -> [Float] {
        let factor = (area.max.y - area.min.y) / 200.0
        let height = partplateEditPlateNameIconSize * factor
        let width = height * Double(image.width) / Double(image.height)
        return quadOf(area.min.x, area.max.y + partplateTextOffsetY * factor, width, height)
    }

    /// A textured square from ([x], [y]), [width] by [height], as init_model_from_poly() maps its bounding box.
    private static func quadOf(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> [Float] {
        let x1 = x + width
        let y1 = y + height
        let corners = [(x, y), (x1, y), (x1, y1), (x, y), (x1, y1), (x, y1)]
        return GlVertexArray.floatBuffer(
            (0..<(corners.count * 5)).map { index in
                let (px, py) = corners[index / 5]
                switch index % 5 {
                case 0: return Float(px)
                case 1: return Float(py)
                case 2: return groundZ
                case 3: return Float((px - x) / width)
                default: return Float(-(py - y) / height)
                }
            }
        )
    }

    private static func nextPowerOfTwo(_ value: Int) -> Int {
        var power = 1
        while power < value { power <<= 1 }
        return power
    }
}
