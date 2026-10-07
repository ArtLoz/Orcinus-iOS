// Port of :core:model ObjColors.kt of the Android version.

import Foundation

/// ObjColorDialog open on the OBJ file `source`: its error page when the
/// `question` says so, and otherwise its panel; `clustering` while the engine
/// clusters the colours again. `preview` is the thumbnail of the object in the
/// chosen filaments (generate_thumbnail()), seen from `view`; nil until drawn.
public struct ObjColorDialogState: Hashable, Sendable {
    public var source: ModelPath
    public var question: ObjColorQuestion
    public var panel: ObjColorPanel?
    public var clustering: Bool
    public var view: CameraView
    public var preview: ThumbnailImage?

    public init(
        source: ModelPath,
        question: ObjColorQuestion,
        panel: ObjColorPanel?,
        clustering: Bool = false,
        view: CameraView = .iso,
        preview: ThumbnailImage? = nil
    ) {
        self.source = source
        self.question = question
        self.panel = panel
        self.clustering = clustering
        self.view = view
        self.preview = preview
    }
}

/// get_all_camera_view_type(): the views of the thumbnail, as Camera::ViewAngleType lists them, with their names.
public let objPreviewViews: [(first: CameraView, second: String)] = [
    (.iso, "isometric"),
    (.topFront, "top_front"),
    (.left, "left"),
    (.right, "right"),
    (.top, "top"),
    (.bottom, "bottom"),
    (.front, "front"),
    (.rear, "rear"),
]

/// ObjColorPanel: the colours of the file clustered (`clusterColours`,
/// "#RRGGBB"), each with a combo box of the filaments to print it with. Every
/// box offers "undefined" (0), the plate's filaments (`colours`), and the
/// colours "Append" added after them (`items` holds the filaments' and the
/// added ones). `selections` are the boxes' choices, `clusterMapFilaments`
/// what the dialog paints with (m_cluster_map_filaments), and `newAddColors`
/// the colour each box chose (m_new_add_colors).
public struct ObjColorPanel: Hashable, Sendable {
    public var colours: [String]
    public var clusterColours: [String]
    /// m_color_num_recommend: the spin box goes from 1 up to it.
    public var recommended: Int
    /// The spin box's value.
    public var clusterNumber: Int
    /// m_last_cluster_num: the number the colours were last clustered into from the spin box.
    public var lastClusterNumber: Int
    public var items: [String]
    public var selections: [Int]
    public var clusterMapFilaments: [Int]
    public var newAddColors: [String]
    /// m_warning_text shows its note.
    public var note: Bool

    public init(
        colours: [String],
        clusterColours: [String],
        recommended: Int,
        clusterNumber: Int,
        lastClusterNumber: Int = -1,
        items: [String]? = nil,
        selections: [Int]? = nil,
        clusterMapFilaments: [Int]? = nil,
        newAddColors: [String]? = nil,
        note: Bool = false
    ) {
        self.colours = colours
        self.clusterColours = clusterColours
        self.recommended = recommended
        self.clusterNumber = clusterNumber
        self.lastClusterNumber = lastClusterNumber
        // Kotlin's defaults of these four follow the parameters before them,
        // which Swift's cannot: nil stands for the default.
        self.items = items ?? colours
        self.selections = selections ?? Array(repeating: 0, count: clusterColours.count)
        self.clusterMapFilaments = clusterMapFilaments ?? Array(repeating: 0, count: clusterColours.count)
        self.newAddColors = newAddColors ?? Array(repeating: Self.undefinedColor, count: clusterColours.count)
        self.note = note
    }

    /// is_ok(): every box has a filament.
    public var isOk: Bool { selections.allSatisfy { $0 >= 1 } }

    /// The colour of the box's item `index`, its tooltip.
    public func itemColor(_ index: Int) -> String {
        if index == 0 { Self.undefinedColor } else if items.indices.contains(index - 1) { items[index - 1] } else { Self.undefinedColor }
    }

    /// The combo box of the colour `cluster` chose `index`; the thumbnail follows.
    public func select(_ cluster: Int, index: Int) -> ObjColorPanel {
        if !clusterMapFilaments.indices.contains(cluster) { return self }
        var copy = self
        copy.selections = selections.replaced(cluster, value: index)
        copy.clusterMapFilaments = clusterMapFilaments.replaced(cluster, value: index)
        copy.newAddColors = newAddColors.replaced(cluster, value: itemColor(index))
        return copy
    }

    /// deal_reset_btn(): the boxes lose the added colours and choose nothing.
    public func reset() -> ObjColorPanel {
        var copy = self
        copy.items = colours
        copy.selections = Array(repeating: 0, count: selections.count)
        copy.newAddColors = Array(repeating: Self.undefinedColor, count: newAddColors.count)
        copy.note = false
        return copy
    }

    /// deal_add_btn(): every colour joins the boxes after the filaments, at most
    /// up to g_max_color in all, and each box chooses its own; past the most,
    /// the colours are matched instead. Gives the panel and whether they exceeded it.
    public func append() -> (first: ObjColorPanel, second: Bool) {
        if colours.count > Self.maxColor { return (self, false) }
        let reset = self.reset()
        var added: [String] = []
        var exceeded = false
        for colour in clusterColours {
            if colours.count + added.count >= Self.maxColor {
                exceeded = true
                break
            }
            added.append(colour)
        }
        let first = colours.count + 1
        var appended = reset
        appended.items = colours + added
        appended.selections = (0..<selections.count).map { first + $0 }
        appended.clusterMapFilaments = (0..<clusterMapFilaments.count).map { first + $0 }
        appended.newAddColors = (0..<newAddColors.count).map { added.indices.contains($0) ? added[$0] : Self.undefinedColor }
        if exceeded { return (appended.approximateMatch(), true) }
        return (appended, false)
    }

