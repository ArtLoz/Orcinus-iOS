// Port of :core:ui color/ColorPickerDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

extension EnvironmentValues {
    /// LocalColorPickerStore: where ColorPickerDialog keeps its favorites and
    /// palette sidebar (OrcaSlicer.conf); the app root provides it.
    @Entry public var colorPickerStore: (any ColorPickerStore)? = nil
}

/// OrcaSlicer 2.5's ColorPickerDialog and its page
/// (resources/web/dialog/ColorPickerDialog), as a sheet: the hue and lightness
/// spectrum at the colour's saturation, the saturation and opacity, the hex,
/// HSL and RGB values, a gradient of up to ColorPickerOptions.maxGradientColors
/// colours where `options` allow one, the colour it opened with and the saved
/// favorites, and the palettes (basic, Orca, RAL Classic, gradients) with
/// their filter. `onConfirm` has OK's selection (dialog.selection()), which
/// the caller compares with `initial` itself; `preserveMultiColor` tells that
/// the caller's own colours are more than the picker can show, and stay until
/// another colour is chosen.
///
/// Its eyedropper (ColorSampler) picks a colour from the app's own window,
/// as iOS lets an app read no other app's pixels: a frozen picture of the
/// screen under the sheet covers it, and the sheet comes back with the colour
/// picked.
///
/// Shown while `initial` is set: on a phone a bottom sheet at the whole screen,
/// on a larger window a dialog in its middle, 420 points wide, or wider with
/// the palettes beside the picker; a swipe down, or a tap beside the dialog, is
/// Cancel.
public struct ColorPickerDialog: ViewModifier {
    let initial: ColorSelection?
    let onConfirm: (ColorSelection) -> Void
    let onDismiss: () -> Void
    let options: ColorPickerOptions
    let preserveMultiColor: Bool
    /// The palette sidebar is open, which makes the dialog of a larger window wider.
    @State private var sidebarOpen = false

    public init(
        initial: ColorSelection?,
        onConfirm: @escaping (ColorSelection) -> Void,
        onDismiss: @escaping () -> Void,
        options: ColorPickerOptions = ColorPickerOptions(),
        preserveMultiColor: Bool = false
    ) {
        self.initial = initial
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self.options = options
        self.preserveMultiColor = preserveMultiColor
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(
            value: initial,
            onDismissRequest: onDismiss,
            dialogWidth: sidebarOpen ? wideWidth : narrowWidth,
            skipPartiallyExpanded: true
        ) { initial in
            ColorPickerContent(
                initial: initial,
                onConfirm: onConfirm,
                onDismiss: onDismiss,
                options: options,
                preserveMultiColor: preserveMultiColor,
                sidebarOpen: $sidebarOpen
            )
        }
    }
}

extension View {
    /// ColorPickerDialog while `initial` is set.
    public func colorPickerDialog(
        initial: ColorSelection?,
        onConfirm: @escaping (ColorSelection) -> Void,
        onDismiss: @escaping () -> Void,
        options: ColorPickerOptions = ColorPickerOptions(),
        preserveMultiColor: Bool = false
    ) -> some View {
        modifier(ColorPickerDialog(initial: initial, onConfirm: onConfirm, onDismiss: onDismiss, options: options, preserveMultiColor: preserveMultiColor))
    }
}

