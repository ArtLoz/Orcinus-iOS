import SwiftUI

/// The Android version's component previews (ComponentPreviews.kt) with the same
/// texts, light and dark, for the app's gallery screen and Xcode's previews:
/// the pairs of screenshots compare them with the Android previews. Each
/// preview has the width of its Android preview; the gallery opens scrolled to
/// `section`, so that a screenshot shows it.
public struct OrcaComponentPreviews: View {
    /// A preview of ComponentPreviews.kt, by the name the app's launch argument gives it.
    public enum Section: String, CaseIterable, Hashable, Sendable {
        case chromeAndButtons = "chrome"
        case sidebar
        case canvas
        case sliders
        case legendSheet = "legend"
    }

    private let dark: Bool
    private let section: Section?

    public init(dark: Bool, section: Section? = nil) {
        self.dark = dark
        self.section = section
    }

    public var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ChromeAndButtonsPreview()
                        .frame(width: 420)
                        .id(Section.chromeAndButtons)
                    SidebarPreview()
                        .frame(width: 360)
                        .id(Section.sidebar)
                    CanvasPreview()
                        .frame(width: 420)
                        .id(Section.canvas)
                    SlidersPreview()
                        .frame(width: 420)
                        .id(Section.sliders)
                    LegendSheetPreview()
                        .frame(width: 420)
                        .id(Section.legendSheet)
                }
            }
            .onAppear {
                if let section { scroll.scrollTo(section, anchor: .top) }
            }
        }
        .orcinusTheme(darkTheme: dark)
        // The window behind the previews in the same appearance.
        .preferredColorScheme(dark ? .dark : .light)
    }
}

private struct ChromeAndButtonsPreview: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrcaTabBar(
                tabs: [OrcaTab("Подготовка", icon: .tab3dActive), OrcaTab("Просмотр нарезки", icon: .tabPreviewActive)],
                selectedIndex: 0,
                onSelect: { _ in }
            ) {
                OrcaButton("Нарезать", onClick: {})
            }
            HStack(spacing: 8) {
                OrcaButton("Нарезать", onClick: {})
                OrcaButton("Отмена", onClick: {}, style: .regular)
                OrcaButton("Удалить", onClick: {}, style: .alert, size: .compact)
                OrcaIconButton(.cog, contentDescription: "", onClick: {})
            }
            .padding(12)
            HStack(spacing: 8) {
                OrcaButton("Выбор", onClick: {}, style: .regular, size: .choice)
                OrcaOutlinedButton("0.20mm Standard", onClick: {})
                OrcaButton("Недоступно", onClick: {}, enabled: false)
            }
            .padding(12)
        }
        .background(theme.colors.window)
    }
}

private struct SidebarPreview: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            OrcaSidebarTitle("Принтер", icon: .printer) {
                OrcaIconButton(.cog, contentDescription: "", onClick: {})
            }
            OrcaSidebarSection { OrcaComboField("Creality K2 Plus 0.4 nozzle", onClick: {}) }
            OrcaSidebarTitle("Материал", icon: .filament)
            OrcaSidebarSection {
                OrcaComboField("Generic PLA", onClick: {}) {
                    OrcaFilamentSlot(1)
                    Color.clear.frame(width: 8)
                }
            }
            OrcaSidebarTitle("Настройки", icon: .process) {
                OrcaSegmentedSwitch(["Общие", "Модели"], selectedIndex: 0, onSelect: { _ in })
            }
            OrcaUnderlineTabs(["Вид", "Прочность", "Поддержки", "Прочее"], selectedIndex: 0, onSelect: { _ in })
            OrcaParameterGroupHeader("Высота слоя", icon: .paramLayerHeight)
            OrcaParameterRow("Высота слоя") { OrcaTextField("0.2", onValueChange: { _ in }, unit: "мм") }
            OrcaParameterRow("Только один периметр сверху") { OrcaCheckBox(checked: true, onCheckedChange: { _ in }) }
            OrcaParameterRow("Точные стенки") { OrcaCheckBox(checked: false, onCheckedChange: { _ in }) }
            OrcaParameterRow("Поддержки") { OrcaSwitch(checked: true, onCheckedChange: { _ in }) }
        }
        .background(theme.colors.window)
    }
}

