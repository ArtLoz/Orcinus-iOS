// Port of :feature:setup SetupPagesTest.kt of the Android version.

import CoreModel
import Testing
@testable import FeatureSetup

@Suite struct SetupPagesTests {
    @Test func thePrinterPageListsCustomPrintersFirstThenVendorsInAlphabeticalOrder() {
        let sorted = PrinterPage.sorted([model("Voron", "Voron 2.4"), model("Custom", "MyKlipper"), model("BBL", "Bambu Lab X1"), model("anycubic", "Kobra")])

        #expect(sorted.map(\.vendor) == ["Custom", "anycubic", "BBL", "Voron"])
    }

    @Test func aSearchKeepsTheModelsThatContainEveryWordInTheirNameOrVendor() throws {
        let models = [model("Creality", "Creality K2 Plus"), model("Creality", "Creality K1C"), model("Voron", "Voron 2.4 350")]

        let vendors = PrinterPage.vendors(models, "  creality  PLUS ")

        #expect(vendors.map(\.vendor) == ["Creality"])
        #expect(try #require(vendors.single).models.map(\.id) == ["Creality K2 Plus"])
        #expect(try #require(PrinterPage.vendors(models, "creality").single).models.count == 2)
    }

    @Test func modelTitlesDropTheVendorAsThePrinterPageShowsThem() {
        #expect(PrinterPage.modelTitle(model("Creality", "Creality K2 Plus")) == "K2 Plus")
        #expect(PrinterPage.modelTitle(model("BBL", "Bambu Lab X1 Carbon")) == "X1 Carbon")
        #expect(PrinterPage.modelTitle(model("Custom", "Generic Klipper Printer")) == "Klipper")
        #expect(PrinterPage.vendorTitle("Custom") == "Custom Printer")
    }

    @Test func aVendorsCheckBoxChoosesItsListedModelsUnlessAllAreChosen() {
        let listed = [model("Creality", "A"), model("Creality", "B")]

        let some = PrinterPage.toggleVendor(["A", "Other"], listed)
        let none = PrinterPage.toggleVendor(some, listed)

        #expect(some == ["A", "B", "Other"])
        #expect(none == ["Other"])
    }

    @Test func presetsOfAVendorAndTypeWithTheSameNameBeforeTheAtSignShareALineGenericOnesFirst() {
        let filaments = [
            filament("Creality PLA @K2-all", "Creality", "PLA", models: [0]),
            filament("Generic PLA @K2 Plus-all", "Generic", "PLA", models: [0]),
            filament("Generic PLA @System", "Generic", "PLA"),
            filament("Generic PETG @K2 Plus-all", "Generic", "PETG", models: [1]),
        ]

        let lines = FilamentPage.lines(filaments)

        #expect(lines.map(\.name) == ["Generic PLA", "Generic PETG", "Creality PLA"])
        #expect(lines[0].presets == ["Generic PLA @K2 Plus-all", "Generic PLA @System"])
        // One preset for every printer makes the line for every printer.
        #expect(lines[0].models == nil)
        #expect(lines[1].models == [1])
    }

    @Test func filtersShowLinesOfACheckedTypeAndVendorForACheckedPrinter() {
        let line = FilamentLine(name: "Generic PETG", vendor: "Generic", type: "PETG", presets: ["Generic PETG @K2 Plus-all"], models: [1])
        var everyPrinter = line
        everyPrinter.models = nil

        #expect(FilamentPage.shown(line, machines: [1], types: ["PETG"], vendors: ["Generic"]))
        #expect(!FilamentPage.shown(line, machines: [0], types: ["PETG"], vendors: ["Generic"]))
        #expect(!FilamentPage.shown(line, machines: [1], types: ["PLA"], vendors: ["Generic"]))
        #expect(FilamentPage.shown(everyPrinter, machines: [], types: ["petg"], vendors: ["generic"]))
    }

    @Test func typesComeInThePagesPriorityOrderAndGenericLeadsTheVendors() {
        let lines = [
            FilamentLine(name: "A", vendor: "Polymaker", type: "TPU", presets: [], models: nil),
            FilamentLine(name: "B", vendor: "Generic", type: "PETG", presets: [], models: nil),
            FilamentLine(name: "C", vendor: "Elegoo", type: "PLA", presets: [], models: nil),
            FilamentLine(name: "D", vendor: "Generic", type: "ASA", presets: [], models: nil),
        ]

        #expect(FilamentPage.types(lines) == ["PLA", "TPU", "PETG", "ASA"])
        #expect(FilamentPage.vendors(lines) == ["Generic", "Polymaker", "Elegoo"])
    }

    @Test func aLineStartsCheckedWhenOneOfItsPresetsIsSelectedAndFinishingInstallsAllItsPresets() {
        let filaments = [
            filament("Generic PLA @K2 Plus-all", "Generic", "PLA", selected: false),
            filament("Generic PLA @System", "Generic", "PLA", selected: true),
            filament("Generic ABS @System", "Generic", "ABS", selected: false),
        ]
        let lines = FilamentPage.lines(filaments)

        let checked = FilamentPage.checked(filaments, lines)

        #expect(checked == [0])
        #expect(FilamentPage.presets(lines, checked) == ["Generic PLA @K2 Plus-all", "Generic PLA @System"])
    }

    @Test func defaultFilamentsAreTheLinesWhoseNamesBeforeTheFirstAtSignAreDefaultMaterials() {
        let lines = [
            FilamentLine(name: "Anker Generic PLA", vendor: "Anker", type: "PLA", presets: ["Anker Generic PLA"], models: nil),
            FilamentLine(name: "Creality Generic PLA", vendor: "Creality", type: "PLA", presets: ["Creality Generic PLA @K2-all"], models: nil),
            FilamentLine(name: "Generic ABS", vendor: "Generic", type: "ABS", presets: ["Generic ABS"], models: nil),
        ]
        let models = [
            model("Anker", "Anker M5", materials: ["Anker Generic PLA", "Anker Generic PETG"]),
            model("Creality", "Creality K2 Plus", materials: ["Creality Generic PLA @K2-all"]),
        ]

        // A default material named with its printer never matches a name before "@", as on the desktop page.
        #expect(FilamentPage.defaults(lines, models) == [0])
    }

    @Test func theFilterBarKeepsNamesWithTheSearchTextOrTheCheckedOrUncheckedLines() {
        let line = FilamentLine(name: "Generic PLA Silk", vendor: "Generic", type: "PLA", presets: [], models: nil)

        #expect(FilamentPage.kept(line, checked: false, search: " silk", filter: .all))
        #expect(!FilamentPage.kept(line, checked: false, search: "petg", filter: .all))
        #expect(FilamentPage.kept(line, checked: true, search: "", filter: .checked))
        #expect(!FilamentPage.kept(line, checked: true, search: "", filter: .unchecked))
    }

    private func model(_ vendor: String, _ id: String, materials: [String] = []) -> SetupPrinterModel {
        SetupPrinterModel(
            vendor: vendor,
            id: id,
            name: id,
            nozzleDiameters: ["0.4"],
            defaultMaterials: materials,
            cover: "/covers/\(id).png",
            installedNozzles: []
        )
    }

    private func filament(_ name: String, _ vendor: String, _ type: String, models: [Int] = [], selected: Bool = false) -> SetupFilament {
        SetupFilament(name: name, vendor: vendor, type: type, models: models, selected: selected)
    }
}

extension Array {
    /// Kotlin's single(): the one element, nil (where Kotlin throws) for none or more.
    fileprivate var single: Element? { count == 1 ? first : nil }
}
