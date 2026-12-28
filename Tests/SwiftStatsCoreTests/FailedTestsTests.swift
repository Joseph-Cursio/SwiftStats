//
//  FailedTestsTests.swift
//  SwiftStatsCoreTests
//
//  Which failed tests a coverage run's reason names (M5), read from cut-down
//  recordings of what Swift 6.4.4's `swift test` printed and of the event
//  streams Swift Testing wrote.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The names of the tests that failed, and the words that list them.
@Suite("Failed tests")
struct FailedTestsTests {
    /// The end of one test target's Swift Testing run.
    private static let ended = event("runEnded", symbol: "fail", test: nil)

    /// A line of the event stream: an event of `kind` with a message marked
    /// `symbol`, in `test` when there is one.
    private static func event(_ kind: String, symbol: String, test: String?) -> String {
        let testID = test.map { #","testID":"\#($0.replacing("/", with: #"\/"#))""# } ?? ""
        return #"{"kind":"event","payload":{"instant":{"absolute":1.5},"kind":"\#(kind)","messages":["#
            + #"{"symbol":"\#(symbol)","text":"Expectation failed"},{"symbol":"details","text":"1 == 2"}]"#
            + #"\#(testID)},"version":"6.4.0"}"#
    }

    /// The line of a failure in `test`.
    private static func failure(_ test: String?) -> String {
        event("issueRecorded", symbol: "fail", test: test)
    }

    /// What is read when Swift Testing wrote `events` in a run of one test
    /// target, `KitTests`, without an XCTest test.
    private static func swiftTesting(_ events: [String]) -> FailedTests {
        FailedTests.read(events: Data(events.joined(separator: "\n").utf8), output: Data(), bundles: ["KitTests"])
    }

    /// What is read when XCTest printed `output` in a run of `bundles`,
    /// none of which has a Swift Testing test.
    private static func xctest(_ output: String, bundles: [String]) -> FailedTests {
        let events = bundles.map { _ in ended }.joined(separator: "\n")
        return FailedTests.read(events: Data(events.utf8), output: Data(output.utf8), bundles: bundles)
    }

    /// The same, in a run of `KitTests` alone.
    private static func xctest(_ output: String) -> FailedTests {
        xctest(output, bundles: ["KitTests"])
    }

    @Test("tests of one name in two suites, or in two test targets, stay apart")
    func sameNames() {
        let events = [
            Self.failure("KitTests.Outer/Inner/fails()/S.swift:15:19"), Self.failure("KitTests.fails()/S.swift:5:2"),
            Self.ended, Self.failure("MixTests.fails()/M.swift:5:2"), Self.ended
        ]
        let found = FailedTests.read(
            events: Data(events.joined(separator: "\n").utf8),
            output: Data(),
            bundles: ["KitTests", "MixTests"]
        )

        #expect(found.names == ["KitTests.Outer/Inner/fails()", "KitTests.fails()", "MixTests.fails()"])
        #expect(found.mayMissSome == false)
    }

    @Test("two private tests of one name in two files keep their file and line, and count as two")
    func sameNameInTwoFiles() {
        let found = Self.swiftTesting([
            Self.failure("KitTests.fails()/B.swift:3:2"), Self.failure("KitTests.fails()/A.swift:3:2"),
            Self.failure("KitTests.other()/A.swift:9:2"), Self.ended
        ])

        #expect(found.names == ["KitTests.fails()/A.swift:3:2", "KitTests.fails()/B.swift:3:2", "KitTests.other()"])
    }

    @Test("a test is named by its function, a raw identifier in backticks, and once however many cases fail")
    func names() {
        let found = Self.swiftTesting([
            Self.failure("KitTests.param(_:)/S.swift:7:2"), Self.failure("KitTests.param(_:)/S.swift:7:2"),
            Self.failure("KitTests.`odd / name`()/S.swift:8:2"), Self.failure("KitTests.named()/S.swift:6:2"),
            Self.ended
        ])

        #expect(found == FailedTests(
            names: ["KitTests.`odd / name`()", "KitTests.named()", "KitTests.param(_:)"],
            mayMissSome: false
        ))
    }

    @Test("known issues, warnings, skipped and cancelled tests aren't failures")
    func notFailures() {
        let found = Self.swiftTesting([
            Self.event("issueRecorded", symbol: "passWithKnownIssue", test: "KitTests.known()/S.swift:9:2"),
            Self.event("issueRecorded", symbol: "warning", test: "KitTests.warn()/S.swift:18:2"),
            Self.event("testSkipped", symbol: "skip", test: "KitTests.off()/S.swift:17:2"),
            #"{"kind":"event","payload":{"kind":"testCancelled","messages":[],"testID":"KitTests.c()\/S.swift:19:2"}}"#,
            Self.ended
        ])

        #expect(found == FailedTests(names: [], mayMissSome: false))
    }

    @Test("a throwing trait fails its test, or its suite, which is named without a location")
    func traits() {
        let found = Self.swiftTesting([
            Self.failure("KitTests.Scoped"), Self.failure("KitTests.prepared()/E.swift:11:2"), Self.ended
        ])

        #expect(found.names == ["KitTests.Scoped", "KitTests.prepared()"])
    }

    @Test("others may have failed when a failure is in no test, or a test target's run didn't end")
    func missing() {
        let failure = Self.failure("KitTests.fails()/S.swift:5:2")
        let started = Self.event("runStarted", symbol: "default", test: nil)

        #expect(Self.swiftTesting([failure, Self.ended]).mayMissSome == false)
        #expect(Self.swiftTesting([failure, Self.failure(nil), Self.ended])
            == FailedTests(names: ["KitTests.fails()"], mayMissSome: true))
        #expect(Self.swiftTesting([started, failure]).mayMissSome)

        // Both targets' runs started, and one of them didn't end.
        let events = Data([started, Self.ended, started, failure].joined(separator: "\n").utf8)
        #expect(FailedTests.read(events: events, output: Data(), bundles: ["KitTests", "MixTests"]).mayMissSome)
        #expect(FailedTests.read(events: nil, output: Data(), bundles: ["KitTests"]) == .unknown)
    }

    @Test("a line that isn't an event is passed over, and the stream's version doesn't matter")
    func otherLines() {
        let old = Self.failure("KitTests.old()/S.swift:5:2").replacing(#""6.4.0""#, with: "0")
        let found = Self.swiftTesting([
            "issueRecorded", "{\"kind\":\"event\",\"issueRecorded\":", "",
            #"{"kind":"test","payload":{"id":"KitTests.issueRecorded()\/S.swift:4:2","kind":"function"}}"#,
            old, Self.failure("KitTests.new()/S.swift:6:2"), Self.ended
        ])

        #expect(old.contains(#""version":0"#))
        #expect(found == FailedTests(names: ["KitTests.new()", "KitTests.old()"], mayMissSome: false))
    }

    @Test("XCTest's failed tests are named, also behind other text; an expected failure and a skipped test aren't")
    func xctestResults() {
        let found = Self.xctest("""
            Test Suite 'Sub' started at 2026-12-27 17:43:21.511.
            Test Case '-[KitTests.Sub testExpected]' started.
            Test Case '-[KitTests.Sub testExpected]' passed (0.000 seconds).
            Test Case '-[KitTests.Sub testPartial]' started.
            /p/S.swift:2: error: -[KitTests.Sub testPartial] : failed - p
            no newlineTest Case '-[KitTests.Sub testPartial]' failed (0.004 seconds).
            Test Case '-[KitTests.Sub testSkipped]' started.
            Test Case '-[KitTests.Sub testSkipped]' skipped (0.001 seconds).
            """)

        #expect(found == FailedTests(names: ["KitTests.Sub/testPartial"], mayMissSome: false))
    }

    @Test("""
        what a test prints of another test run is never named, whether the test itself fails, which is, or \
        passes, or is Swift Testing's
        """)
    func printedRun() {
        let printed = """
            Test Case '-[Inner.FixtureTests testBad]' started.
            Test Case '-[Inner.FixtureTests testBad]' failed (0.001 seconds).
            """
        let failing = Self.xctest("""
            Test Case '-[KitTests.Runs testNested]' started.
            \(printed)
            Test Case '-[KitTests.Runs testNested]' failed (2.721 seconds).
            """)
        let passing = Self.xctest("""
            Test Case '-[KitTests.Runs testNested]' started.
            \(printed)
            Test Case '-[KitTests.Runs testNested]' passed (2.721 seconds).
            """)

        #expect(failing == FailedTests(names: ["KitTests.Runs/testNested"], mayMissSome: true))
        #expect(passing == .unknown)
        #expect(Self.xctest("◇ Test run started.\n" + printed) == .unknown)
    }

    @Test("a printed failure of a test that passed doesn't name it")
    func printedFailure() {
        let found = Self.xctest("""
            Test Case '-[KitTests.Sub testPass]' started.
            Test Case '-[KitTests.Sub testPass]' passed (0.000 seconds).
            Test Case '-[KitTests.Sub testPrints]' started.
            Test Case '-[KitTests.Sub testPass]' failed (0.1 seconds).
            Test Case '-[KitTests.Sub testPrints]' failed (0.000 seconds).
            """)

        #expect(found == FailedTests(names: ["KitTests.Sub/testPrints"], mayMissSome: true))
    }

    @Test("others may have failed when a test never ends, whether or not another starts after it")
    func neverEnds() {
        let first = """
            Test Case '-[KitTests.A testA]' started.
            Test Case '-[KitTests.A testA]' failed (5.097 seconds).
            Test Case '-[KitTests.A testB]' started.

            """
        let next = """
            Test Case '-[MixTests.B testC]' started.
            Test Case '-[MixTests.B testC]' passed (0.001 seconds).
            """
        let expected = FailedTests(names: ["KitTests.A/testA"], mayMissSome: true)

        #expect(Self.xctest(first) == expected)
        #expect(Self.xctest(first + next, bundles: ["KitTests", "MixTests"]) == expected)
    }

    @Test("others may have failed when the process ended between two tests, so that the suite of all tests never ends")
    func endsBetweenTests() {
        let run = """
            Test Suite 'All tests' started at 2026-12-27 20:00:00.000.
            Test Suite 'KitTests.xctest' started at 2026-12-27 20:00:00.001.
            Test Case '-[KitTests.A testA]' started.
            Test Case '-[KitTests.A testA]' failed (0.001 seconds).

            """
        let end = "Test Suite 'All tests' failed at 2026-12-27 20:00:00.003.\n"
        let selected = run.replacing("All tests", with: "Selected tests")
        let printed = "Test Case '-[KitTests.A testB]' started.\nTest Suite 'All tests' started at 2026.\n"
            + "Test Case '-[KitTests.A testB]' passed (0.001 seconds).\n"
        let names = ["KitTests.A/testA"]

        #expect(Self.xctest(run + end) == FailedTests(names: names, mayMissSome: false))
        #expect(Self.xctest(run + printed + end) == FailedTests(names: names, mayMissSome: false))
        #expect(Self.xctest(run) == FailedTests(names: names, mayMissSome: true))
        #expect(Self.xctest(selected) == FailedTests(names: names, mayMissSome: true))
        #expect(Self.xctest(run + run + end) == FailedTests(names: names, mayMissSome: true))
    }

    @Test(
        "a class counts as the package's own by its module, by its runtime name's, or without any module",
        arguments: [
            ("My_Tests.Dash", true), ("_TtCO8My_Tests4Nest5Inner", true),
            ("_TtC8My_TestsP33_E696CF649BE1B545D3348F56499CDFCA1P", true), ("PlainName", true),
            ("My_TestsMore.Dash", false), ("My-Tests.Dash", false), ("_TtC5Inner8My_Tests", false)
        ]
    )
    func ownClasses(name: String, isOwn: Bool) {
        let found = Self.xctest(
            """
            Test Case '-[\(name) testIt]' started.
            Test Case '-[\(name) testIt]' failed (0.001 seconds).
            """,
            bundles: ["My-Tests"]
        )

        #expect(found == FailedTests(names: isOwn ? ["\(name)/testIt"] : [], mayMissSome: isOwn == false))
    }

    @Test("the words list up to 20 names and count the rest, and are empty when none is known")
    func words() {
        let names = (10..<31).map { "K.t\($0)()" }
        let twenty = names.dropLast().map { "`\($0)`" }.joined(separator: ", ")

        #expect(FailedTests(names: names.dropLast(), mayMissSome: false).note == ": " + twenty)
        #expect(FailedTests(names: names, mayMissSome: false).note == ": \(twenty) and 1 more")
        #expect(FailedTests(names: names, mayMissSome: true).note == ", among them \(twenty) and 1 more")
        #expect(FailedTests(names: ["K.`a b`()"], mayMissSome: false).note == ": ``K.`a b`()``")
        #expect(FailedTests.unknown.note.isEmpty)
        #expect(FailedTests(names: [], mayMissSome: false).note.isEmpty)
    }
}
