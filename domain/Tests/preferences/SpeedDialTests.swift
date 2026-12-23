// Port of :domain preferences/SpeedDialTest.kt of the Android version.

import CoreModel
@testable import Domain
import Testing

/// The Speed Dial's model, after OrcaSlicer's speeddial.test.js and ActionRegistry's tests.
@Suite struct SpeedDialTests {
    private static func action(
        _ id: String,
        _ title: String,
        source: String = "OrcaSlicer",
        group: String = "",
        mode: SettingsMode = .simple
    ) -> SpeedDialAction { SpeedDialAction(id: id, title: title, source: source, group: group, mode: mode) }

    private let pool = [
        action("c1", "Layer Height", source: "Quality", group: "Quality : Layers"),
        action("s1", "Go to layer (percent)", group: "Commands"),
        action("c2", "Top Surface Layers", source: "Quality", group: "Quality : Layers"),
    ]

    @Test func searchRanksThePreciseMatchFirstAndAnEmptyQueryKeepsThePool() {
        #expect(SpeedDialModel.searchActions(pool, "").actions == pool)
        #expect(SpeedDialModel.searchActions(pool, "zzz").actions.isEmpty)
        #expect(SpeedDialModel.searchActions(pool, "layer").actions.first?.id == "c1")
        #expect(SpeedDialModel.searchActions(pool, "surface").actions.first?.id == "c2")
    }

    @Test func theWordsOfAQueryMayMatchDifferentFieldsAndAPhraseOutranksThem() {
        let settings = [
            Self.action("inner", "Inner wall", source: "Process : Speed : Acceleration"),
            Self.action("speed", "Speed acceleration inner", source: "Process : Other"),
        ]
        let found = SpeedDialModel.searchActions(settings, "speed acceleration inner")
        #expect(found.actions.map(\.id) == ["speed", "inner"])
        #expect(found.matches["inner"]?.ranges[.title] == [0...4])
    }

    @Test func anEnglishAliasFindsATranslatedActionAndAModeKeywordAppendsItsSettings() {
        let localized = [
            SpeedDialAction(id: "a", title: "Висота шару", source: "Процес", titleEn: "Layer height"),
            Self.action("b", "Fuzzy skin", source: "Process", mode: .expert),
        ]
        #expect(SpeedDialModel.searchActions(localized, "layer").actions.map(\.id) == ["a"])
        #expect(SpeedDialModel.searchActions(localized, "висота").actions.map(\.id) == ["a"])
        #expect(SpeedDialModel.searchActions(localized, "expert").actions.map(\.id) == ["b"])
    }

    @Test func anEmptyQueryListsTheRecentsThenTheRestGroupedUnderSortedCategories() {
        let list = SpeedDialModel.commandList(pool, recents: [pool[1]], query: "", other: "Other").actions
        #expect(list.map(\.id) == ["s1", "c1", "c2"])
        let sections = SpeedDialModel.commandSections(list, recentCount: 1, query: "", recent: "Recent", other: "Other")
        #expect(sections == [0: "Recent", 1: "Quality : Layers"])
        #expect(SpeedDialModel.commandSections(list, recentCount: 1, query: "layer", recent: "Recent", other: "Other").isEmpty)
        // A setting's category is its breadcrumb's first segment.
        #expect(SpeedDialModel.actionCategory(Self.action("x", "Wall loops", source: "Process : Strength : Walls"), "Other") == "Process")
    }

    @Test func favouritesAreCappedRefusedPastTenReorderedWithoutLosingThePinsLeftOut() {
        let ten = (1...10).map { "a\($0)" }
        #expect(SpeedDialModel.capFavourites(ten + ["a1"] + ["a11"]) == ten)
        #expect(SpeedDialModel.setFavourite(ten, "a11", true) == nil)
        #expect(SpeedDialModel.setFavourite(ten, "a3", false) == ten.filter { $0 != "a3" })
        #expect(SpeedDialModel.reorderFavourites(["a", "b", "c"], ["b", "a", "zzz"]) == ["b", "a", "c"])
        #expect(SpeedDialModel.visibleFavourites(["c1", "gone", "s1", "c1"], pool) == ["c1", "s1"])
    }