private struct ColorPickerContent: View {
    let onConfirm: (ColorSelection) -> Void
    let onDismiss: () -> Void
    let options: ColorPickerOptions
    @Binding var sidebarOpen: Bool
    @State private var page: PickerPage
    @State private var palette = ColorPickerPalettes.basic
    /// The store was read: iOS can run the sheet's task again once the sampler's cover has gone.
    @State private var loaded = false
    // ColorSampler (can_sample_screen): the window under the picker; `sampling` (m_sampling) while its picture covers the sheet.
    @State private var sampler = ColorSamplerHost()
    @State private var sampling = false
    @State private var snapshot: ScreenSnapshot?
    @Environment(\.colorPickerStore) private var store
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWindowLayout) private var layout

    init(
        initial: ColorSelection,
        onConfirm: @escaping (ColorSelection) -> Void,
        onDismiss: @escaping () -> Void,
        options: ColorPickerOptions,
        preserveMultiColor: Bool,
        sidebarOpen: Binding<Bool>
    ) {
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self.options = options
        _sidebarOpen = sidebarOpen
        _page = State(initialValue: PickerPage.open(initial, options, preserveMultiColor))
    }

    /// The palettes this caller can use.
    private var paletteIds: [String] {
        ColorPickerPalettes.names.map(\.first).filter { $0 != ColorPickerPalettes.gradient || options.allowGradient }
    }

    var body: some View {
        let colors = theme.colors
        let wide = layout != .compact
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Color Picker"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            if page.preserveNotice {
                Text(catalog.translate("The current multi-color selection is kept until you choose a different color."))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body13)
                    .padding(.bottom, 8)
            }
            if wide {
                // The palette sidebar stands left of the picker, as on the desktop.
                HStack(alignment: .top, spacing: 12) {
                    if sidebarOpen {
                        palettes(listHeight: 420)
                            .frame(width: sidebarWidth)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            editors(spectrumHeight: 180)
                            actions
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        editors(spectrumHeight: 160)
                        if sidebarOpen { palettes(listHeight: 260) }
                        actions
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .padding(.horizontal, 16)
        .task { await load() }
        .colorSampler(sampler, snapshot: snapshot, onPick: { red, green, blue in
            // ColorPickerDialog::sample_screen()'s callback and the page's sampled_color: setSampling(false),
            // and applySampledRgb() replaces the active colour's RGB, keeping its alpha.
            endSampling()
            page.render(page.state.setRgb([red, green, blue].map(Double.init)), nil, reset: true)
        }, onCancel: endSampling)
    }

    /// The constructor reads the sidebar's state and the favorites before the page shows them.
    private func load() async {
        if loaded { return }
        let saved = if let store { await store.load() } else { ColorPickerSaved() }
        loaded = true
        page.favorites = ColorPickerModel.normalizeFavorites(saved.favorites)
        page.favoritesWritable = store != nil && saved.favoritesWritable
        // init(): the sidebar as it was left; a palette this caller cannot use shows the basic one.
        sidebarOpen = saved.sidebarOpen
        palette = paletteIds.contains(saved.palette) ? saved.palette : ColorPickerPalettes.basic
    }

    private func saveUi() {
        guard let store else { return }
        let (sidebarOpen, palette) = (sidebarOpen, palette)
        Task { await store.saveUi(sidebarOpen: sidebarOpen, palette: palette) }
    }

    /// The current colour's preview adds it to the favorites, first, as the page does.
    private func saveFavorite() {
        guard let selection = page.state.exportSelection(), page.favoritesWritable, page.invalid.isEmpty else { return }
        let favorites = Array(([selection] + page.favorites.filter { $0 != selection }).prefix(ColorPickerModel.favoriteSlots))
        page.favorites = favorites
        guard let store else { return }
        Task {
            if let saved = await store.saveFavorites(favorites) { page.favorites = ColorPickerModel.normalizeFavorites(saved) }
        }
    }

    /// sampleScreen(): one sampler at a time. The picture covers the sheet at once, as the desktop's overlay does the screen.
    private func sample() {
        if sampling { return }
        sampling = true
        let shot = sampler.capture()
        // Nothing to sample from ends the sampling as a cancel does.
        if shot == nil { sampling = false }
        withoutAnimation { snapshot = shot }
    }

    private func endSampling() {
        withoutAnimation { snapshot = nil }
        sampling = false
    }

    private func editors(spectrumHeight: CGFloat) -> some View {
        Editors(page: page, spectrumHeight: spectrumHeight, onSaveFavorite: saveFavorite)
    }

    private func palettes(listHeight: CGFloat) -> some View {
        PalettePanel(
            page: page,
            paletteIds: paletteIds,
            palette: palette,
            onPalette: {
                palette = $0
                saveUi()
            },
            listHeight: listHeight
        )
    }

    private var actions: some View {
        Actions(
            sidebarOpen: sidebarOpen,
            onToggleSidebar: {
                sidebarOpen.toggle()
                saveUi()
            },
            onSample: ColorSamplerHost.canSample ? { sample() } : nil,
            sampling: sampling,
            canConfirm: page.invalid.isEmpty,
            onConfirm: { if let selection = ColorPickerModel.normalize(page.state.exportSelection(), options) { onConfirm(selection) } },
            onCancel: onDismiss
        )
    }
}

/// The changes `body` makes take effect without an animation: the frozen picture covers the sheet at once.
@MainActor
private func withoutAnimation(_ body: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, body)
}

/// The page's state (colorpicker.js): the model's state, the HSL last shown
/// or set (hslMemory), the editors' invalid values and which of them was
/// typed in last, and the favorites.
@MainActor
@Observable
private final class PickerPage {
    private(set) var state: ColorPickerState
    let preserveNotice: Bool

    /// hslMemory, kept as displayHsl() leaves it after every change.
    private(set) var hsl: [Double]

    /// The selection the dialog opened with; the original swatch shows it and restores it.
    let original: ColorSelection

    /// How many times render(true) has given every editor its value again.
    private(set) var reset = 0

    /// The editor whose input changed the colour last (render()'s `editing`), whose text stays as typed.
    var editor: String?

    /// The editors with an invalid or incomplete value, and the message of each; OK waits for none.
    var invalid = LinkedHashMap<String, String>()

    var favorites: [ColorSelection] = []
    var favoritesWritable = false

    init(_ initial: ColorPickerState, preserveNotice: Bool) {
        state = initial
        self.preserveNotice = preserveNotice
        hsl = ColorPickerModel.displayHsl([0, 0, 50], initial.activeColor)
        original = initial.exportSelection()!
    }

    /// render(): the state taken, with the editor that changed it, or every editor reset.
    func render(_ next: ColorPickerState?, _ editor: String?, reset: Bool = false, memory: [Double]? = nil) {
        guard let next else { return }
        state = next
        hsl = ColorPickerModel.displayHsl(memory ?? hsl, next.activeColor)
        self.editor = editor
        if reset {
            self.reset += 1
            invalid = [:]
        }
    }

    /// setHslChannel(): one of hue, saturation and lightness, the other two as last shown.
    func setHslChannel(_ index: Int, _ value: Double, _ editor: String?) {
        var memory = hsl
        memory[index] = value
        render(state.setRgb(ColorPickerModel.hslToRgb(memory).map(Double.init)), editor, memory: memory)
    }

    /// sampleSpectrum(): the spectrum's x is the hue, its y the lightness, at
    /// the saturation shown; `fx` and `fy` from 0 to 1.
    func sampleSpectrum(_ fx: Double, _ fy: Double) {
        let memory = [ColorPickerModel.round1(fx * 360), hsl[1], ColorPickerModel.round1((1 - fy) * 100)]
        // A pick replaces every editor's value, so any invalid one typed before goes.
        render(state.setRgb(ColorPickerModel.hslToRgb(memory).map(Double.init)), nil, reset: true, memory: memory)
    }

