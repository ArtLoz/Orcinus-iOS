import CoreModel
import Testing

// The Kotlin behaviour the model's support types promise, which ported code
// and its tests rely on.

@Suite struct LinkedHashMapTests {
    @Test func entriesKeepTheirInsertionOrder() {
        var map: LinkedHashMap<String, Int> = ["b": 2, "a": 1]
        map["c"] = 3
        map["b"] = 20
        #expect(map.map(\.key) == ["b", "a", "c"])
        #expect(map.map(\.value) == [20, 1, 3])
        #expect(map.description == "{b=20, a=1, c=3}")
    }

    @Test func mapsWithTheSameEntriesInAnotherOrderAreEqualAndHashAlike() {
        let one: LinkedHashMap<String, Int> = ["a": 1, "b": 2]
        let other: LinkedHashMap<String, Int> = ["b": 2, "a": 1]
        #expect(one == other)
        #expect(one.hashValue == other.hashValue)
        #expect(Set([one, other]).count == 1)
        #expect(one != ["a": 1, "b": 3])
        #expect(one != ["a": 1])
    }

    @Test func aStructHoldingAMapComparesLikeAKotlinDataClass() {
        struct Settings: Hashable {
            var values: LinkedHashMap<String, String>
        }
        #expect(Settings(values: ["x": "1", "y": "2"]) == Settings(values: ["y": "2", "x": "1"]))
    }

    @Test func aRepeatedKeyKeepsItsLastValueAtItsFirstPosition() {
        let pairs = [("a", 1), ("b", 2), ("a", 3)]
        #expect(LinkedHashMap(pairs).map(\.key) == ["a", "b"])
        #expect(LinkedHashMap(pairs)["a"] == 3)
        let literal: LinkedHashMap<String, Int> = ["a": 1, "b": 2, "a": 3]
        #expect(literal == LinkedHashMap(pairs))
    }

    @Test func groupingKeepsTheOrderKeysFirstAppearIn() {
        let groups = LinkedHashMap(grouping: ["bb", "a", "cc", "d"], by: \.count)
        #expect(groups.map(\.key) == [2, 1])
        #expect(groups[2] == ["bb", "cc"])
    }

    @Test func plusLetsTheOtherMapWinAndAppendsItsNewKeys() {
        let map: LinkedHashMap<String, Int> = ["a": 1, "b": 2]
        let sum = map.merging(["b": 20, "c": 3])
        #expect(sum.map(\.key) == ["a", "b", "c"])
        #expect(sum["b"] == 20)
    }

    @Test func filteringAndMappingKeepTheOrder() {
        let map: LinkedHashMap<String, Int> = ["c": 3, "a": 1, "b": 2]
        #expect(map.filter { $0.value > 1 }.map(\.key) == ["c", "b"])
        #expect(map.mapValues { $0 * 10 }.map(\.value) == [30, 10, 20])
        #expect(map.keys == ["a", "b", "c"])
    }
}

@Suite struct LinkedHashSetTests {
    @Test func elementsKeepTheirInsertionOrderAndAddSaysWhetherOneWasNew() {
        var set: LinkedHashSet<String> = ["b", "a", "b"]
        #expect(Array(set) == ["b", "a"])
        let addedNew = set.insert("c")
        let addedAgain = set.insert("a")
        #expect(addedNew && !addedAgain)
        #expect(Array(set) == ["b", "a", "c"])
        let removed = set.remove("a")
        let removedAgain = set.remove("a")
        #expect(removed && !removedAgain)
        #expect(set.description == "[b, c]")
    }

    @Test func setsWithTheSameElementsInAnotherOrderAreEqualAndHashAlike() {
        let one: LinkedHashSet<Int> = [1, 2, 3]
        let other: LinkedHashSet<Int> = [3, 1, 2]
        #expect(one == other)
        #expect(one.hashValue == other.hashValue)
        #expect(one != [1, 2])
    }

    @Test func setOperationsKeepThisSetsOrder() {
        let set: LinkedHashSet<Int> = [3, 1, 2]
        #expect(Array(set.union([4, 1])) == [3, 1, 2, 4])
        #expect(Array(set.intersection([2, 3])) == [3, 2])
        #expect(Array(set.subtracting([1])) == [3, 2])
        #expect(set.contains(2))
    }
}

@Suite struct KotlinSupportTests {
    enum Mode: CaseIterable {
        case first, second, third
    }

    @Test func ordinalIsThePositionAmongTheCases() {
        #expect(Mode.first.ordinal == 0)
        #expect(Mode.third.ordinal == 2)
    }

    enum Failure: CaseIterable {
        case slicingFailed, calibrationCube20Mm, `default`
    }

    @Test func nameIsTheConstantAsKotlinWritesIt() {
        #expect(Failure.slicingFailed.name == "SLICING_FAILED")
        #expect(Failure.calibrationCube20Mm.name == "CALIBRATION_CUBE_20_MM")
        #expect(Failure.default.name == "DEFAULT")
    }

    @Test func blankStringsAndMissingElementsGetTheirDefaults() {
        #expect(" \n".isBlank && "".isBlank && !" a ".isBlank)
        // Kotlin counts U+001F and the no-break space as whitespace, U+0085 not.
        #expect("\u{1F}\u{A0}".isBlank && !"\u{85}".isBlank)
        #expect(" ".ifBlank("x") == "x" && "a".ifBlank("x") == "a")
        #expect("".ifEmpty("x") == "x" && " ".ifEmpty("x") == " ")
        #expect([1, 2].getOrNull(1) == 2 && [1, 2].getOrNull(2) == nil && [1, 2].getOrNull(-1) == nil)
    }

    @Test func fixedDecimalsRoundAsJavasFormatterDoes() {
        // Java rounds the shortest decimal form half up; printf the binary value half to even.
        #expect(formatFixed(262.5, 0) == "263")
        #expect(formatFixed(0.125, 2) == "0.13")
        #expect(formatFixed(1.005, 2) == "1.01")
        #expect(formatFixed(-0.0, 1) == "-0.0")
        #expect(formatFixed(9.999, 2) == "10.00")
        #expect(formatFixed(1e-05, 3) == "0.000")
        #expect(formatFixed(.nan, 2) == "NaN")
    }

    @Test func stableSortsKeepEqualElementsInTheirOrder() {
        let words = ["bb", "a", "cc", "d", "ee"]
        #expect(words.stableSorted(by: \.count) == ["a", "d", "bb", "cc", "ee"])
        #expect(words.stableSorted { $0.count > $1.count } == ["bb", "cc", "ee", "a", "d"])
    }
}
