//
//  DeadButTestedTargetsTests.swift
//  SwiftStatsCoreTests
//
//  Dead but tested and the targets only test targets depend on (PRD §8,
//  issue 183), on the Index fixture's scan with hand-made mutants
//  (`IndexHarness`), `index-support` taken out of `IndexApp`'s
//  dependencies: its unused functions are counted apart, with the target
//  named, and not judged; without the index, which alone says what library
//  products offer, they are judged as any other. Serialized: each test
//  scans a copy of the fixture on a thread of its own, as the index
//  collector's tests do.
//

@testable import SwiftStatsCore
import Testing

/// Dead but tested and test helpers' targets, on the Index fixture's scan.
@Suite("Dead but tested and targets only test targets depend on", .serialized)
struct DeadButTestedTargetsTests {
    /// The harness's shorthand.
    private typealias Harness = IndexHarness

    /// Two functions no production code uses, with a killed mutant each: one in
    /// `index-support`, one in `IndexCore`.
    private static let results = Harness.Results(mutants: [
        Harness.parseLine: [Harness.killed(by: ["T.parses()"])],
        Harness.onlyTestsCall: [Harness.killed(by: [Harness.onlyTests])]
    ])

    @Test("""
        an unused function in a target only test targets depend on isn't listed, and the funnel counts it with the \
        target's name; once a program depends on the target too it is judged, and the funnel has no such part
        """)
    func leftOut() async throws {
        try await Harness.scan(indexed: true) { scanned in
            let made = try TemporaryStore("DeadButTestedTargets")
            defer { made.remove() }
            let shared = Harness.with(Self.results, on: scanned)
            let helper = try Harness.stored(
                try Harness.onlyTestsDepend(on: "index-support", in: shared),
                in: made.store
            )
            let used = try Harness.stored(shared, in: made.store)

            let signal = try Harness.signal(.deadButTested, of: helper)
            let judged = try Harness.signal(.deadButTested, of: used)

            #expect(helper.testOnlyTargets == ["index-support"] && used.testOnlyTargets.isEmpty)
            #expect(signal.leftOut == nil)
            #expect(signal.items.map(\.subject) == [Harness.onlyTestsCall])
            #expect(signal.rule.contains("; 9 = 1 listed + 1 in targets only test targets depend on (index-support) + "
                + "7 with no mutant that ran + 0 in files without full mutation results"))
            #expect(MutationSignalHarness.unbalanced(signal.rule).count == 1)
            #expect(try Harness.verdicts(helper)[Harness.parseLine] == .testOnlyTarget)
            #expect(Set(judged.items.map(\.subject)) == [Harness.onlyTestsCall, Harness.parseLine])
            #expect(judged.rule.contains("; 9 = 2 listed + 7 with no mutant that ran"))
        }
    }

    @Test("""
        when every unused function is in such a target the list is left out for that, whatever their mutants say; a \
        function production code uses stays used
        """)
    func nothingElse() async throws {
        try await Harness.scan(indexed: true) { scanned in
            let made = try TemporaryStore("DeadButTestedTargetsOnly")
            defer { made.remove() }
            let shared = Harness.with(Self.results, on: scanned)
            let id = try made.store.save(try Harness.onlyTestsDepend(on: "index-support", in: shared))
            let parsed = Harness.parseLine
            try SnapshotHarness.sqlite(made.url, "DELETE FROM deadRecord WHERE key <> '\(parsed)'; "
                + "DELETE FROM deadDeclaration WHERE name <> 'parseLine(_:)'")

            let snapshot = try made.store.load(id: id)
            let signal = try Harness.signal(.deadButTested, of: snapshot)

            #expect(signal.leftOut == "every function no production code uses (1) is in a target only test targets "
                + "depend on (index-support)")
            #expect(signal.items.isEmpty && signal.candidates == 96)
            #expect(try Harness.verdicts(snapshot).values.count { $0 == .used } == 95)
        }
    }

    @Test("""
        when no mutant shows of the other functions whether a test ran them, the reason counts those and names the \
        target it left out, whose function has a killed mutant
        """)
    func othersWithoutMutants() async throws {
        try await Harness.scan(indexed: true) { scanned in
            let made = try TemporaryStore("DeadButTestedTargetsOthers")
            defer { made.remove() }
            let onlyHelper = Harness.Results(mutants: [Harness.parseLine: [Harness.killed(by: ["T.parses()"])]])
            let snapshot = try Harness.stored(
                try Harness.onlyTestsDepend(on: "index-support", in: Harness.with(onlyHelper, on: scanned)),
                in: made.store
            )

            #expect(try Harness.signal(.deadButTested, of: snapshot).leftOut
                == "none of the functions no production code uses (8, leaving out 1 in targets only test targets "
                + "depend on (index-support)) has a mutant that shows whether the tests run it")
        }
    }

    @Test("the rule says so when an older rule classed the dead-code results, which may list code it leaves out")
    func olderRule() async throws {
        try await Harness.scan(indexed: true) { scanned in
            let made = try TemporaryStore("DeadButTestedOlderRule")
            defer { made.remove() }
            let shared = Harness.with(Self.results, on: scanned)
            let older = try Harness.stored(try Harness.classedByOlderRule(shared), in: made.store)
            let current = try Harness.stored(shared, in: made.store)

            let lead = DeadButTested.rule + "; "
            let olderRule = try Harness.signal(.deadButTested, of: older).rule
            let currentRule = try Harness.signal(.deadButTested, of: current).rule

            #expect(olderRule.hasPrefix(lead + "these dead-code results were classed by the rule of another "))
            #expect(olderRule.replacing(DeadButTested.otherRuleLimit, with: "") == currentRule)
        }
    }

    @Test("without the index no target is known to be one, so such a function is judged, and the rule says so")
    func withoutIndex() async throws {
        try await Harness.scan(indexed: false) { scanned in
            let made = try TemporaryStore("DeadButTestedTargetsNoIndex")
            defer { made.remove() }
            let snapshot = try Harness.stored(
                try Harness.onlyTestsDepend(on: "index-support", in: Harness.with(Self.results, on: scanned)),
                in: made.store
            )

            let signal = try Harness.signal(.deadButTested, of: snapshot)

            #expect(snapshot.testOnlyTargets.isEmpty)
            #expect(try Harness.verdicts(snapshot).values.contains(.testOnlyTarget) == false)
            #expect(Set(signal.items.map(\.subject)) == [Harness.onlyTestsCall, Harness.parseLine])
            #expect(signal.rule.contains("is left out, which only a snapshot with index results shows"))
        }
    }
}
