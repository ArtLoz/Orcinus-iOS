// Port of :feature:preview ToolPosition.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderGCode
import SwiftUI

/// Marker::render_position_window() folded: the fold button, the position in
/// the axes' colours, the speed and what the view type colours by.
internal struct ToolPositionWindow: View {
    private let vertex: ToolpathsVertex
    private let viewType: ToolpathsViewType
    private let propertiesShown: Bool
    private let onPropertiesShownChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    init(
        vertex: ToolpathsVertex,
        viewType: ToolpathsViewType,
        propertiesShown: Bool,
        onPropertiesShownChange: @escaping (Bool) -> Void
    ) {
        self.vertex = vertex
        self.viewType = viewType
        self.propertiesShown = propertiesShown
        self.onPropertiesShownChange = onPropertiesShownChange
    }

    var body: some View {
        let colors = theme.colors
        let detail = positionDetail(vertex, viewType, catalog)
        HStack(alignment: .center, spacing: 0) {
            OrcaIconButton(
                propertiesShown ? .imUnfold : .imFold,
                contentDescription: stringResourceOf(propertiesShown, catalog),
                onClick: { onPropertiesShownChange(!propertiesShown) }
            )
            VStack(alignment: .leading, spacing: 2) {
                // ORCA: the axes in their colours, with fewer decimals on a big print.
                let precision = switch max(vertex.position.x, vertex.position.y, vertex.position.z).roundToInt() {
                case 10_000...: 1
                case 1_000...9_999: 2
                default: 3
                }
                axes(precision)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                HStack(alignment: .top, spacing: 0) {
                    Text(catalog.translate("Speed: ") + formatFixed(Double(vertex.feedrate), 0) + " ")
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                    if !detail.isEmpty {
                        Text(detail)
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body13)
                            .padding(.leading, 8)
                    }
                }
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .orcaSurface(colors.window.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .circular))
    }

    /// buildAnnotatedString(): each axis's letter in its colour, then its value.
    private func axes(_ precision: Int) -> Text {
        let axes: [(axis: (first: String, second: Color), value: Double)] = [
            (("X ", axisX), vertex.position.x),
            (("Y ", axisY), vertex.position.y),
            (("Z ", axisZ), vertex.position.z),
        ]
        var text = Text(verbatim: "")
        for (index, (axis, value)) in axes.enumerated() {
            if index > 0 { text = text + Text(verbatim: "  ") }
            text = text + Text(verbatim: axis.first).foregroundStyle(axis.second)
            text = text + Text(verbatim: formatFixed(value, precision))
        }
        return text
    }
}

/// Marker::render_position_window() unfolded: the move's properties, labels in
/// Orca's colour, and the button of the actual speed profile, which a move
/// that extrudes, travels or wipes has.
internal struct ToolPropertiesWindow: View {
    private let vertex: ToolpathsVertex
    private let profileShown: Bool
    private let onProfileShownChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    init(vertex: ToolpathsVertex, profileShown: Bool, onProfileShownChange: @escaping (Bool) -> Void) {
        self.vertex = vertex
        self.profileShown = profileShown
        self.onProfileShownChange = onProfileShownChange
    }

