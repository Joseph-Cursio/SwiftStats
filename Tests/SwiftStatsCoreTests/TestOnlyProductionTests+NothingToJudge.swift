//
//  TestOnlyProductionTests+NothingToJudge.swift
//  SwiftStatsCoreTests
//
//  Test-only production code when its list could only be empty (PRD §8,
//  issue 183): in a package without tests, and when the index holds a USR
//  for none of the production functions.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Test-only production code with nothing to judge.
extension TestOnlyProductionTests {
    @Test("""
        without a test or a helper it is left out for that, its funnel kept, unless the index is missing, which \
        comes first; a helper in a test target is enough to judge by
        """)
    func noTests() throws {
        let made = try TemporaryStore("TestOnly")
        defer { made.remove() }
        let unused = ["func main()": TestOnlyHarness.Facts(usr: "s:instanceMain")]
        let withHelper = try TestOnlyHarness.stored(unused, tests: "func help() {}\n", in: made.store)
        let helped = try TestOnlyHarness.signal(withHelper)
        let untested = try TestOnlyHarness.stored(unused, tests: nil, in: made.store)
        let signal = try TestOnlyHarness.signal(untested)

        #expect(helped.leftOut == nil && helped.items.isEmpty)
        #expect(signal.leftOut == "the scan found no tests in the package")
        #expect(signal.candidates == 28)
        #expect(signal.rule.hasPrefix(TestOnlyProduction.rule + "; 28 production functions = "))
        try SnapshotHarness.sqlite(made.url, "UPDATE collectorRun SET state = 'failed', reason = NULL WHERE name = "
            + "'index'")
        #expect(try TestOnlyHarness.signal(try made.store.load(id: untested.id)).leftOut == "needs index: failed")
    }

    @Test("tests excluded from the scan, which the index still counts as users, are enough to judge by")
    func excludedTests() throws {
        let made = try TemporaryStore("TestOnly")
        defer { made.remove() }
        let used = ["func used() -> Int": TestOnlyHarness.Facts(usr: "s:used", sameModule: 1, tests: 1)]
        let stored = try TestOnlyHarness.stored(used, tests: nil, in: made.store)

        let signal = try TestOnlyHarness.signal(stored)

        #expect(stored.hasTests == false && signal.leftOut == nil && signal.items.isEmpty)
    }

    @Test("when no production function has a USR it is left out, saying the index has none of them")
    func noUSRs() throws {
        let made = try TemporaryStore("TestOnly")
        defer { made.remove() }
        let full = try TestOnlyHarness.stored(TestOnlyHarness.cases, in: made.store)
        try SnapshotHarness.sqlite(made.url, "UPDATE function SET usr = NULL, witness = NULL, usrReason = "
            + "'inactiveIfBranch'")

        let signal = try TestOnlyHarness.signal(try made.store.load(id: full.id))

        #expect(signal.leftOut == "none of the production functions (28) has a USR in the index")
        #expect(signal.candidates == 28 && signal.items.isEmpty)
    }

    @Test("""
        when a target only test targets depend on holds every function it could judge it is left out, naming the \
        target
        """)
    func onlyHelpers() throws {
        let made = try TemporaryStore("TestOnly")
        defer { made.remove() }
        let full = try TestOnlyHarness.stored(TestOnlyHarness.cases, in: made.store)
        try SnapshotHarness.sqlite(made.url, "UPDATE function SET usr = NULL, witness = NULL, usrReason = "
            + "'inactiveIfBranch' WHERE module <> 'Support'")

        let signal = try TestOnlyHarness.signal(try made.store.load(id: full.id))

        #expect(signal.leftOut == "every production function it could judge (1) is in a target only test targets "
            + "depend on (Support)")
        #expect(signal.candidates == 28 && signal.items.isEmpty)
    }
}
