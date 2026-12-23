import Foundation
import PropertyBased
import Testing

/// How a property check ends (issue 68): a law that holds passes, and a
/// check a limit stops says it ran out of time and that nothing failed; a
/// broken law is always reported with its clause and its input, even when
/// a limit stops the search for a smaller one.
@Suite("Property check")
struct PropertyCheckTests {
    /// Issues collected as text, behind a lock.
    private final class Issues: @unchecked Sendable { // every `var` is behind `lock`
        /// Guards `texts`.
        private let lock = NSLock()
        /// Each issue's description, in order.
        private var texts: [String] = []

        /// The issues so far.
        var all: [String] { lock.withLock { texts } }

        /// Adds an issue.
        func add(_ issue: Issue) {
            lock.withLock { texts.append("\(issue.severity): \(issue)") }
        }

        deinit {
            // Nothing to release.
        }
    }

    /// The error a body throws.
    private struct Broken: Error {}

    /// Limits no check here reaches.
    private static let ample = PropertyLimits(drawing: .seconds(3_600), shrinking: .seconds(3_600))
    /// Limits every check here reaches after its first input.
    private static let noTime = PropertyLimits(drawing: .zero, shrinking: .zero)
    /// The numbers the laws are checked on.
    private static let numbers = Gen.int(in: 100...1_000)

