import CoreModel
import Testing

// iOS's own: Boxed has no Kotlin counterpart.

@Suite struct BoxedTests {
    private struct State: Hashable {
        @Boxed var numbers: [Int]
        @Boxed var name: String?
    }

    @Test func aCopyKeepsItsValueWhenTheOtherIsWritten() {
        let before = State(numbers: [1, 2], name: "a")
        var after = before
        after.numbers.append(3)
        after.name = nil
        #expect(before.numbers == [1, 2])
        #expect(before.name == "a")
        #expect(after.numbers == [1, 2, 3])
        #expect(after.name == nil)
    }

    @Test func statesCompareAndHashByTheirValues() {
        let one = State(numbers: [1, 2], name: nil)
        var other = State(numbers: [1], name: nil)
        #expect(one != other)
        other.numbers.append(2)
        #expect(one == other)
        #expect(one.hashValue == other.hashValue)
    }

    /// An unoptimised build copies a state onto the stack for every call that
    /// takes it, and the pages' states are made on cooperative threads, whose
    /// stack is 544 KB: at 4 KB the app overflowed it as it started. A new large
    /// field goes in a Boxed.
    @Test func theStateOfThePlateStaysSmall() {
        #expect(MemoryLayout<PlateState>.size < 2048)
    }
}
