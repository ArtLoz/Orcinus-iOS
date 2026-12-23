// Port of :core:ui settings/FlashforgeSendPage.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// FlashforgePrintHostSendDialog, for a Flashforge printer on its local API:
/// the printer's material station is read first (Plater::send_gcode_legacy()
/// gives up with "Unable to log in" when it cannot be), then the dialog's three
/// switches — level the bed, record a time-lapse, print from the station (IFS),
/// on when the printer has one — a fourth on a Creator 5 that calibrates the
/// flow first, off by default, and, with the station, the slot every filament
/// of the slice is fed from, the loaded slot of its kind nearest in colour
/// first. The desktop's slot picker offers only loaded slots of the filament's
/// kind; so does the list here. The choices are checked as the dialog checks
/// them before it closes.
struct FlashforgeSendPage: View {
    let printer: PhysicalPrinter
    let filaments: [SentFilament]
    let loadSlots: @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome
    let onBack: () -> Void
    let onSend: (FlashforgeOptions) -> Void
    /// The switches OrcaSlicer.conf keeps in "recent" (CONFIG_KEY_*).
    let loadRecent: @MainActor ([String]) async -> LinkedHashMap<String, String>
    let keepRecent: (LinkedHashMap<String, String>) -> Void
    // remember(printer): what the printer's station holds, read again for another printer.
    @State private var outcome: FlashforgeSlotsOutcome?
    @State private var leveling = false
    @State private var timeLapse = false
    @State private var useStation = false
    // m_flow_calibration{false}: off whenever the dialog opens.
    @State private var flowCalibration = false
    @State private var assigned: [Int?] = []
    @State private var problem: String?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        printer: PhysicalPrinter,
        filaments: [SentFilament],
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome,
        onBack: @escaping () -> Void,
        onSend: @escaping (FlashforgeOptions) -> Void,
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void = { _ in }
    ) {
        self.printer = printer
        self.filaments = filaments
        self.loadSlots = loadSlots
        self.onBack = onBack
        self.onSend = onSend
        self.loadRecent = loadRecent
        self.keepRecent = keepRecent
    }

    var body: some View {
        let colors = theme.colors
        // FilamentInfo of the slice: the filaments it prints with.
        let used = filaments.filter(\.used)
        VStack(alignment: .leading, spacing: 0) {
            switch outcome {
            case nil:
                HStack(alignment: .center, spacing: 0) {
                    ProgressView()
                        .tint(colors.accent)
                        .frame(width: 20, height: 20)
                    Text(catalog.translate("Loading IFS slots from printer..."))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .padding(.leading, 8)
                }
                .padding(.vertical, 8)
            case .failure(let answer)?:
                Text(answer.message.ifEmpty(catalog.translate("Unable to log in to the Flashforge printer.")))
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.vertical, 8)
                OrcaButton(catalog.translate("Cancel"), onClick: onBack, style: .regular)
                    .orcaButtonFillsWidth()
                    .padding(.vertical, 12)
            case .success(let answer)?:
                let slots = answer.slots
                Option(label: catalog.translate("Leveling before print"), checked: leveling) { leveling = $0 }
                Option(label: catalog.translate("Time-lapse"), checked: timeLapse) { timeLapse = $0 }
                Option(label: catalog.translate("Enable IFS"), checked: useStation, enabled: answer.supportsMaterialStation) { useStation = $0 }
                // init(): a Creator 5 or Creator 5 Pro, by the printer preset's printer_model, also calibrates the flow.
                let calibratesFlow = FlashforgeOptions.flowCalibrationModels.contains(printer.printerModel)
                if calibratesFlow {
                    Option(label: catalog.translate("Flow calibration"), checked: flowCalibration) { flowCalibration = $0 }
                }
                Text(
                    answer.supportsMaterialStation
                        ? catalog.format(
                            OrcaText(
                                msgid: "Detected %d IFS slot on printer.",
                                args: [String(slots.count)],
                                msgidPlural: "Detected %d IFS slots on printer.",
                                count: Int64(slots.count)
                            )
                        )
                        : catalog.translate("This printer does not report a material station.")
                )
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
                .padding(.vertical, 4)
                if useStation && answer.supportsMaterialStation {
                    if used.isEmpty {
                        Text(catalog.translate("Slice the plate first to get project material information."))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body13)
                    }
                    ForEach(used.indices, id: \.self) { index in
                        MappingRow(filament: used[index], slots: slots, selected: assigned.getOrNull(index) ?? nil) { slotId in
                            let previous = assigned
                            assigned = (0..<used.count).map { at in at == index ? slotId : previous.getOrNull(at) ?? nil }
                            problem = nil
                        }
                    }
                    if !used.isEmpty {
                        Text(catalog.translate("Only materials of the same type can be selected."))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .padding(.vertical, 4)
                    }
                }
                if let problem {
                    Text(problem)
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(.vertical, 4)
                }
                let invalidMessage = FlashforgeSend.validate(useMaterialStation: useStation, filaments: used, assigned: assigned, slots: slots)
                    .map { catalog.translate($0) }
                HStack(alignment: .center, spacing: 8) {
                    OrcaButton(catalog.translate("Cancel"), onClick: onBack, style: .regular)
                        .orcaButtonFillsWidth()
                    OrcaButton(catalog.translate("Upload"), onClick: {
                        // validate_before_close()
                        if let invalidMessage {
                            problem = invalidMessage
                        } else {
                            // EndModal(wxID_OK) keeps the switches.
                            keepRecent([
                                FlashforgeOptions.levelingKey: leveling ? "1" : "0",
                                FlashforgeOptions.timelapseKey: timeLapse ? "1" : "0",
                                FlashforgeOptions.ifsKey: useStation ? "1" : "0",
                            ])
                            onSend(
                                FlashforgeOptions(
                                    levelingBeforePrint: leveling,
                                    timeLapseVideo: timeLapse,
                                    useMaterialStation: useStation,
                                    mappings: FlashforgeSend.mappings(filaments: used, assigned: assigned, slots: slots),
                                    flowCalibration: calibratesFlow && flowCalibration
                                )
                            )
                        }
                    })
                    .orcaButtonFillsWidth()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 16)
        .task(id: printer) {
            outcome = nil
            let answer = await loadSlots(printer)
            if Task.isCancelled { return }
            outcome = answer
            if case .success(let found) = answer {
                // init(): the levelling and the time-lapse the last upload chose; IFS is on
                // when the printer supports it, which a stale "0" does not turn off.
                let recent = await loadRecent([FlashforgeOptions.levelingKey, FlashforgeOptions.timelapseKey, FlashforgeOptions.ifsKey])
                if Task.isCancelled { return }
                if let value = recent[FlashforgeOptions.levelingKey], !value.isEmpty { leveling = value == "1" }
                if let value = recent[FlashforgeOptions.timelapseKey], !value.isEmpty { timeLapse = value == "1" }
                useStation = found.supportsMaterialStation
                if found.supportsMaterialStation && (recent[FlashforgeOptions.ifsKey] ?? "").isEmpty {
                    keepRecent([FlashforgeOptions.ifsKey: "1"])
                }
                assigned = FlashforgeSend.autoAssign(filaments: filaments.filter(\.used), slots: found.slots)
            }
        }
    }
}