    /// The dialog's constructor and the page's init(): the initial selection
    /// normalized with the caller's options; a gradient of more colours than
    /// the page allows opens as its first colour, kept like the caller's
    /// other multi-colour selections until another colour is chosen.
    static func open(_ initial: ColorSelection, _ options: ColorPickerOptions, _ preserveMultiColor: Bool) -> PickerPage {
        let maxGradientColors = min(colorPickerMaxGradientColors, options.gradientColorLimit)
        var pageOptions = options
        pageOptions.maxGradientColors = maxGradientColors
        var selection = ColorPickerModel.normalize(initial, options) ?? ColorSelection.solid("#000000FF")
        var preserve = preserveMultiColor
        if selection.type == .gradient && selection.colors.count > maxGradientColors {
            selection = ColorSelection.solid(selection.colors[0])
            preserve = true
        }
        return PickerPage(ColorPickerState.create(pageOptions, selection) ?? ColorPickerState.create(pageOptions)!, preserveNotice: preserve)
    }
}

/// The right panel of the page: spectrum, sliders, gradient, values, and the swatches.
private struct Editors: View {
    let page: PickerPage
    let spectrumHeight: CGFloat
    let onSaveFavorite: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let state = page.state
        let color = state.activeColor
        let hsl = page.hsl
        let allowAlpha = state.options.allowAlpha
        let selection = state.exportSelection()
        Spectrum(page: page)
            .frame(height: spectrumHeight)
        // The saturation slider: the spectrum is drawn at the saturation it sets.
        ValueSlider(
            value: hsl[1],
            onValue: { page.setHslChannel(1, $0, saturationSlider) },
            description: catalog.translate("Saturation"),
            thumb: hslColor(hsl[0], hsl[1], hsl[2]),
            thumbOpaque: true,
            tile: nil,
            track: [hslColor(hsl[0], 0, hsl[2]), hslColor(hsl[0], 100, hsl[2])]
        )
        if allowAlpha {
            let opaque = toColor(ColorBytes(red: color.red, green: color.green, blue: color.blue))
            ValueSlider(
                value: Double(color.alpha) / 255 * 100,
                onValue: { page.render(page.state.setAlphaPercent($0), opacitySlider) },
                description: catalog.translate("Opacity"),
                thumb: toColor(color),
                thumbOpaque: color.alpha == 255,
                tile: 8,
                track: [opaque.opacity(0), opaque]
            )
        }
        if state.options.allowGradient {
            // The mode switch: Solid or Gradient.
            OrcaSegmentedSwitch(
                [catalog.translate("Solid", context: "Color picker"), catalog.translate("Gradient")],
                selectedIndex: state.mode == .gradient ? 1 : 0,
                onSelect: { page.render(page.state.setMode($0 == 1 ? .gradient : .solid), nil, reset: true) }
            )
            if state.mode == .gradient, let selection { GradientBar(page: page, selection: selection) }
        }
        HStack(alignment: .center, spacing: 8) {
            EditorField(
                id: hexField,
                page: page,
                shown: ColorPickerModel.toHex(color).substring(1, allowAlpha ? 9 : 7),
                label: "#",
                description: catalog.translate("Hex color"),
                number: false
            ) { raw in
                let text = raw.take(allowAlpha ? 9 : 7)
                if let next = page.state.setHex(text.hasPrefix("#") ? text : "#" + text) {
                    page.invalid[hexField] = nil
                    page.render(next, hexField)
                } else {
                    page.invalid[hexField] = hexMessage
                }
                return text
            }
            if allowAlpha {
                NumberField(
                    id: opacityField,
                    page: page,
                    value: ColorPickerModel.round(Double(color.alpha) / 255 * 100),
                    max: 100,
                    label: nil,
                    description: catalog.translate("Opacity percent"),
                    unit: "%"
                ) { page.state.setAlphaPercent($0) }
                    .frame(width: 96)
            }
        }
        HStack(spacing: 8) {
            ForEach(hslFields.indices, id: \.self) { index in
                let (id, label, max) = hslFields[index]
                // Shown in whole numbers; hslMemory keeps the exact values.
                NumberField(id: id, page: page, value: ColorPickerModel.round(hsl[index]), max: max, label: label, description: label) {
                    page.setHslChannel(index, $0, id)
                    return nil
                }
            }
        }
        HStack(spacing: 8) {
            ForEach(rgbFields.indices, id: \.self) { index in
                let (id, label) = rgbFields[index]
                NumberField(id: id, page: page, value: color.rgb[index], max: 255, label: label, description: label) { value in
                    var rgb = page.state.activeColor.rgb.map(Double.init)
                    rgb[index] = value
                    return page.state.setRgb(rgb)
                }
            }
        }
        if let message = page.invalid.values.first {
            Text(catalog.translate(message))
                .foregroundStyle(theme.colors.error)
                .font(theme.typography.body12)
        }
        Swatches(page: page, selection: selection, onSaveFavorite: onSaveFavorite)
    }
}

/// The spectrum: hue from left to right, lightness from top to bottom, painted at the saturation shown.
private struct Spectrum: View {
    let page: PickerPage
    @State private var size = CGSize.zero
    @Environment(\.displayScale) private var displayScale
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let hsl = page.hsl
        Canvas { context, size in
            let whole = Path(CGRect(origin: .zero, size: size))
            let bottom = CGPoint(x: 0, y: size.height)
            context.fill(whole, with: .linearGradient(
                Gradient(colors: (0...6).map { hslColor(Double($0) * 60, 100, 50) }), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)
            ))
            context.fill(whole, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white.opacity(0), location: 0.5),
                    .init(color: .black.opacity(0), location: 0.5),
                    .init(color: .black, location: 1),
                ]),
                startPoint: .zero,
                endPoint: bottom
            ))
            // HSL desaturation blends each colour toward the grey of its lightness, which only depends on the row.
            if hsl[1] < 100 {
                let grey = 1 - hsl[1] / 100
                context.fill(whole, with: .linearGradient(Gradient(colors: [.white.opacity(grey), .black.opacity(grey)]), startPoint: .zero, endPoint: bottom))
            }
            let center = CGPoint(x: hsl[0] / 360 * (size.width - 1), y: (1 - hsl[2] / 100) * (size.height - 1))
            context.stroke(circle(center, 7), with: .color(.black.opacity(0.6)), lineWidth: 1)
            context.stroke(circle(center, 6), with: .color(.white), lineWidth: 2)
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .circular))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { pick($0.location) })
        .accessibilityElement()
        .accessibilityLabel(catalog.translate("Color Picker"))
    }

    /// Spectrum position maps straight to hue and lightness, a whole pixel at a time.
    private func pick(_ position: CGPoint) {
        let fraction = { (at: CGFloat, length: CGFloat) -> Double in
            let pixels = Int((length * displayScale).rounded())
            return Double(max(0, min(pixels - 1, Int((at * displayScale).rounded(.down))))) / Double(max(1, pixels - 1))
        }
        page.sampleSpectrum(fraction(position.x, size.width), fraction(position.y, size.height))
    }
}

