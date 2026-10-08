// Port of :feature:setup SetupPages.kt of the Android version.

import CoreModel
import Foundation

// The logic of OrcaSlicer's Setup Wizard pages, which the desktop app runs as
// web pages: resources/web/guide/21 (printers) and 22 (filaments).

/// A vendor's printer models as the printer page lists them.
struct PrinterVendor: Hashable, Sendable {
    var vendor: String
    var models: [SetupPrinterModel]

    init(vendor: String, models: [SetupPrinterModel]) {
        self.vendor = vendor
        self.models = models
    }
}

enum PrinterPage {
    private static let custom = "Custom"

    /// Java's Collator.getInstance(Locale.ROOT): ICU's root collation, which
    /// Android's Collator is. en_US_POSIX, Locale.ROOT elsewhere in the port,
    /// collates in ASCII order, every capital before "a".
    private static let collation = Locale(identifier: "root")

    /// HandleModelList(): the models by vendor, Custom printers first.
    static func sorted(_ models: [SetupPrinterModel]) -> [SetupPrinterModel] {
        let byVendor = models.stableSorted { a, b in a.vendor.compare(b.vendor, locale: collation) == .orderedAscending }
        return byVendor.filter { $0.vendor == custom } + byVendor.filter { $0.vendor != custom }
    }

    /// The models a previous setup installed: HandleModelList() chooses those with selected nozzles.
    static func installed(_ models: [SetupPrinterModel]) -> Set<String> {
        Set(models.filter { !$0.installedNozzles.isEmpty }.map(\.id))
    }

    /// FilterModelList(): the vendors' models that contain every word of [keyword] in their name or vendor.
    static func vendors(_ sorted: [SetupPrinterModel], _ keyword: String) -> [PrinterVendor] {
        // Java's \s, which is ASCII only.
        let words = keyword.lowercased().split(separator: /\s+/.asciiOnlyWhitespace()).map(String.init).filter { !$0.isEmpty }
        let listed = sorted.filter { model in
            let search = "\(model.name) \(model.vendor)".lowercased()
            return words.allSatisfy { search.contains($0) }
        }
        return LinkedHashMap(grouping: listed, by: \.vendor).map { vendor, models in PrinterVendor(vendor: vendor, models: models) }
    }

    /// CreateVendorBlock(): the vendor's banner.
    static func vendorTitle(_ vendor: String) -> String {
        switch vendor {
        case "BBL": "Bambu Lab"
        case custom: "Custom Printer"
        case "Other": "Orca colosseum"
        default: vendor
        }
    }

    /// CreatePrinterBlock(): the model's name without its vendor.
    static func modelTitle(_ model: SetupPrinterModel) -> String {
        let vendorName = switch model.vendor {
        case "BBL": "Bambu Lab"
        case custom: "Generic Printer"
        default: model.vendor
        }
        let name = model.name
        let title = if model.vendor == custom {
            name.components(separatedBy: " ").getOrNull(1) ?? name
        } else if name.lowercased().hasPrefix(vendorName.lowercased()) {
            name.substring(vendorName.utf16.count)
        } else if model.vendor == "MagicMaker" && name.hasPrefix("MM") {
            name.substring("MM".utf16.count)
        } else if model.vendor == "OrcaArena" && name.hasPrefix("Orca Arena") {
            name.substring("Orca Arena".utf16.count)
        } else if model.vendor == "RolohaunDesign" && name.hasPrefix("Rolohaun") {
            name.substring("Rolohaun".utf16.count)
        } else {
            name
        }
        return title.trim().ifEmpty(name)
    }

    /// ChooseVendor(): a vendor's check box selects the listed models of the
    /// vendor unless all of them are selected, which it clears.
    static func toggleVendor(_ chosen: Set<String>, _ listed: [SetupPrinterModel]) -> Set<String> {
        let ids = listed.map(\.id)
        return !ids.isEmpty && !chosen.isSuperset(of: ids) ? chosen.union(ids) : chosen.subtracting(ids)
    }
}

/// A line of the filament page: the presets of one vendor and type that share a name before "@".
struct FilamentLine: Hashable, Sendable {
    /// The name before "@".
    var name: String
    var vendor: String
    var type: String
    /// The presets the line installs, in the order they came.
    var presets: [String]
    /// Indices of the printer models the line is for; null for every printer.
    var models: Set<Int>?

    init(name: String, vendor: String, type: String, presets: [String], models: Set<Int>?) {
        self.name = name
        self.vendor = vendor
        self.type = type
        self.presets = presets
        self.models = models
    }
}

/// Which lines the filament page's filter bar keeps.
enum FilamentFilter: Hashable, Sendable, CaseIterable {
    case all, checked, unchecked
}