    /// The issues `body` records, none of which reach this suite's report.
    private static func issues(_ body: @Sendable () async throws -> Void) async throws -> [String] {
        let issues = Issues()
        let handler = IssueHandlingTrait.compactMapIssues { issue in
            issues.add(issue)
            return nil
        }
        try await handler.provideScope(for: try #require(Test.current), testCase: Test.Case.current, performing: body)
        return issues.all
    }

    /// Cancels the running task, as a test's time limit does.
    private static func cancel() {
        withUnsafeCurrentTask { $0?.cancel() }
    }

    /// Checks `law` on `numbers` within `limits`.
    private static func check(
        count: Int = 20,
        limits: PropertyLimits = ample,
        _ law: (Int) async throws -> Void
    ) async {
        await propertyCheck(count: count, input: numbers, limits: limits, perform: law)
    }

    @Test("a law that holds is checked on every input, and nothing is recorded", arguments: [0, 1, 20])
    func holds(count: Int) async throws {
        let tally = AntecedentTally()
        let issues = try await Self.issues {
            await Self.check(count: count) { _ in tally.fire("checked") }
        }

        #expect(tally.count("checked") == count)
        #expect(issues.isEmpty)
    }

    @Test("a check out of time says so and that nothing failed, and requires no antecedent")
    func outOfTime() async throws {
        let tally = AntecedentTally()
        let issues = try await Self.issues {
            await Self.check(limits: Self.noTime) { _ in tally.fire("checked") }
            tally.requireFired(["rare"], unlessFailed: FirstFailureLatch(), sourceLocation: #_sourceLocation)
        }

        #expect(tally.count("checked") == 1)
        #expect(issues.count == 1)
        #expect(issues.first?.hasPrefix("error") == true)
        #expect(issues.first?.contains("no broken law was found: 1 of 20 inputs were checked and all held") == true)
    }

    @Test("a check after one that ran out of time requires its antecedents again")
    func requiresAgain() async throws {
        let issues = try await Self.issues {
            await Self.check(limits: Self.noTime) { number in #expect(number >= 100) }
            await Self.check { number in #expect(number >= 100) }
            AntecedentTally().requireFired(
                ["rare"],
                unlessFailed: FirstFailureLatch(),
                sourceLocation: #_sourceLocation
            )
        }

        #expect(issues.count == 2)
        #expect(issues.last?.contains("\"rare\" never fired") == true)
    }

    @Test("a check in another task leaves this one's note alone")
    func notesPerTask() async throws {
        let issues = try await Self.issues {
            await Self.check(limits: Self.noTime) { number in #expect(number >= 100) }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await Self.check { number in #expect(number >= 100) } }
            }
            AntecedentTally().requireFired(
                ["rare"],
                unlessFailed: FirstFailureLatch(),
                sourceLocation: #_sourceLocation
            )
        }

        #expect(issues.count == 1)
        #expect(issues.first?.contains("Out of time") == true)
    }

    @Test("a broken law is reported with its smallest input and its seed")
    func broken() async throws {
        let issues = try await Self.issues {
            await Self.check { number in #expect(number < 100, "the clause") }
        }

        #expect(issues.count == 2)
        #expect(issues.first?.contains("the clause") == true)
        #expect(issues.last?.contains("input 100.") == true)
        #expect(issues.last?.contains("to the Test to reproduce this issue") == true)
    }

    @Test("a broken law is reported with its clause, input and seed when shrinking is stopped")
    func shrinkingStopped() async throws {
        let tally = AntecedentTally()
        let limits = PropertyLimits(drawing: .seconds(3_600), shrinking: .zero)
        let issues = try await Self.issues {
            await Self.check(limits: limits) { number in
                tally.fire("checked")
                #expect(number < 100, "the clause")
            }
        }

        #expect(tally.count("checked") == 2)
        #expect(issues.count == 3)
        #expect(issues.contains { $0.contains("the clause") })
        let report = issues.first { $0.contains("Failure occured with input") }
        #expect(report?.contains("to the Test to reproduce this issue") == true)
        #expect(issues.last?.hasPrefix("warning") == true)
        #expect(issues.last?.contains("Shrinking stopped after 0 seconds of work") == true)
    }

    @Test("an error the law throws is reported, whether shrinking is stopped or not", arguments: [true, false])
    func thrown(isStopped: Bool) async throws {
        let limits = PropertyLimits(drawing: .seconds(3_600), shrinking: isStopped ? .zero : .seconds(3_600))
        let issues = try await Self.issues {
            await Self.check(limits: limits) { _ in throw Broken() }
        }

        #expect(issues.filter { $0.contains("Broken()") }.count == 1)
        #expect(issues.contains { $0.contains("to the Test to reproduce this issue") })
    }

    @Test("a check the test's own time limit stops says how far it got")
    func cancelled() async throws {
        let tally = AntecedentTally()
        let issues = try await Task {
            try await Self.issues {
                await Self.check { _ in
                    tally.fire("checked")
                    if tally.count("checked") == 3 {
                        Self.cancel()
                    }
                }
            }
        }.value

        #expect(tally.count("checked") == 3)
        #expect(issues.count == 1)
        #expect(issues.first?.contains("3 of 20 inputs were checked and all held") == true)
    }

    @Test("a broken law is reported when the test's own time limit stops the check")
    func cancelledShrinking() async throws {
        let issues = try await Task {
            try await Self.issues {
                await Self.check { number in
                    Self.cancel()
                    #expect(number < 100, "the clause")
                }
            }
        }.value

        #expect(issues.count == 2)
        #expect(issues.first?.contains("the clause") == true)
        #expect(issues.last?.contains("The law is broken: it fails for") == true)
    }

    @Test("a warning fails a law, with its text and seed, shrinking stopped or not", arguments: [true, false])
    func warned(isStopped: Bool) async throws {
        let limits = isStopped ? Self.noTime : Self.ample
        let issues = try await Self.issues {
            await Self.check(limits: limits) { _ in Issue.record("the clause", severity: .warning) }
        }
        let errors = issues.filter { $0.hasPrefix("error") }

        #expect(errors.count == 2)
        #expect(errors.contains { $0.contains("the clause") })
        #expect(errors.contains { $0.contains("to the Test to reproduce this issue") })
    }

    @Test("a broken law already reported isn't reported again when the time limit passes", .shrinking(false))
    func cancelledAfterReport() async throws {
        let issues = try await Task {
            try await Self.issues {
                await Self.check { number in
                    Self.cancel()
                    #expect(number < 100, "the clause")
                }
            }
        }.value

        #expect(issues.count == 2)
        #expect(issues.first?.contains("the clause") == true)
        #expect(issues.last?.contains("to the Test to reproduce this issue") == true)
    }

    @Test("a property's plain call has this process's limits, with or without a count")
    func plainCall() async throws {
        let tally = AntecedentTally()
        let issues = try await Task {
            try await Self.issues {
                await propertyCheck(count: 2, input: Self.numbers) { _ in
                    tally.fire("counted")
                    Self.cancel()
                }
                await propertyCheck(input: Self.numbers) { _ in tally.fire("uncounted") }
            }
        }.value

        #expect(tally.count("counted") == 1)
        #expect(issues.first?.contains("1 of 2 inputs") == true)
        #expect(issues.last?.contains("0 of 100 inputs") == true)
    }

    @Test("the clock counts one thread's work, and nothing between two threads' readings")
    func clock() {
        var clock = WorkClock(startingAt: WorkClock.Reading(thread: 1, used: .seconds(10)))

        #expect(clock.read(WorkClock.Reading(thread: 1, used: .seconds(13))) == .seconds(3))
        #expect(clock.read(WorkClock.Reading(thread: 2, used: .seconds(90))) == .seconds(3))
        #expect(clock.read(WorkClock.Reading(thread: 2, used: .seconds(91))) == .seconds(4))
        #expect(clock.work == .seconds(4))
    }

    @Test("waiting is not work, and computing is")
    func waiting() {
        var clock = WorkClock(startingAt: .now())
        Thread.sleep(forTimeInterval: 0.5)
        let waited = clock.read(.now())
        var sum = 0
        while clock.read(.now()) < waited + .milliseconds(20) {
            sum &+= 1
        }

        #expect(waited < .milliseconds(250))
        #expect(sum > 0)
    }
}