/// A range input of the page (satSlider, opacitySlider): 0 to 100 in tenths,
/// over its gradient, and over a checkerboard of `tile` where the gradient is
/// translucent.
private struct ValueSlider: View {
    let value: Double
    let onValue: (Double) -> Void
    let description: String
    let thumb: Color
    let thumbOpaque: Bool
    let tile: CGFloat?
    let track: [Color]
    @State private var width: CGFloat = 0
    @GestureState private var dragging: Double?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let shown = dragging ?? value
        let checker = checkerColors(theme.colors)
        Canvas { context, size in
            let barHeight: CGFloat = 8
            let bar = CGRect(x: 0, y: (size.height - barHeight) / 2, width: size.width, height: barHeight)
            if let tile { checkerboard(context, in: Path(bar), size, tile, checker) }
            context.fill(
                Path(roundedRect: bar, cornerRadius: barHeight / 2, style: .circular),
                with: .linearGradient(Gradient(colors: track), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
            )
            let center = CGPoint(x: sliderInset + (size.width - 2 * sliderInset) * shown / 100, y: size.height / 2)
            if let tile, !thumbOpaque {
                let around = CGRect(x: center.x - sliderInset, y: center.y - sliderInset, width: 2 * sliderInset, height: 2 * sliderInset)
                checkerboard(context, in: Path(around), size, tile, checker)
            }
            context.fill(circle(center, sliderInset - 1), with: .color(thumb))
            context.stroke(circle(center, sliderInset - 1), with: .color(.white), lineWidth: 2)
            context.stroke(circle(center, sliderInset), with: .color(.black.opacity(0.35)), lineWidth: 1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($dragging) { value, state, _ in state = at(value.location.x) }
                .onChanged { onValue(at($0.location.x)) }
        )
        .accessibilityRepresentation {
            Slider(value: Binding(get: { shown }, set: { onValue(ColorPickerModel.round1(min(max($0, 0), 100))) }), in: 0...100) { Text(description) }
        }
    }

    private func at(_ x: CGFloat) -> Double {
        let fraction = min(max((x - sliderInset) / max(width - 2 * sliderInset, 1), 0), 1)
        return ColorPickerModel.round1(fraction * 100)
    }
}

/// How far the ends of the sliders' and the gradient's travel stand from their edges.
private let sliderInset: CGFloat = 10

/// The gradient's colours (gradientCtrlBar): a thumb for each, evenly spaced
/// on the gradient, the selected one larger; a tap selects the nearest. With
/// more than two colours allowed, − takes the selected one away and + adds one
/// after it, up to the limit.
private struct GradientBar: View {
    let page: PickerPage
    let selection: ColorSelection
    @State private var width: CGFloat = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let count = selection.colors.count
        let limit = page.state.options.maxGradientColors
        let full = count >= limit
        HStack(alignment: .center, spacing: 6) {
            bar
            if limit > 2 {
                if count > 2 {
                    StepButton(icon: minusIcon, description: catalog.translate("Remove color"), enabled: true) {
                        page.render(page.state.removeGradientColor(), nil, reset: true)
                    }
                }
                // aria-disabled: a full gradient's + stays, dimmed, with the limit as its description.
                StepButton(
                    icon: plusIcon,
                    description: full
                        ? catalog.translate("Up to %d colors supported.").replacingOccurrences(of: "%d", with: String(limit))
                        : catalog.translate("Add color"),
                    enabled: !full
                ) {
                    page.render(page.state.addGradientColor(), nil, reset: true)
                }
            }
        }
    }

    private var bar: some View {
        let last = selection.colors.count - 1
        let checker = checkerColors(theme.colors)
        let outline = theme.colors.text
        let active = page.state.active
        return Canvas { context, size in
            let thumbSize: CGFloat = 20
            let bar = CGRect(x: 0, y: (size.height - thumbSize) / 2, width: size.width, height: thumbSize)
            let shape = Path(roundedRect: bar, cornerRadius: 4, style: .circular)
            checkerboard(context, in: Path(bar), size, 8, checker)
            context.fill(shape, with: selectionShading(selection, width: size.width))
            context.stroke(shape, with: .color(outline.opacity(0.3)), lineWidth: 1)
            for (index, hex) in selection.colors.enumerated() {
                let x = sliderInset + (size.width - 2 * sliderInset) * CGFloat(index) / CGFloat(max(1, last))
                let pressed = index == active
                let side = pressed ? thumbSize : 10
                let ring: CGFloat = pressed ? 2 : 1
                let thumb = CGRect(x: x - side / 2, y: size.height / 2 - side / 2, width: side, height: side)
                let thumbShape = Path(roundedRect: thumb, cornerRadius: pressed ? 4 : 1, style: .circular)
                context.fill(thumbShape, with: .color(hexColor(hex)))
                context.stroke(thumbShape, with: .color(.white), lineWidth: ring)
                context.stroke(
                    Path(roundedRect: thumb.insetBy(dx: -ring, dy: -ring), cornerRadius: pressed ? 5 : 2, style: .circular),
                    with: .color(.black.opacity(0.5)),
                    lineWidth: 1
                )
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            // Thumbs sit at 10 + (width - 20) * i / last.
            let fraction = min(max((tap.location.x - sliderInset) / max(1, width - 2 * sliderInset), 0), 1)
            select((fraction * CGFloat(last)).roundToInt())
        })
        .accessibilityElement()
        .accessibilityLabel(catalog.translate("Gradient"))
        .accessibilityValue(selection.colors.getOrNull(active) ?? "")
        // VoiceOver has no place on the bar to tap: a swipe up or down selects the next or the previous colour.
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(min(active + 1, last))
            case .decrement: select(max(active - 1, 0))
            @unknown default: break
            }
        }
    }

    private func select(_ index: Int) {
        if index == page.state.active { return }
        var next = page.state
        next.active = index
        page.render(next, nil, reset: true)
    }
}