    @Test func theSnapshotSortsByFrecencyKeepsTheRecentsNewestFirstAndPrunesDeadPins() {
        let now: Int64 = 10_000_000
        let stats: LinkedHashMap<String, SpeedDialStats> = [
            "c2": SpeedDialStats(count: 3, last: now - 60),
            "s1": SpeedDialStats(count: 1, last: now - 10),
        ]
        let snapshot = SpeedDialModel.snapshot(pool, stats, favourites: ["gone", "c1"], recentLimit: 1, now: now)
        #expect(snapshot.actions.map(\.id) == ["c2", "s1", "c1"])
        #expect(snapshot.recent.map(\.id) == ["s1"])
        #expect(snapshot.favourites == ["c1"])
        #expect(snapshot.favouritesPruned)
        #expect(SpeedDialModel.bumpStats(["s1": SpeedDialStats(count: 1, last: 1)], "s1", now) == ["s1": SpeedDialStats(count: 2, last: now)])
    }

    @Test func digitsMapToTheNumberedSlotsAndTheArrowsMoveBetweenTheBarAndTheList() {
        #expect(SpeedDialModel.favIndexForDigit(1) == 0)
        #expect(SpeedDialModel.favIndexForDigit(0) == 9)
        #expect(SpeedDialModel.favIndexForDigit(nil) == -1)
        #expect(SpeedDialModel.favSlotForIndex(9) == "0")
        #expect(SpeedDialModel.favSlotForIndex(10) == nil)
        #expect(SpeedDialModel.nextSelection(SpeedDialSelection(), .up, 3, 2) == SpeedDialSelection(favourites: true))
        #expect(SpeedDialModel.nextSelection(SpeedDialSelection(), .up, 3, 0) == SpeedDialSelection(index: 2))
        #expect(SpeedDialModel.nextSelection(SpeedDialSelection(index: 2), .down, 3, 0) == SpeedDialSelection(index: 0))
    }

    @Test func tabsFilterByTitleIdAndEnglishTitleAnUntitledPageNamedByItsId() {
        let tabs = [
            SpeedDialTab(id: "home", title: ""), SpeedDialTab(id: "monitor", title: "Пристрій", titleEn: "Device"),
            SpeedDialTab(id: "prepare", title: "Підготовка"),
        ]
        #expect(SpeedDialModel.tabTitle(tabs[0]) == "Home")
        #expect(SpeedDialModel.filterTabs(tabs, "device").map(\.id) == ["monitor"])
        #expect(SpeedDialModel.tabAliasHint(tabs[1], "device")?.text == "Device")
        #expect(SpeedDialModel.filterTabs(tabs, "prep").map(\.id) == ["prepare"])
    }

    @Test func completionLayerPercentageAndTheRecentCountReadAsThePageAndAppConfigReadThem() {
        #expect(SpeedDialModel.completionFor("top su", pool)?.word == "Surface")
        #expect(SpeedDialModel.layerPercent(" 50 ") == 50.0)
        #expect(SpeedDialModel.layerPercent("150") == nil)
        #expect(SpeedDialModel.recentCount("") == 5)
        #expect(SpeedDialModel.recentCount("42") == 10)
    }

    @Test func theStatsAreWrittenAsNlohmannDumpsThem() throws {
        let stats = try #require(JsonElement.parse(#"{"z":{"last":2,"count":1},"a":{"count":3,"last":4,"extra":true}}"#)?.object)
        #expect(SpeedDialPreferences.dump(.object(stats)) == #"{"a":{"count":3,"extra":true,"last":4},"z":{"count":1,"last":2}}"#)
        #expect(SpeedDialPreferences.idsJson(["a", "b"]) == #"["a","b"]"#)
        #expect(SpeedDialPreferences.stringArray(#"["a",1,null]"#) == ["a"])
        #expect(SpeedDialPreferences.statsOf(stats)["a"] == SpeedDialStats(count: 3, last: 4))
    }
}