    var body: some View {
        let colors = theme.colors
        let profileExists = vertex.extrusion || vertex.type == .travel || vertex.type == .wipe
        let properties = positionProperties(vertex, catalog)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(properties.indices, id: \.self) { index in
                let (label, value) = properties[index]
                HStack(alignment: .top, spacing: 0) {
                    Text(label)
                        .foregroundStyle(colors.accent)
                        .font(theme.typography.body13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(value)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Color.clear.frame(height: 6)
            HStack(alignment: .center, spacing: 0) {
                OrcaButton(
                    profileShown ? catalog.translate("Hide") : catalog.translate("Show"),
                    onClick: { onProfileShownChange(!profileShown) },
                    enabled: profileExists
                )
                Text(catalog.translate("Actual speed profile"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .padding(.leading, 8)
            }
        }
        .padding(10)
        .orcaSurface(colors.window.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .circular))
    }
}

/// ActualSpeedImguiWidget::plot() and the table beside it: the actual speed
/// along the move's line with the range's levels on the left, a line at every
/// point (internal ones in Orca's colour), and the positions and speeds; a
/// finger on the plot picks the segment under it, as hovering does, and its
/// two rows light up.
internal struct ActualSpeedWindow: View {
    private let profile: ActualSpeedProfile
    @State private var hovered = HoveredSegment()
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.displayScale) private var displayScale

    init(profile: ActualSpeedProfile) {
        self.profile = profile
    }

    var body: some View {
        let colors = theme.colors
        let points = profile.points
        // remember(profile): another profile starts with no segment picked.
        let hovered = self.hovered.profile == profile ? self.hovered.segment : -1
        VStack(alignment: .leading, spacing: 0) {
            let frame = colors.buttonBackground
            GeometryReader { proxy in
                plot(points, hovered, width: proxy.size.width, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { change in
                                self.hovered = HoveredSegment(profile: profile, segment: segmentAt(points, Float(change.location.x), Float(proxy.size.width)))
                            }
                    )
            }
            .frame(maxWidth: .infinity)
            .frame(height: plotHeight)
            .background(frame, in: RoundedRectangle(cornerRadius: 3, style: .circular))
            Color.clear.frame(height: 6)
            HStack(alignment: .top, spacing: 0) {
                Text(catalog.translate("Position") + " (" + catalog.translate("mm") + ")")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(catalog.translate("Speed") + " (" + catalog.translate("mm/s") + ")")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // heightIn(max = TableHeight) with a vertical scroll: the rows, scrolling once taller.
            ViewThatFits(in: .vertical) {
                table(points, hovered)
                ScrollView { table(points, hovered) }
            }
            .frame(maxHeight: tableHeight, alignment: .top)
        }
        .padding(10)
        .orcaSurface(colors.window.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .circular))
    }

    private func table(_ points: [ActualSpeedPoint], _ hovered: Int) -> some View {
        let colors = theme.colors
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(points.indices, id: \.self) { index in
                let point = points[index]
                let highlight = hovered >= 0 && (index == hovered || index == hovered + 1)
                let text = highlight ? colors.accent : colors.text
                HStack(alignment: .top, spacing: 0) {
                    Text(formatFixed(Double(point.position), 3))
                        .foregroundStyle(text)
                        .font(theme.typography.body12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(formatFixed(Double(point.speed), 1))
                        .foregroundStyle(text)
                        .font(theme.typography.body12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .background(point.internal ? internalRow : externalRow)
            }
        }
    }

    /// The Canvas of the plot, in points where Compose draws in pixels: a
    /// hairline is a pixel wide, the levels three pixels and the profile 2 points.
    private func plot(_ points: [ActualSpeedPoint], _ hovered: Int, width: CGFloat, height: CGFloat) -> some View {
        let profile = self.profile
        let pixel = 1 / displayScale
        return Canvas { context, size in
            let inner = CGRect(x: plotPadding, y: plotPadding, width: size.width - plotPadding * 2, height: size.height - plotPadding * 2)
            let offset = levelStrip
            let sizeY = profile.highest - profile.lowest
            let sizeX = (points.last?.position ?? 0) - (points.first?.position ?? 0)
            if sizeX > 0 && points.count >= 2 {
                let inverseY: Float = sizeY == 0 ? 0 : 1 / sizeY
                let x0 = points[0].position
                func x(_ position: Float) -> CGFloat {
                    inner.minX + offset + CGFloat(min(max((position - x0) / sizeX, 0), 1)) * (inner.width - offset)
                }
                func y(_ speed: Float) -> CGFloat {
                    inner.minY + CGFloat(1 - min(max((speed - profile.lowest) * inverseY, 0), 1)) * inner.height
                }
                func line(_ color: Color, _ from: CGPoint, _ to: CGPoint, _ width: CGFloat) {
                    var path = Path()
                    path.move(to: from)
                    path.addLine(to: to)
                    context.stroke(path, with: .color(color), lineWidth: width)
                }
                // horizontal levels
                for level in profile.levels {
                    let levelY = inner.minY + CGFloat(1 - min(max((level.first - profile.lowest) * inverseY, 0), 1)) * inner.height
                    line(rgb(level.second).opacity(0.5), CGPoint(x: inner.minX + 0.1 * offset, y: levelY), CGPoint(x: inner.minX + 0.9 * offset, y: levelY), 3 * pixel)
                }
                // vertical positions
                for n in 0..<(points.count - 1) {
                    let lineX = x(points[n].position)
                    line(points[n].internal ? gridSecondary : gridMain, CGPoint(x: lineX, y: inner.minY), CGPoint(x: lineX, y: inner.maxY), pixel)
                }
                line(gridMain, CGPoint(x: inner.maxX, y: inner.minY), CGPoint(x: inner.maxX, y: inner.maxY), pixel)
                // profile
                for n in 0..<(points.count - 1) {
                    line(
                        hovered == n ? orca : profileBase,
                        CGPoint(x: x(points[n].position), y: y(points[n].speed)),
                        CGPoint(x: x(points[n + 1].position), y: y(points[n + 1].speed)),
                        2
                    )
                }
            }
        }
        .frame(width: width, height: height)
    }
}

/// The segment a finger picked on the plot of a profile, which another profile forgets.
private struct HoveredSegment: Equatable {
    var profile: ActualSpeedProfile?
    var segment = -1
}

/// plot()'s hovered segment: the one whose x span holds the finger's, or -1.
private func segmentAt(_ points: [ActualSpeedPoint], _ x: Float, _ width: Float) -> Int {
    if points.count < 2 { return -1 }
    let sizeX = points[points.count - 1].position - points[0].position
    if sizeX <= 0 { return -1 }
    let t = min(max(x / width, 0), 0.9999)
    for n in 0..<(points.count - 1) {
        let t1 = min(max((points[n].position - points[0].position) / sizeX, 0), 1)
        let t2 = min(max((points[n + 1].position - points[0].position) / sizeX, 0), 1)
        if t1 < t && t < t2 { return n }
    }
    return -1
}

private func rgb(_ color: Int) -> Color {
    Color(.sRGB, red: Double((color >> 16) & 0xFF) / 255, green: Double((color >> 8) & 0xFF) / 255, blue: Double(color & 0xFF) / 255, opacity: 1)
}

private let plotHeight: CGFloat = 135
private let tableHeight: CGFloat = 160
private let plotPadding: CGFloat = 4
/// plot()'s offset: the strip on the left where the range's levels stand.
private let levelStrip: CGFloat = 10
private let gridMain = Color(.sRGB, red: 0.5, green: 0.5, blue: 0.5, opacity: 0.5)
private let gridSecondary = Color(.sRGB, red: 0, green: 150.0 / 255, blue: 136.0 / 255, opacity: 0.5)
private let profileBase = Color(.sRGB, red: 0.8, green: 0.8, blue: 0.8, opacity: 1)
private let orca = Color(.sRGB, red: 0, green: 150.0 / 255, blue: 136.0 / 255, opacity: 1)
private let internalRow = Color(.sRGB, red: 0, green: 150.0 / 255, blue: 136.0 / 255, opacity: 0.15)
private let externalRow = Color(.sRGB, red: 0.2, green: 0.2, blue: 0.2, opacity: 0.25)

private func stringResourceOf(_ propertiesShown: Bool, _ catalog: OrcaCatalog) -> String {
    propertiesShown ? catalog.translate("Hide") : catalog.translate("Show")
}

/// The detail of render_position_window(): what the view type colours the move by.
private func positionDetail(_ vertex: ToolpathsVertex, _ viewType: ToolpathsViewType, _ catalog: OrcaCatalog) -> String {
    let na = catalog.translate("N/A")
    func format(_ decimals: Int, _ value: Float) -> String { formatFixed(Double(value), decimals) }
    switch viewType {
    case .featureType:
        if vertex.extrusion {
            return vertex.role.map { roleName($0) } ?? na
        } else if vertex.type != .noop {
            return moveTypeName(vertex.type, catalog)
        } else {
            // Noop moves are not shown in the "Line type" view.
            return na
        }
    case .height: return catalog.translate("Height: ") + (vertex.extrusion ? format(2, vertex.height) : na)
    case .width: return catalog.translate("Width: ") + (vertex.extrusion ? format(2, vertex.width) : na)
    case .volumetricFlowRate: return catalog.translate("Flow: ") + (vertex.extrusion ? format(2, vertex.volumetricRate) : na)
    case .fanSpeed: return catalog.translate("Fan: ") + format(0, vertex.fanSpeed)
    case .temperature: return catalog.translate("Temperature: ") + format(0, vertex.temperature)
    case .layerTimeLinear, .layerTimeLogarithmic: return catalog.translate("Layer Time: ") + format(1, vertex.layerDuration)
    case .tool: return catalog.translate("Tool: ") + String(vertex.extruder + 1)
    case .colorPrint: return catalog.translate("Color: ") + String(vertex.color + 1)
    case .acceleration: return catalog.translate("Acceleration: ") + format(0, vertex.acceleration)
    case .jerk: return catalog.translate("Jerk: ") + format(1, vertex.jerk)
    case .pressureAdvance: return catalog.translate("PA: ") + formatFixed(Double(vertex.pressureAdvance), 4)
    default: return ""
    }
}

/// The properties table of render_position_window(), in its order.
private func positionProperties(_ vertex: ToolpathsVertex, _ catalog: OrcaCatalog) -> [(String, String)] {
    let na = catalog.translate("N/A")
    let mm = catalog.translate("mm")
    let mmPerSecond = catalog.translate("mm/s")
    func format(_ decimals: Int, _ value: Float, _ suffix: String = " ") -> String { formatFixed(Double(value), decimals) + suffix }
    return [
        (catalog.translate("Type"), moveTypeName(vertex.type, catalog)),
        (catalog.translate("Line Type"), vertex.extrusion ? vertex.role.map { roleName($0) } ?? na : na),
        (catalog.translate("Width"), vertex.extrusion ? format(3, vertex.width) + mm : na),
        (catalog.translate("Height"), vertex.extrusion ? format(3, vertex.height) + mm : na),
        (catalog.translate("Layer"), String(vertex.layer + 1)),
        (catalog.translate("Speed"), format(1, vertex.feedrate) + mmPerSecond),
        (catalog.translate("Acceleration"), format(0, vertex.acceleration) + catalog.translate("mm/s²")),
        (catalog.translate("Jerk"), format(1, vertex.jerk) + mmPerSecond),
        (catalog.translate("Flow rate"), vertex.extrusion ? format(3, vertex.volumetricRate) + catalog.translate("mm³/s") : na),
        (catalog.translate("Fan speed"), format(0, vertex.fanSpeed, " %")),
        (catalog.translate("Temperature"), format(0, vertex.temperature) + catalog.translate("°C")),
        (catalog.translate("Pressure Advance"), formatFixed(Double(vertex.pressureAdvance), 4)),
        (catalog.translate("Time"), "\(LegendFormat.dhms(vertex.estimatedTime)) (\(formatFixed(Double(vertex.time), 3))s)"),
    ]
}

/// to_string(EMoveType) of GCodeViewer.cpp.
private func moveTypeName(_ type: ToolpathsMoveType, _ catalog: OrcaCatalog) -> String {
    let msgid = switch type {
    case .noop: "Noop"
    case .retract: "Retract"
    case .unretract: "Unretract"
    case .seam: "Seam"
    case .toolChange: "Tool Change"
    case .colorChange: "Color Change"
    case .pausePrint: "Pause Print"
    case .customGCode: "Custom G-code"
    case .travel: "Travel"
    case .wipe: "Wipe"
    case .extrude: "Extrude"
    }
    return catalog.translate(msgid)
}

/// ColorRGB::X(), Y() and Z().
private let axisX = Color(.sRGB, red: 255.0 / 255, green: 60.0 / 255, blue: 91.0 / 255)
private let axisY = Color(.sRGB, red: 100.0 / 255, green: 200.0 / 255, blue: 24.0 / 255)
private let axisZ = Color(.sRGB, red: 47.0 / 255, green: 136.0 / 255, blue: 233.0 / 255)