private struct StepButton: View {
    let icon: PageIcon
    let description: String
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button { if enabled { onClick() } } label: {
            PageIconView(icon: icon, tint: colors.textSide)
                .frame(width: 10, height: 10)
                .frame(width: 28, height: 28)
                .background(colors.buttonBackground, in: RoundedRectangle(cornerRadius: 4, style: .circular))
                .opacity(enabled ? 1 : 0.4)
                .padding(touchMargin)
        }
        .buttonStyle(.orcaPlain)
        .padding(-touchMargin)
        .accessibilityLabel(description)
    }
}

/// How far a small button takes a finger beyond its box, as Compose's clickable does up to its minimum touch target.
private let touchMargin: CGFloat = 8

/// An editor of the page: its label and text, which keeps what is typed while
/// it is the one typed in or holds an invalid value, and takes the colour's
/// value otherwise (render()); leaving it normalizes the text ("05" to "5").
private struct EditorField: View {
    let id: String
    let page: PickerPage
    let shown: String
    let label: String?
    let description: String
    /// The keyboard of numbers; else the one of letters and digits.
    let number: Bool
    let unit: String?
    let onInput: (String) -> String
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.orcaTheme) private var theme

    init(
        id: String,
        page: PickerPage,
        shown: String,
        label: String?,
        description: String,
        number: Bool,
        unit: String? = nil,
        onInput: @escaping (String) -> String
    ) {
        self.id = id
        self.page = page
        self.shown = shown
        self.label = label
        self.description = description
        self.number = number
        self.unit = unit
        self.onInput = onInput
        _text = State(initialValue: shown)
    }

    /// LaunchedEffect(shown, page.editor).
    private struct Shown: Equatable {
        let text: String
        let editor: String?
    }

    var body: some View {
        let colors = theme.colors
        let invalid = page.invalid[id] != nil
        HStack(alignment: .center, spacing: 0) {
            if let label {
                Text(label)
                    .foregroundStyle(invalid ? colors.error : colors.textLabel)
                    .font(theme.typography.body13)
                    .padding(.trailing, 4)
                    .accessibilityHidden(true)
            }
            OrcaTextField(text, onValueChange: { text = onInput($0) }, unit: unit)
                #if os(iOS)
                .orcaNumberKeyboard(number ? .numbersAndPunctuation : .asciiCapable)
                #endif
                .submitLabel(.done)
                .onSubmit { focused = false }
                .focused($focused)
                .accessibilityLabel(description)
        }
        .onChange(of: page.reset) { text = shown }
        .onChange(of: Shown(text: shown, editor: page.editor)) {
            if page.editor != id && page.invalid[id] == nil { text = shown }
        }
        .onChange(of: focused) { wasFocused, isFocused in
            guard wasFocused, !isFocused else { return }
            if page.invalid[id] == nil { text = shown }
            if page.editor == id { page.editor = nil }
        }
    }
}

/// A number input of the page (bindValue()): a whole number from 0 to `max`;
/// a number past either end snaps to it, an empty field or another number is
/// invalid. `apply` changes the state with the value, or does it itself and
/// answers nil.
private struct NumberField: View {
    let id: String
    let page: PickerPage
    let value: Int
    let max: Int
    let label: String?
    let description: String
    var unit: String?
    let apply: (Double) -> ColorPickerState?

    var body: some View {
        EditorField(id: id, page: page, shown: String(value), label: label, description: description, number: true, unit: unit) { raw in
            var text = raw
            if let number = finite(text) {
                let clamped = min(Swift.max(number, 0), Double(max))
                if clamped != number { text = String(Int(clamped)) }
            }
            if let typed = finite(text), typed == typed.rounded(.down), typed >= 0, typed <= Double(max) {
                page.invalid[id] = nil
                if let next = apply(typed) { page.render(next, id) } else { page.editor = id }
            } else {
                page.invalid[id] = invalidInput
            }
            return text
        }
    }

    private func finite(_ text: String) -> Double? {
        text.toDoubleOrNull().flatMap { $0.isFinite ? $0 : nil }
    }
}

