import CoreConcurrency
import Synchronization
import Testing

/// What the tasks of a test did, in order.
private final class Log: Sendable {
    private let entries = Mutex<[String]>([])

    func append(_ entry: String) {
        entries.withLock { $0.append(entry) }
    }

    var all: [String] {
        entries.withLock { $0 }
    }
}

@Suite struct StateFlowTests {
    @Test func anUpdateIsSeenAndAnEqualValueIsNot() async {
        let flow = StateFlow(1)
        var values = flow.values().makeAsyncIterator()
        #expect(await values.next() == 1)
        flow.update { $0 = 2 }
        #expect(await values.next() == 2)
        flow.update { $0 = 2 }
        flow.update { $0 = 3 }
        #expect(await values.next() == 3)
    }

    @Test func aSlowObserverSeesOnlyTheNewestValue() async {
        let flow = StateFlow(0)
        var values = flow.values().makeAsyncIterator()
        #expect(await values.next() == 0)
        for value in 1...100 {
            flow.update { $0 = value }
        }
        #expect(await values.next() == 100)
    }

    @Test func updateReturnsWhatItsBodyReturns() {
        let flow = StateFlow([1, 2])
        let count = flow.update { values -> Int in
            values.append(3)
            return values.count
        }
        #expect(count == 3)
        #expect(flow.value == [1, 2, 3])
    }

    @Test func changesOfAPartSkipEqualParts() async {
        struct Plate: Equatable, Sendable {
            var objects: Int
            var selected: Int
        }
        let flow = StateFlow(Plate(objects: 1, selected: 0))
        var objects = flow.changes { $0.objects }.makeAsyncIterator()
        #expect(await objects.next() == 1)
        flow.update { $0.selected = 1 }
        flow.update { $0.objects = 2 }
        #expect(await objects.next() == 2)
    }
}

@Suite struct AppScopeTests {
    @Test func idleWaitsForTheTasksAndTheTasksTheyLaunch() async {
        let scope = AppScope()
        let log = Log()
        scope.launch {
            try? await Task.sleep(for: .milliseconds(20))
            log.append("first")
            scope.launch {
                try? await Task.sleep(for: .milliseconds(20))
                log.append("nested")
            }
        }
        await scope.idle()
        #expect(log.all == ["first", "nested"])
    }

    @Test func idleReturnsAtOnceWithNothingRunning() async {
        await AppScope().idle()
    }

    @Test func cancelAllCancelsTheTasks() async {
        let scope = AppScope()
        let log = Log()
        scope.launch {
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                log.append("cancelled")
            }
        }
        scope.cancelAll()
        await scope.idle()
        #expect(log.all == ["cancelled"])
    }
}

@Suite struct AsyncLockTests {
    @Test func holdersDoNotInterleaveAcrossSuspensionAndComeInOrder() async {
        let lock = AsyncLock()
        let log = Log()
        await withTaskGroup(of: Void.self) { group in
            for name in ["a", "b", "c"] {
                group.addTask {
                    await lock.withLock {
                        log.append(name + " start")
                        try? await Task.sleep(for: .milliseconds(10))
                        log.append(name + " end")
                    }
                }
                // Each task reaches the lock before the next one starts.
                try? await Task.sleep(for: .milliseconds(2))
            }
        }
        #expect(log.all == ["a start", "a end", "b start", "b end", "c start", "c end"])
    }

    @Test func isLockedWhileAHolderHasIt() async {
        let lock = AsyncLock()
        #expect(!lock.isLocked)
        let held = await lock.withLock { lock.isLocked }
        #expect(held)
        #expect(!lock.isLocked)
    }
}

@Suite struct PromptSlotTests {
    @Test func theAnswerReachesTheQuestion() async {
        let slot = PromptSlot<Int>()
        let asking = Task { await slot.ask() }
        while !slot.isAsking {
            await Task.yield()
        }
        slot.answer(7)
        #expect(await asking.value == 7)
    }

    @Test func aNewQuestionAnswersTheEarlierOneWithNil() async {
        let slot = PromptSlot<Int>()
        let first = Task { await slot.ask() }
        while !slot.isAsking {
            await Task.yield()
        }
        let second = Task { await slot.ask() }
        #expect(await first.value == nil)
        slot.answer(3)
        #expect(await second.value == 3)
    }

    @Test func cancellingTheTaskAnswersNil() async {
        let slot = PromptSlot<Int>()
        let asking = Task { await slot.ask() }
        while !slot.isAsking {
            await Task.yield()
        }
        asking.cancel()
        #expect(await asking.value == nil)
        #expect(!slot.isAsking)
    }
}

