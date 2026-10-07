// Port of :core:model FlashforgeSend.kt of the Android version.

import Foundation

/// FlashforgePrintHostSendDialog's rules for feeding the filaments of a print
/// from the slots of a Flashforge material station (IFS).
public enum FlashforgeSend {
    /// normalize_material(): the kind of a material as the station compares it —
    /// upper case, letters and digits only, and the families the printer tells
    /// apart (silk, carbon PLA and PETG, PLA, ABS with ASA, PETG, flexible).
    public static func normalizeMaterial(material: String) -> String {
        let normalized = String(material.uppercased().unicodeScalars.filter { ("A"..."Z").contains($0) || ("0"..."9").contains($0) })
        if normalized.isEmpty { return "" }
        if normalized.contains("SILK") { return "SILK" }
        if normalized.contains("PLA") && normalized.contains("CF") { return "PLACF" }
        if normalized.contains("PETG") && normalized.contains("CF") { return "PETGCF" }
        if normalized.contains("PLA") { return "PLA" }
        if normalized.contains("ABS") || normalized.contains("ASA") { return "ABS" }
        if normalized.contains("PETG") { return "PETG" }
        if normalized.contains("TPU") || normalized.contains("TPE") || normalized.contains("FLEX") { return "TPU" }
        return normalized
    }

    /// slot_matches_filament(): a loaded slot of the filament's own kind.
    public static func slotMatches(slot: FlashforgeMaterialSlot, filamentType: String) -> Bool {
        if !slot.hasFilament { return false }
        let project = normalizeMaterial(material: filamentType)
        let loaded = normalizeMaterial(material: slot.materialName)
        return !project.isEmpty && !loaded.isEmpty && project == loaded
    }

    /// auto_assign_mappings(): every filament gets the loaded slot of its kind
    /// whose colour is nearest to its own, or none.
    public static func autoAssign(filaments: [SentFilament], slots: [FlashforgeMaterialSlot]) -> [Int?] {
        filaments.map { filament in
            let color = rgb(color: filament.color)
            return slots.filter { $0.hasFilament && slotMatches(slot: $0, filamentType: filament.type) }
                .min(by: { distance(first: color, second: rgb(color: $0.materialColor)) < distance(first: color, second: rgb(color: $1.materialColor)) })
                .map(\.slotId)
        }
    }

    /// validate_before_close(): why the print cannot go as chosen, as
    /// OrcaSlicer's msgid, or null when it can.
    public static func validate(
        useMaterialStation: Bool,
        filaments: [SentFilament],
        assigned: [Int?],
        slots: [FlashforgeMaterialSlot]
    ) -> String? {
        if !useMaterialStation && filaments.count > 1 {
            return "This plate uses multiple materials. Enable IFS and assign each tool to a printer slot."
        }
        if !useMaterialStation { return nil }
        for (index, filament) in filaments.enumerated() {
            guard let slotId = index < assigned.count ? assigned[index] : nil else {
                return "Each project material must be assigned to an IFS slot before printing."
            }
            guard let slot = slots.first(where: { $0.slotId == slotId }), slot.hasFilament else {
                return "Each project material must be assigned to a loaded IFS slot before printing."
            }
            if !slotMatches(slot: slot, filamentType: filament.type) {
                return "Each project material must match the material loaded in the selected IFS slot."
            }
        }
        return nil
    }

    /// extendedInfo(): the mapping of every filament that has a slot.
    public static func mappings(filaments: [SentFilament], assigned: [Int?], slots: [FlashforgeMaterialSlot]) -> [FlashforgeMapping] {
        filaments.enumerated().compactMap { index, filament -> FlashforgeMapping? in
            guard let slot = (index < assigned.count ? assigned[index] : nil).flatMap({ id in slots.first(where: { $0.slotId == id }) }) else {
                return nil
            }
            return FlashforgeMapping(
                toolId: filament.tool,
                slotId: slot.slotId,
                materialName: slot.materialName,
                toolMaterialColor: filament.color,
                slotMaterialColor: slot.materialColor
            )
        }
    }

    /// to_wx_colour(): "#RRGGBB", "RRGGBB", "0xRRGGBB" or with an alpha after
    /// it; grey #999999 for anything else.
    public static func rgb(color: String) -> Int {
        var text = color.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("0x") { text = String(text.dropFirst(2)) }
        if text.hasPrefix("#") { text = String(text.dropFirst()) }
        if text.count == 8 || text.count == 6, let value = Int(text.prefix(6), radix: 16) { return value }
        return 0x999999
    }

    /// color_distance_sq()
    private static func distance(first: Int, second: Int) -> Int64 {
        let dr = ((first >> 16) & 0xff) - ((second >> 16) & 0xff)
        let dg = ((first >> 8) & 0xff) - ((second >> 8) & 0xff)
        let db = (first & 0xff) - (second & 0xff)
        return Int64(dr) * Int64(dr) + Int64(dg) * Int64(dg) + Int64(db) * Int64(db)
    }
}

/// A filament of the plate as the send dialogs take it: its colour and type,
/// its index (the G-code's tool), and whether the slice prints with it
/// (FilamentInfo of the slice).
public struct SentFilament: Hashable, Sendable {
    public var color: String
    public var type: String
    public var tool: Int
    public var used: Bool

    public init(color: String, type: String, tool: Int = 0, used: Bool = true) {
        self.color = color
        self.type = type
        self.tool = tool
        self.used = used
    }
}