/// The bottom row: the original colour, the current one (which a tap saves), and the favorites.
private struct Swatches: View {
    let page: PickerPage
    let selection: ColorSelection?
    let onSaveFavorite: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // Favorites keep every colour, but only those this caller can select are shown.
        let visible = page.favorites.filter { ColorPickerModel.normalize($0, shownOptions) != nil }
        HStack(alignment: .center, spacing: 6) {
            Button { page.render(page.state.applySelection(page.original), nil, reset: true) } label: {
                Swatch(selection: page.original, tile: 12)
                    .frame(width: previewSize, height: previewSize)
                    .overlay(alignment: .bottomTrailing) { Badge(icon: revertIcon) }
            }
            .buttonStyle(.orcaPlain)
            .accessibilityLabel(catalog.translate("Original color"))
            .accessibilityValue(page.original.colors.joined(separator: " → "))
            Button(action: onSaveFavorite) {
                Swatch(selection: selection, tile: 12)
                    .frame(width: previewSize, height: previewSize)
                    .overlay(alignment: .bottomTrailing) { if page.favoritesWritable { Badge(icon: starIcon) } }
            }
            .buttonStyle(.orcaPlain)
            .disabled(!page.favoritesWritable || !page.invalid.isEmpty)
            .opacity(page.favoritesWritable ? 1 : 0.6)
            .accessibilityLabel(catalog.translate("Save current color"))
            .accessibilityValue((selection?.colors ?? []).joined(separator: " → "))
            VStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(0..<favoriteColumns, id: \.self) { column in
                            cell(visible.getOrNull(row * favoriteColumns + column))
                        }
                    }
                }
            }
            .frame(maxWidth: 24 * CGFloat(favoriteColumns) + 4 * CGFloat(favoriteColumns - 1))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var shownOptions: ColorPickerOptions {
        var options = page.state.options
        options.allowAlpha = true
        return options
    }

    @ViewBuilder
    private func cell(_ favorite: ColorSelection?) -> some View {
        if let favorite {
            Button { page.render(page.state.applySelection(favorite), nil, reset: true) } label: {
                Swatch(selection: favorite, tile: 12)
                    .aspectRatio(1, contentMode: .fit)
            }
            .buttonStyle(.orcaPlain)
            .accessibilityLabel(favorite.colors.joined(separator: " → "))
        } else {
            RoundedRectangle(cornerRadius: 4, style: .circular)
                .fill(theme.colors.window)
                .strokeBorder(theme.colors.border, lineWidth: 1)
                .aspectRatio(1, contentMode: .fit)
        }
    }
}

/// The hover icon of a preview, which a touch screen shows in its corner.
private struct Badge: View {
    let icon: PageIcon

    var body: some View {
        PageIconView(icon: icon, tint: nil)
            .frame(width: 18, height: 18)
            .padding(2)
    }
}

/// The palette toggle, the eyedropper where the app can sample (`onSample`), then OK and Cancel.
private struct Actions: View {
    let sidebarOpen: Bool
    let onToggleSidebar: () -> Void
    let onSample: (() -> Void)?
    let sampling: Bool
    let canConfirm: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            PageToggle(icon: paletteIcon, description: catalog.translate("Palettes"), selected: sidebarOpen, onClick: onToggleSidebar)
            // eyedropperBtn, pressed while sampling (setSampling()).
            if let onSample {
                PageToggle(icon: eyedropperIcon, description: catalog.translate("Pick color from screen"), selected: sampling, onClick: onSample)
            }
            Spacer(minLength: 0)
            OrcaButton(catalog.translate("OK"), onClick: onConfirm, enabled: canConfirm)
            OrcaButton(catalog.translate("Cancel"), onClick: onCancel, style: .regular)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}

/// A square button of the page's bottom row, filled with the accent while it is on.
private struct PageToggle: View {
    let icon: PageIcon
    let description: String
    let selected: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            PageIconView(icon: icon, tint: selected ? colors.onAccent : colors.text)
                .frame(width: 16, height: 16)
                .frame(width: 32, height: 32)
                .background(selected ? colors.accent : colors.buttonBackground, in: RoundedRectangle(cornerRadius: 4, style: .circular))
                .padding(touchMargin)
        }
        .buttonStyle(.orcaPlain)
        .padding(-touchMargin)
        .accessibilityLabel(description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The palette sidebar: the palette's combo box, which the search button swaps
/// for a filter (closing it clears the filter), and the palette's colours this
/// caller can select. A solid colour edits the active colour, a gradient
/// replaces the selection.
private struct PalettePanel: View {
    let page: PickerPage
    let paletteIds: [String]
    let palette: String
    let onPalette: (String) -> Void
    let listHeight: CGFloat
    @State private var searching = false
    @State private var filter = ""
    /// remember(palette, query, options): the colours shown; nil before the first are looked up.
    @State private var entries: [Entry]?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    /// What the colours shown go by.
    private struct Query: Equatable {
        let palette: String
        let words: String
        let options: ColorPickerOptions
    }

    private struct Entry {
        let color: ColorPaletteEntry
        let swatch: ColorSelection?
    }

    var body: some View {
        let colors = theme.colors
        let query = Query(palette: palette, words: searching ? filter.trim().lowercased() : "", options: page.state.options)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 4) {
                if searching {
                    OrcaTextField(filter, onValueChange: { filter = $0 }, hint: catalog.translate("Filter colors"))
                    OrcaIconButton(.cross, contentDescription: catalog.translate("Search colors"), onClick: {
                        searching = false
                        filter = ""
                    })
                } else {
                    OrcaComboBox(
                        items: paletteIds,
                        selected: palette,
                        label: { id in catalog.translate(ColorPickerPalettes.names.first { $0.first == id }!.second) },
                        onSelect: onPalette
                    )
                    .frame(maxWidth: .infinity)
                    OrcaIconButton(.search, contentDescription: catalog.translate("Search colors"), onClick: { searching = true })
                }
            }
            if let entries, entries.isEmpty {
                Text(catalog.translate("No matching colors"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array((entries ?? []).enumerated()), id: \.offset) { _, entry in row(entry) }
                    }
                }
                .frame(height: listHeight)
            }
        }
        .onChange(of: query, initial: true) { entries = colorsOf(query) }
    }

    private func row(_ entry: Entry) -> some View {
        Button {
            // Solid palette colours edit the active colour while the gradient mode is on.
            let color = entry.color
            page.render(color.grad != nil ? page.state.applySelection(color.selection()) : page.state.setHex(color.hex!), nil, reset: true)
        } label: {
            HStack(alignment: .center, spacing: 8) {
                Swatch(selection: entry.swatch, tile: 12)
                    .frame(width: 28, height: 18)
                Text(paletteName(entry.color.name) { catalog.translate($0) })
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body13)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }

    private func colorsOf(_ query: Query) -> [Entry] {
        var shown = ColorPickerModel.fullOptions
        shown.maxGradientColors = query.options.maxGradientColors
        return ColorPickerPalettes.of(query.palette).compactMap { entry in
            let selection = entry.selection()
            if ColorPickerModel.normalize(selection, query.options) == nil || !paletteMatches(entry, query.words, { catalog.translate($0) }) { return nil }
            return Entry(color: entry, swatch: ColorPickerModel.normalize(selection, shown))
        }
    }
}