enum FilamentPage {
    private static let typePriority = ["pla", "abs", "pet", "tpu", "pc"]
    private static let generic = "generic"

    /// GetFilamentShortname()
    static func shortName(_ preset: String) -> String {
        preset.substringBefore("@").trim()
    }

    /// SortUI(): generic filaments first; presets of the same vendor, type, and
    /// name before "@" share a line, which is for every printer when one of them is.
    static func lines(_ filaments: [SetupFilament]) -> [FilamentLine] {
        let ordered = filaments.filter { $0.vendor.lowercased() == generic } + filaments.filter { $0.vendor.lowercased() != generic }
        var lines = LinkedHashMap<Triple<String, String, String>, FilamentLine>()
        for filament in ordered {
            let key = Triple(filament.vendor, filament.type, shortName(filament.name))
            let models: Set<Int>? = filament.models.isEmpty ? nil : Set(filament.models)
            lines[key] = lines[key].map { line in
                var line = line
                line.presets = line.presets + [filament.name]
                line.models = if let lineModels = line.models, let models { lineModels.union(models) } else { nil }
                return line
            } ?? FilamentLine(name: key.third, vendor: filament.vendor, type: filament.type, presets: [filament.name], models: models)
        }
        return Array(lines.values)
    }

    /// SortUI(): a line starts checked when one of its presets is selected.
    static func checked(_ filaments: [SetupFilament], _ lines: [FilamentLine]) -> Set<Int> {
        let selected = Set(filaments.filter(\.selected).map(\.name))
        return Set(lines.indices.filter { index in lines[index].presets.contains(where: selected.contains) })
    }

    /// The filament types in the page's order: PLA, ABS, PET, TPU, and PC first.
    static func types(_ lines: [FilamentLine]) -> [String] {
        lines.map(\.type).distinctByLowercase().stableSorted { type in
            typePriority.firstIndex(of: type.lowercased()) ?? typePriority.count
        }
    }

    /// The vendors in the page's order: Generic first.
    static func vendors(_ lines: [FilamentLine]) -> [String] {
        lines.map(\.vendor).distinctByLowercase().stableSorted { $0.lowercased() == generic ? 0 : 1 }
    }

    /// SortFilament(): a line of a checked type and vendor, for a checked printer or for every printer.
    static func shown(_ line: FilamentLine, machines: Set<Int>, types: Set<String>, vendors: Set<String>) -> Bool {
        Set(types.map { $0.lowercased() }).contains(line.type.lowercased()) &&
            Set(vendors.map { $0.lowercased() }).contains(line.vendor.lowercased()) &&
            (line.models?.contains(where: machines.contains) ?? true)
    }

    /// The filter bar: names that contain the search text, or the checked or unchecked lines.
    static func kept(_ line: FilamentLine, checked: Bool, search: String, filter: FilamentFilter) -> Bool {
        switch filter {
        case .checked: checked
        case .unchecked: !checked
        case .all: search.isBlank || line.name.lowercased().contains(search.trim().lowercased())
        }
    }

    /// ChooseDefaultFilament(): only the lines whose names before the first "@"
    /// of their presets name a default material of the page's printers.
    static func defaults(_ lines: [FilamentLine], _ models: [SetupPrinterModel]) -> Set<Int> {
        let materials = Set(models.flatMap(\.defaultMaterials))
        return Set(lines.indices.filter { index in
            let presets = lines[index].presets.joined(separator: ";") + ";"
            return presets.substringBefore("@").trim().components(separatedBy: ";").contains { !$0.isEmpty && materials.contains($0) }
        })
    }

    /// ResponseFilamentResult(): every preset of the checked lines.
    static func presets(_ lines: [FilamentLine], _ checked: Set<Int>) -> [String] {
        checked.sorted().flatMap { lines[$0].presets.map { $0.trim() }.filter { !$0.isEmpty } }
    }
}

/// Kotlin's Triple, the key of the filament page's lines.
private struct Triple<A: Hashable, B: Hashable, C: Hashable>: Hashable {
    let first: A
    let second: B
    let third: C

    init(_ first: A, _ second: B, _ third: C) {
        self.first = first
        self.second = second
        self.third = third
    }
}

extension [String] {
    /// Kotlin's distinctBy(String::lowercase): the first of the strings alike but for their case.
    fileprivate func distinctByLowercase() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0.lowercased()).inserted }
    }
}

extension String {
    /// Kotlin's substringBefore(delimiter): the text before the first
    /// `delimiter`, or the whole text without one, cut at Kotlin's UTF-16 index.
    fileprivate func substringBefore(_ delimiter: String) -> String {
        let index = indexOf(delimiter)
        return index < 0 ? self : substring(0, index)
    }
}