    /// deal_approximate_match_btn(): each box chooses the item nearest to its colour.
    public func approximateMatch() -> ObjColorPanel {
        var cleared = self
        cleared.note = false
        if selections.isEmpty || items.isEmpty { return cleared }
        var panel = cleared
        for (cluster, colour) in clusterColours.enumerated() {
            // std::sort of the distances, the nearest first.
            let nearest = items.indices.min { colorDistance(colour, second: items[$0]) < colorDistance(colour, second: items[$1]) }! + 1
            panel = panel.select(cluster, index: nearest)
        }
        return panel
    }

    /// deal_default_strategy(): the colours are added, and matched unless they exceeded the most.
    public func defaultStrategy() -> ObjColorPanel {
        let (appended, exceeded) = append()
        var matched = exceeded ? appended : appended.approximateMatch()
        matched.note = true
        return matched
    }

    /// deal_algo(number, true) once the engine clustered the colours into
    /// `clusters`: the boxes reset, one for each colour, and the default strategy.
    public func reclustered(_ clusters: [String], number: Int) -> ObjColorPanel {
        var copy = self
        copy.clusterColours = clusters
        copy.clusterNumber = number
        copy.lastClusterNumber = number
        copy.selections = Array(repeating: 0, count: clusters.count)
        copy.clusterMapFilaments = (0..<clusters.count).map { clusterMapFilaments.indices.contains($0) ? clusterMapFilaments[$0] : 0 }
        copy.newAddColors = Array(repeating: Self.undefinedColor, count: clusters.count)
        return copy.reset().defaultStrategy()
    }

    /// update_new_add_final_colors(): the filaments to add (send_new_filament_to_ui()),
    /// one for every number past the plate's that a box chose, in its colour;
    /// nil for a number no box chose.
    public func newFilaments() -> [String?] {
        let max = clusterMapFilaments.max() ?? 0
        if max <= colours.count { return [] }
        return (colours.count..<max).map { index in
            clusterMapFilaments.indices.last { clusterMapFilaments[$0] == index + 1 && $0 < newAddColors.count }.map { newAddColors[$0] }
        }
    }

    /// g_max_color: EnforcerBlockerType::ExtruderMax.
    public static let maxColor = 16

    /// g_undefined_color_in_obj
    public static let undefinedColor = "#00FF00"

    /// The panel as it opens on `question`, for the plate's filament `colours`.
    public static func open(_ colours: [String], question: ObjColorQuestion) -> ObjColorPanel {
        ObjColorPanel(
            colours: colours,
            clusterColours: question.clusterColors,
            recommended: question.recommended,
            clusterNumber: question.recommended
        ).defaultStrategy()
    }
}

extension Array {
    fileprivate func replaced(_ index: Int, value: Element) -> [Element] { enumerated().map { at, item in at == index ? value : item } }
}

/// calc_color_distance() of two wxColours: DeltaE76 of their Lab values, from
/// RGB2Lab() of slic3r/Utils/ColorSpaceConvert.cpp, carried over unchanged,
/// which takes the colours' 0..255 components as they are.
public func colorDistance(_ first: String, second: String) -> Float {
    let (l1, a1, b1) = rgbToLab(parseHtmlColor(first))
    let (l2, a2, b2) = rgbToLab(parseHtmlColor(second))
    return Float(sqrt(pow(Double(l1 - l2), 2) + pow(Double(a1 - a2), 2) + pow(Double(b1 - b2), 2)))
}

private func parseHtmlColor(_ color: String) -> (first: Int, second: Int, third: Int) {
    // removePrefix("#").padEnd(6, '0'), then substring(), in UTF-16 units as Kotlin counts them.
    var hex = Array((color.hasPrefix("#") ? String(color.dropFirst()) : color).utf16)
    while hex.count < 6 { hex.append(contentsOf: "0".utf16) }
    func component(_ start: Int) -> Int { Int(String(decoding: hex[start..<start + 2], as: UTF16.self), radix: 16)! }
    return (component(0), component(2), component(4))
}

private func pivotRgb(_ n: Double) -> Double { (n > 0.04045 ? pow((n + 0.055) / 1.055, 2.4) : n / 12.92) * 100.0 }

private func pivotXyz(_ n: Double) -> Double { n > 0.008856 ? cbrt(n) : 7.787 * n + 16.0 / 116.0 }

private func rgbToLab(_ color: (first: Int, second: Int, third: Int)) -> (first: Float, second: Float, third: Float) {
    // RGB2XYZ()
    let r = Float(pivotRgb(Double(color.first)))
    let g = Float(pivotRgb(Double(color.second)))
    let b = Float(pivotRgb(Double(color.third)))
    let x: Float = 0.412453 * r + 0.357580 * g + 0.180423 * b
    let y: Float = 0.212671 * r + 0.715160 * g + 0.072169 * b
    let z: Float = 0.019334 * r + 0.119193 * g + 0.950227 * b
    // XYZ2Lab()
    let px = pivotXyz(Double(x) / 95.047)
    let py = pivotXyz(Double(y) / 100.000)
    let pz = pivotXyz(Double(z) / 108.883)
    return (Float(116.0 * py - 16.0), Float(500.0 * (px - py)), Float(200.0 * (py - pz)))
}