/// A selection over the page's checkerboard, so that a translucent colour shows it through.
private struct Swatch: View {
    let selection: ColorSelection?
    let tile: CGFloat
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let checker = checkerColors(theme.colors)
        let shape = RoundedRectangle(cornerRadius: 4, style: .circular)
        Canvas { context, size in
            let whole = Path(CGRect(origin: .zero, size: size))
            checkerboard(context, in: whole, size, tile, checker)
            if let selection { context.fill(whole, with: selectionShading(selection, width: size.width)) }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.colors.border, lineWidth: 1))
    }
}

extension ColorPaletteEntry {
    /// The palette entry as a selection: a gradient of its colours, or its colour.
    fileprivate func selection() -> ColorSelection {
        grad.map { ColorSelection(type: .gradient, colors: $0.split(separator: "-", omittingEmptySubsequences: false).map(String.init)) }
            ?? ColorSelection.solid(hex ?? "")
    }
}

/// paletteName(): a RAL entry's code and its translated name, a grey's percentage as it is, any other translated.
private func paletteName(_ name: String, _ translate: (String) -> String) -> String {
    let units = Array(name.utf16)
    let isDigit = { (unit: UInt16) in (0x30...0x39).contains(unit) }
    // RAL_NAME, "^(\d{4}) (.+)$".
    if units.count > 5 && units.prefix(4).allSatisfy(isDigit) && units[4] == 0x20 {
        return "\(name.substring(0, 4)) \(translate(name.substring(5)))"
    }
    // GREY_NAME, "^%\d+$".
    if units.count > 1 && units[0] == 0x25 && units.dropFirst().allSatisfy(isDigit) { return name }
    return translate(name)
}

/// paletteMatches(): every word of the filter in the shown name, the English one, or the hex digits.
private func paletteMatches(_ entry: ColorPaletteEntry, _ query: String, _ translate: (String) -> String) -> Bool {
    if query.isEmpty { return true }
    let haystack = [paletteName(entry.name, translate), entry.name, entry.hex ?? "", entry.grad ?? ""].joined(separator: " ").lowercased()
    return query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
        haystack.indexOf(String(word.first == "#" ? word.dropFirst() : word)) >= 0
    }
}

/// selectionBackground(): a gradient from left to right, or the colour.
private func selectionShading(_ selection: ColorSelection, width: CGFloat) -> GraphicsContext.Shading {
    selection.type == .gradient
        ? .linearGradient(Gradient(colors: selection.colors.map(hexColor)), startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
        : .color(hexColor(selection.colors[0]))
}

/// The two colours of the page's checkerboard.
private struct Checker {
    let light: Color
    let dark: Color
}

/// --checker-light and --checker-dark of the dialogs' theme.css.
private func checkerColors(_ colors: OrcaColors) -> Checker {
    colors.isDark
        ? Checker(light: toColor(ColorBytes(red: 0x68, green: 0x68, blue: 0x6F)), dark: toColor(ColorBytes(red: 0x41, green: 0x41, blue: 0x48)))
        : Checker(light: toColor(ColorBytes(red: 0xEE, green: 0xEE, blue: 0xEE)), dark: toColor(ColorBytes(red: 0xAA, green: 0xAA, blue: 0xAA)))
}

/// --checkerboard within `area`: a conic gradient of `tile` squares, dark at the top left and the bottom right of each.
private func checkerboard(_ context: GraphicsContext, in area: Path, _ size: CGSize, _ tile: CGFloat, _ checker: Checker) {
    var context = context
    context.clip(to: area)
    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(checker.light))
    let half = tile / 2
    var dark = Path()
    var y: CGFloat = 0
    var row = 0
    while y < size.height {
        var x: CGFloat = 0
        var column = 0
        while x < size.width {
            if (row + column) % 2 == 0 { dark.addRect(CGRect(x: x, y: y, width: min(half, size.width - x), height: min(half, size.height - y))) }
            x += half
            column += 1
        }
        y += half
        row += 1
    }
    context.fill(dark, with: .color(checker.dark))
}

private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
}

private func hexColor(_ hex: String) -> Color { ColorPickerModel.parseHex(hex).map(toColor) ?? .clear }

private func toColor(_ color: ColorBytes) -> Color {
    Color(.sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, opacity: Double(color.alpha) / 255)
}

private func hslColor(_ hue: Double, _ saturation: Double, _ lightness: Double) -> Color {
    let rgb = ColorPickerModel.hslToRgb(hue, saturation, lightness)
    return toColor(ColorBytes(red: rgb[0], green: rgb[1], blue: rgb[2]))
}

/// An icon of the page from its SVG paths, on a `viewport` grid.
private struct PageIcon: Sendable {
    struct Part: Sendable {
        let path: Path
        /// The colour the path is filled with, or its line is drawn in; nil for the tint.
        var color: Color?
        /// The line's width; nil fills the path.
        var stroke: CGFloat?
    }

    let viewport: CGFloat
    let parts: [Part]
}

