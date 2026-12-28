//
//  FailedTests.swift
//  SwiftStatsCore
//
//  The names of the tests that failed in a coverage run (M5), for the
//  run's reason, so nobody has to run the tests again to learn them.
//
//  Swift Testing's come from the event stream `swift test` writes: its text
//  gives neither a test's module nor its suite, so two tests of one name
//  can't be told apart there. XCTest has no such stream, and SwiftPM writes
//  it no result file without `--parallel`, so its names come from the
//  result lines it prints.
//
//  A test can print another test run's output, whose lines look the same.
//  So an XCTest line counts only for a class of the package's own test
//  targets, and a failure only for the test that is running.
//
//  The list can be incomplete, which its words then say ("among them"): a
//  test can end its whole process, and Swift 6.2 and 6.3 keep only the last
//  test target's events.
//

import Foundation

/// The tests a `swift test` run said failed.
struct FailedTests: Equatable, Sendable {
    /// Most tests a reason names.
    static let listed = 20
    /// No test known by name.
    static let unknown = Self(names: [], mayMissSome: true)
    /// The kind of event for an issue. A test's end isn't used: a test whose
    /// trait throws never ends, and one with a late issue ends as passed.
    private static let issueRecorded = "issueRecorded"
    /// The kind of event for the end of one test target's tests.
    private static let runEnded = "runEnded"
    /// How XCTest begins what it prints about one test.
    private static let testCase = "Test Case '-["
    /// How XCTest begins what it prints about a suite.
    private static let testSuite = "Test Suite '"
    /// How the runtime name of a private or nested class begins.
    private static let runtimePrefix = "_Tt"

    /// `Module.Class/method` or `Module.Suite/test()`, distinct, in the
    /// order of `NFC.precedes`.
    let names: [String]
    /// Whether others may have failed that aren't named.
    let mayMissSome: Bool

    /// What follows "(swift test exited N)" in a reason; empty when no name
    /// is known.
    var note: String {
        guard names.isEmpty == false else {
            return ""
        }
        let spans = names.prefix(Self.listed).map(MarkdownCode.span).joined(separator: ", ")
        let more = names.count - Self.listed
        return (mayMissSome ? ", among them " : ": ") + spans + (more > 0 ? " and \(more) more" : "")
    }

    /// The tests that failed when `swift test`, which left `tested`, ran the
    /// test targets `bundles` and wrote Swift Testing's events to `events`.
    /// A stream that can't be read only leaves some unnamed: the coverage
    /// stands without it.
    static func read(_ tested: ProcessOutput, events: URL, bundles: [String]) -> Self {
        guard tested.status != 0 else {
            return unknown
        }
        return read(events: try? Data(contentsOf: events), output: tested.output, bundles: bundles)
    }

    /// The failed tests of a run of the test targets `bundles`, which left
    /// the event stream `events`, nil when there is none, and printed
    /// `output`.
    static func read(events: Data?, output: Data, bundles: [String]) -> Self {
        let swiftTesting = events.map { read(events: $0, bundleCount: bundles.count) } ?? unknown
        let xctest = read(output: output, modules: bundles.map(C99Identifier.moduleName(of:)))
        return Self(
            names: Set(swiftTesting.names + xctest.names).sorted(by: NFC.precedes),
            mayMissSome: swiftTesting.mayMissSome || xctest.mayMissSome
        )
    }

    /// The failures in Swift Testing's event stream `events`. Some may be
    /// missing when fewer runs ended than there are test targets, each of
    /// which has a run of its own, even without a Swift Testing test.
    private static func read(events: Data, bundleCount: Int) -> Self {
        let decoder = JSONDecoder()
        var failing: Set<String> = []
        var isUnnamed = false
        var ended = 0
        for line in lines(of: events, holdingAnyOf: [issueRecorded, runEnded]) {
            guard let event = try? decoder.decode(SwiftTestingEvent.self, from: line), event.kind == "event" else {
                continue
            }
            if event.payload.kind == runEnded {
                ended += 1
            } else if event.payload.kind == issueRecorded, event.payload.messages.first?.symbol == "fail" {
                if let test = event.payload.testID {
                    failing.insert(test)
                } else {
                    isUnnamed = true
                }
            }
        }
        return Self(names: names(of: failing), mayMissSome: isUnnamed || ended < bundleCount)
    }

    /// The names of the tests with the IDs `failing`: each without the file,
    /// line and column it ends with, unless two would then be the same, as
    /// two private functions in two files are.
    private static func names(of failing: Set<String>) -> [String] {
        Dictionary(grouping: failing) { $0.replacing(/\/[^\/]*:\d+:\d+$/, with: "") }
            .flatMap { name, same in same.count == 1 ? [name] : same }
    }

    /// The failures in what the XCTest tests of `modules` printed in
    /// `output`. XCTest runs one test at a time, so a line about another
    /// than the one that is running was printed by a test, or the running
    /// one ended its process. The process can also end between two tests, in
    /// a class's `tearDown`, and then the suite of all tests never ends.
    private static func read(output: Data, modules: [String]) -> Self {
        // Not anchored at the start: what a test printed without a line
        // break stands in front.
        let result = /Test Case '-\[([^ \]]+) ([^\]]+)\]' (?:started|(passed|failed|skipped) \([0-9.]+ seconds\))\.$/
        let allTests = #/Test Suite '(?:All|Selected) tests' (started|passed|failed) at/#
        var failing: Set<String> = []
        var isPartial = false
        var running: String?
        var isOpen = false
        for line in lines(of: output, holdingAnyOf: [testCase, testSuite]) {
            let text = ProcessRunner.text(of: line)
            guard let match = text.firstMatch(of: result) else {
                if running == nil, let word = text.firstMatch(of: allTests)?.1 {
                    isPartial = isPartial || (isOpen && word == "started")
                    isOpen = word == "started"
                }
                continue
            }
            let failed = match.3 == "failed"
            guard isOwn(match.1, modules: modules) else {
                isPartial = isPartial || failed
                continue
            }
            let name = "\(match.1)/\(match.2)"
            if match.3 == nil {
                isPartial = isPartial || running != nil
                running = name
            } else if running == name {
                running = nil
                if failed {
                    failing.insert(name)
                }
            } else {
                isPartial = true
            }
        }
        return Self(names: Array(failing), mayMissSome: isPartial || running != nil || isOpen)
    }

    /// Whether the class XCTest calls `name` can be one of `modules`' own:
    /// `Module.Class`; a runtime name, whose first number and name are the
    /// module's (`_TtCO6XTests4Nest5Inner`); or a name without a module, as
    /// an Objective-C class has.
    private static func isOwn(_ name: Substring, modules: [String]) -> Bool {
        if name.hasPrefix(runtimePrefix) {
            let path = name.dropFirst(runtimePrefix.count).drop { $0.isNumber == false }
            return modules.contains { path.hasPrefix("\($0.utf8.count)\($0)") }
        }
        return name.contains(".") == false || modules.contains { name.hasPrefix($0 + ".") }
    }

    /// The lines of `text` that hold one of `words`. Both sources can be
    /// megabytes long with few lines wanted, so the words are looked for as
    /// bytes, by Foundation's `range(of:)`: the standard library's `contains`
    /// takes seconds for them.
    private static func lines(of text: Data, holdingAnyOf words: [String]) -> [Data] {
        let wanted = words.map { Data($0.utf8) }
        return text.split(separator: UInt8(ascii: "\n")).filter { line in
            wanted.lazy.compactMap { line.range(of: $0) }.first != nil
        }
    }
}