private struct Option: View {
    let label: String
    let checked: Bool
    var enabled = true
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(enabled ? theme.colors.text : theme.colors.textDisabled)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaSwitch(checked: checked, onCheckedChange: onChange, enabled: enabled)
        }
        .padding(.vertical, 4)
    }
}

/// FlashforgeMaterialMapWidget: a filament of the slice, its colour and kind,
/// and the slot of the station it is fed from, chosen among the loaded slots
/// of its kind (FlashforgeSlotDialog).
private struct MappingRow: View {
    let filament: SentFilament
    let slots: [FlashforgeMaterialSlot]
    let selected: Int?
    let onSelect: (Int) -> Void
    @Environment(\.displayScale) private var displayScale
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let choices = slots.filter { FlashforgeSend.slotMatches(slot: $0, filamentType: filament.type) }
        HStack(alignment: .center, spacing: 0) {
            Swatch(color: filament.color)
            Text("\(filament.tool + 1) (\(filament.type.ifEmpty("?")))")
                .foregroundStyle(colors.text)
                .font(theme.typography.body13)
                .frame(width: 88, alignment: .leading)
                .padding(.leading, 8)
            Text("→")
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .padding(.trailing, 8)
            if choices.isEmpty {
                Text("—")
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let index = choices.firstIndex { $0.slotId == selected } ?? -1
                OrcaComboBox(
                    items: Array(choices.indices),
                    selected: max(index, 0),
                    label: { index < 0 && $0 == 0 ? "—" : slotLabel(choices[$0]) },
                    onSelect: { onSelect(choices[$0].slotId) },
                    leading: {
                        if index >= 0 {
                            Swatch(color: choices[index].materialColor)
                            Spacer().frame(width: 8)
                        }
                    },
                    itemLeading: { swatchImage(choices[$0].materialColor, theme, displayScale) }
                )
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The desktop's slot card: its number and the material loaded in it.
private func slotLabel(_ slot: FlashforgeMaterialSlot) -> String { "\(slot.slotId) - \(slot.materialName.ifEmpty("?"))" }

/// A colour square, as the desktop dialog draws a filament or a slot.
private struct Swatch: View {
    let color: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let rgb = FlashforgeSend.rgb(color: color)
        Rectangle()
            .fill(Color(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255))
            .frame(width: 16, height: 16)
            .overlay(Rectangle().strokeBorder(theme.colors.border, lineWidth: 1))
    }
}

/// Swatch as the picture iOS's menu draws beside an item, at `scale` pixels per point.
@MainActor
private func swatchImage(_ color: String, _ theme: OrcaTheme, _ scale: CGFloat) -> Image {
    let renderer = ImageRenderer(content: Swatch(color: color).environment(\.orcaTheme, theme))
    renderer.scale = scale
    guard let picture = renderer.cgImage else { return Image(systemName: "square.fill") }
    return Image(decorative: picture, scale: scale).renderingMode(.original)
}