private struct PageIconView: View {
    let icon: PageIcon
    let tint: Color?

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / icon.viewport, y: size.height / icon.viewport)
            for part in icon.parts {
                let shading = GraphicsContext.Shading.color(part.color ?? tint ?? .black)
                if let width = part.stroke {
                    context.stroke(part.path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                } else {
                    context.fill(part.path, with: shading)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension Path {
    /// The SVG command l: a line to a point from the current one.
    fileprivate mutating func l(_ dx: CGFloat, _ dy: CGFloat) {
        let at = currentPoint ?? .zero
        addLine(to: CGPoint(x: at.x + dx, y: at.y + dy))
    }

    /// The SVG command c: a curve by points from the current one.
    fileprivate mutating func c(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
        let at = currentPoint ?? .zero
        addCurve(
            to: CGPoint(x: at.x + dx, y: at.y + dy),
            control1: CGPoint(x: at.x + x1, y: at.y + y1),
            control2: CGPoint(x: at.x + x2, y: at.y + y2)
        )
    }
}

/// index.html's paletteToggle icon.
private let paletteIcon = PageIcon(viewport: 16, parts: [
    PageIcon.Part(path: Path { path in
        path.addRoundedRect(in: CGRect(x: 0.5, y: 1.5, width: 15, height: 13), cornerSize: CGSize(width: 2, height: 2), style: .circular)
        path.move(to: CGPoint(x: 4.5, y: 1.5))
        path.l(0, 13)
    }, stroke: 1),
])

/// index.html's eyedropperBtn icon.
private let eyedropperIcon = PageIcon(viewport: 16, parts: [
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 7.5, y: 2.5))
        path.addLine(to: CGPoint(x: 13.5, y: 8.5))
        path.move(to: CGPoint(x: 3.5, y: 9.5))
        path.addLine(to: CGPoint(x: 9.5, y: 9.5))
    }, stroke: 1),
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 10.5, y: 3.5))
        path.l(-1, 0)
        path.l(-7, 7)
        path.l(-0.72, 2.86)
        path.c(-0.13, 0.52, 0.34, 0.98, 0.85, 0.85)
        path.l(2.86, -0.72)
        path.l(7, -7)
        path.l(0, -1)
    }, stroke: 1),
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 10.5, y: 3.5))
        path.c(0, -1.1, 0.9, -2, 2, -2)
        path.c(1.1, 0, 2, 0.9, 2, 2)
        path.c(0, 1.1, -0.9, 2, -2, 2)
    }, stroke: 1.1),
])

/// gradientAdd and gradientRemove.
private let plusIcon = PageIcon(viewport: 10, parts: [
    PageIcon.Part(path: Path { path in
        path.addRect(CGRect(x: 0, y: 4, width: 10, height: 2))
        path.addRect(CGRect(x: 4, y: 0, width: 2, height: 10))
    }),
])
private let minusIcon = PageIcon(viewport: 10, parts: [PageIcon.Part(path: Path(CGRect(x: 0, y: 4, width: 10, height: 2)))])

/// The disc under the previews' icons.
private let badgeDisc = Path(ellipseIn: CGRect(x: 0, y: 0, width: 23, height: 23))

/// originalPreview's revert icon.
private let revertIcon = PageIcon(viewport: 24, parts: [
    PageIcon.Part(path: badgeDisc, color: toColor(ColorBytes(red: 0xFF, green: 0x6F, blue: 0x00))),
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 5.5, y: 5.5))
        path.l(0, 4)
        path.l(4, 0)
    }, color: .white, stroke: 1),
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 5.84, y: 9.5))
        path.c(0.82, -2.33, 3.05, -4, 5.66, -4)
        path.c(3.31, 0, 6, 2.69, 6, 6)
        path.c(0, 3.31, -2.69, 6, -6, 6)
        path.c(-2.95, 0, -5.41, -2.13, -5.91, -4.94)
    }, color: .white, stroke: 1),
])

/// colorPreview's star, which saves the colour.
private let starIcon = PageIcon(viewport: 24, parts: [
    PageIcon.Part(path: badgeDisc, color: toColor(ColorBytes(red: 0x00, green: 0x96, blue: 0x88))),
    PageIcon.Part(path: Path { path in
        path.move(to: CGPoint(x: 11.85, y: 5.11))
        path.l(1.43, 4.39)
        path.l(4.61, 0)
        path.c(0.35, 0, 0.5, 0.45, 0.22, 0.66)
        path.l(-3.73, 2.71)
        path.l(1.43, 4.39)
        path.c(0.11, 0.34, -0.28, 0.62, -0.56, 0.41)
        path.l(-3.73, -2.71)
        path.l(-3.73, 2.71)
        path.c(-0.29, 0.21, -0.67, -0.07, -0.56, -0.41)
        path.l(1.43, -4.39)
        path.l(-3.73, -2.71)
        path.c(-0.29, -0.21, -0.14, -0.66, 0.22, -0.66)
        path.l(4.61, 0)
        path.l(1.43, -4.39)
        path.c(0.11, -0.34, 0.59, -0.34, 0.7, 0)
        path.closeSubpath()
    }, color: .white, stroke: 1),
])

// The editors' ids, with the labels and the largest values of the HSL and RGB ones.
private let hexField = "hex"
private let opacityField = "opacity"
private let hslFields = [("h", "H", 360), ("s", "S", 100), ("l", "L", 100)]
private let rgbFields = [("r", "R"), ("g", "G"), ("b", "B")]
private let saturationSlider = "saturation_slider"
private let opacitySlider = "opacity_slider"

// The messages of an invalid editor (msgids).
private let hexMessage = "Enter a complete hexadecimal color"
private let invalidInput = "Invalid input"

// --preview-size and the favorites' grid of 8 × 2 (saved-grid).
private let previewSize: CGFloat = 52
private let favoriteColumns = 8

// The dialog's width on a large window: the picker, and the palette sidebar beside it.
private let narrowWidth: CGFloat = 420
private let sidebarWidth: CGFloat = 220
private let wideWidth = narrowWidth + sidebarWidth + 12