private struct CanvasPreview: View {
    var body: some View {
        OrcaCanvas {
            OrcaCanvasToolbar {
                OrcaCanvasTool(.toolbarOpen, contentDescription: "", onClick: {})
                OrcaCanvasTool(.toolbarArrange, contentDescription: "", onClick: {})
                OrcaCanvasTool(.toolbarOrient, contentDescription: "", onClick: {}, enabled: false)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 8) {
                OrcaProgressNotification("Нарезка: 45%", detail: "Generating infill toolpath", progress: 0.45, cancelLabel: "Отмена", onCancel: {})
                OrcaNotification {
                    OrcaNotificationText("Имя модели: A.stl", emphasized: true)
                    OrcaNotificationText("Размер: 28.56 × 33.87 × 12.00 мм")
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            OrcaCanvasRoundButton(.canvasZoom, contentDescription: "", onClick: {})
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: 420)
    }
}

private struct SlidersPreview: View {
    var body: some View {
        OrcaCanvas {
            OrcaLayerRangeSlider(
                layerCount: 100,
                lower: 0,
                higher: 42,
                oneLayer: false,
                onRangeChange: { _, _ in },
                onOneLayerChange: { _ in },
                label: { layer in "\(layer + 1) · 0.20 мм" },
                contentDescription: "",
                stepUpDescription: "",
                stepDownDescription: "",
                oneLayerDescription: ""
            )
            .padding(.top, 12)
            .padding(.trailing, 8)
            .padding(.bottom, 80)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            OrcaMovePlayer(
                moveCount: 144,
                position: 60,
                onPositionChange: { _ in },
                label: "61/144",
                contentDescription: "",
                playDescription: "",
                previousDescription: "",
                nextDescription: ""
            )
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 520)
    }
}

private struct LegendSheetPreview: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            OrcaSheetHandle()
            OrcaSummaryRow([
                OrcaSummaryItem(icon: .monitorItemPrediction, value: "12m11s", caption: "Время печати"),
                OrcaSummaryItem(icon: .filament, value: "1.21 m", caption: "3.64g"),
                OrcaSummaryItem(icon: .paramLayerHeight, value: "100", caption: "Слоёв"),
            ])
            OrcaChoiceChips(["Тип линии", "Сводка", "Материал", "Скорость"], selected: 0, onSelect: { _ in })
                .padding(.top, 16)
            OrcaLegendSection("Тип линии") {
                OrcaLegendItem(
                    color: Color(0xFFFF_E64D),
                    title: "Внутренние периметры",
                    detail: "2m15s · 18.6%",
                    share: 0.186,
                    usage: "0.24m",
                    usageDetail: "0.72g",
                    visible: true,
                    onToggle: {}
                )
                OrcaLegendItem(
                    color: Color(0xFF38_3ED9),
                    title: "Перемещения",
                    detail: "29s · 4.0%",
                    share: 0.04,
                    usage: "4.57m",
                    usageDetail: "786",
                    visible: false,
                    onToggle: {}
                )
            }
            OrcaLegendSection("Скорость (мм/с)") {
                OrcaColorSteps([
                    (Color(0xFFD6_301B), "500"),
                    (Color(0xFFFF_E64D), "255"),
                    (Color(0xFF1F_A84F), "130"),
                    (Color(0xFF0B_2C7A), "10"),
                ])
            }
            OrcaLegendSection("Общая оценка") {
                OrcaLegendValue("Общий расход:", value: "1.21 m · 3.64g")
                OrcaLegendValue("Общее время печати:", value: "12m11s", emphasized: true)
            }
        }
        .frame(maxWidth: .infinity)
        .background(theme.colors.window)
    }
}

#Preview("Light") { OrcaComponentPreviews(dark: false) }
#Preview("Dark") { OrcaComponentPreviews(dark: true) }