@Suite struct PromptSlotShowTests {
    @Test func anAnswerGivenAsTheQuestionShowsIsKept() async {
        let slot = PromptSlot<Int>()
        // The answer comes while the question is shown, before the asker waits.
        let answer = await slot.ask { slot.answer(7) }
        #expect(answer == 7)
        #expect(!slot.isAsking)
    }

    @Test func theSlotAsksFromBeforeTheQuestionShows() async {
        final class Shown: @unchecked Sendable { var asking = false }
        let slot = PromptSlot<Int>()
        let shown = Shown()
        let task = Task { await slot.ask { shown.asking = slot.isAsking } }
        while !slot.isAsking { await Task.yield() }
        slot.answer(3)
        #expect(await task.value == 3)
        #expect(shown.asking)
    }
}

@Suite struct CancelAllTests {
    @Test func aTaskLaunchedWhileCancelAllRunsIsCancelledToo() async {
        let scope = AppScope(immediate: true)
        // The immediate part of the outer task calls cancelAll() before launch keeps it.
        scope.launch {
            scope.cancelAll()
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(1)) }
        }
        await scope.idle()
    }
}

@Suite struct ImmediateScopeTests {
    @Test func anImmediateScopeRunsWorkThatNeverWaitsBeforeLaunchReturns() async {
        let scope = AppScope(immediate: true)
        let log = Log()
        scope.launch { log.append("work") }
        log.append("launched")
        if #available(macOS 26, iOS 26, *) {
            #expect(log.all == ["work", "launched"])
        }
        await scope.idle()
        #expect(Set(log.all) == ["work", "launched"])
    }

    @Test func firstWaitsForAMatchingValue() async throws {
        let flow = StateFlow(1)
        let scope = AppScope()
        scope.launch {
            try? await Task.sleep(for: .milliseconds(10))
            flow.update { $0 = 3 }
        }
        #expect(try await flow.first { $0 == 1 } == 1)
        #expect(try await flow.first { $0 > 2 } == 3)
    }

    @Test func withTimeoutOrNullGivesTheResultOrNil() async {
        #expect(await withTimeoutOrNull(.seconds(5)) { 42 } == 42)
        let late: Int? = await withTimeoutOrNull(.milliseconds(10)) {
            try await Task.sleep(for: .seconds(5))
            return 1
        }
        #expect(late == nil)
    }
}

@Suite struct CombineTests {
    @Test func twoFlowsGiveTheirTransformAtOnceAndOnEveryChangeButEqualOnes() async {
        let a = StateFlow(1)
        let b = StateFlow("x")
        var results = combine(a, b) { number, text in "\(number)\(text)" }.makeAsyncIterator()
        #expect(await results.next() == "1x")
        a.update { $0 = 2 }
        #expect(await results.next() == "2x")
        b.update { $0 = "y" }
        #expect(await results.next() == "2y")
    }

    @Test func anEqualResultIsNotGivenAgain() async {
        let a = StateFlow(1)
        let b = StateFlow(10)
        var results = combine(a, b) { x, y in x + y > 15 }.makeAsyncIterator()
        #expect(await results.next() == false)
        a.update { $0 = 2 }
        b.update { $0 = 20 }
        #expect(await results.next() == true)
    }

    @Test func threeFlowsCombine() async {
        let a = StateFlow(1)
        let b = StateFlow(2)
        let c = StateFlow(3)
        var results = combine(a, b, c) { x, y, z in x * 100 + y * 10 + z }.makeAsyncIterator()
        #expect(await results.next() == 123)
        c.update { $0 = 4 }
        #expect(await results.next() == 124)
    }
}

@Suite struct ConflatedChannelTests {
    @Test func anElementSentBeforeAnyCollectionWaitsForIt() async {
        let channel = ConflatedChannel<Int>()
        channel.trySend(1)
        channel.trySend(2)
        var elements = channel.receiveAsFlow().makeAsyncIterator()
        #expect(await elements.next() == 2)
    }

    @Test func aNewCollectionReceivesAfterAnEndedOne() async {
        let channel = ConflatedChannel<Int>()
        let first = Task { () -> Int? in
            var elements = channel.receiveAsFlow().makeAsyncIterator()
            return await elements.next()
        }
        // The first collection ends without an element, as a covered page's does.
        first.cancel()
        _ = await first.value
        channel.trySend(7)
        var elements = channel.receiveAsFlow().makeAsyncIterator()
        #expect(await elements.next() == 7)
    }
}
