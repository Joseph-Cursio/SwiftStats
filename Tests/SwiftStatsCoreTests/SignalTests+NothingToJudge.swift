//
//  SignalTests+NothingToJudge.swift
//  SwiftStatsCoreTests
//
//  The history signals when their list could only be empty (PRD §8, issue
//  183): tests not keeping up in a package without tests, or whose tests
//  the history doesn't see (issue 180), and all five in a package that
//  isn't committed. Each says so instead of showing 0
//  members, which means it looked and found nothing. First, how the
//  engine leaves such a signal out.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The history signals with nothing to judge.
extension SignalTests {
    /// The signals computed from history alone.
    private static let historySignals: [SignalName] = [
        .hotspot, .bugProne, .unstableFixes, .testsNotKeepingUp, .safeToLeave
    ]
    /// The reason in a package without tests.
    private static let noTests = "the scan found no tests in the package"
    /// The day of the first change in the window, half a year after the
    /// code is added.
    private static let firstChange = 200

    /// `busy`, with a branch, as step `step` leaves it.
    private static func busy(_ step: Int) -> String {
        "func busy(_ value: Int) -> Int {\n    if value > \(step) { return 1 }\n    return 0\n}\n"
    }

    /// The signals, by name, of a repository where `busy` is added and then
    /// changed by `changes` commits in the window, the first a fix, beside
    /// `calm`, unchanged since before it, and `others`.
    private static func signals(changes: Int, others: [String: String]) throws -> [SignalName: SignalResult] {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let calm = "func calm(_ value: Int) -> Int {\n    if value > 0 { return 1 }\n    return 0\n}\n"
        try repository.write(others.merging(["Sources/Lib/Busy.swift": busy(0), "Sources/Lib/Calm.swift": calm]) { $1 })
        try repository.commit("Add the code", day: 0)
        for step in 0..<changes {
            try repository.write(["Sources/Lib/Busy.swift": busy(step + 1)])
            try repository.commit(step == 0 ? "Fix busy" : "Tweak busy, \(step)", day: firstChange + step)
        }
        let workspace = try repository.workspace()
        return byName(try workspace.signals(id: try workspace.scanWorkingTree().id))
    }

    /// `signals` by name.
    private static func byName(_ signals: [SignalResult]) -> [SignalName: SignalResult] {
        Dictionary(uniqueKeysWithValues: signals.map { ($0.name, $0) })
    }

    @Test("a signal that scored nothing is left out when it says why, with its rule and pool; one that scored isn't")
    func nothingScored() {
        let draft = SignalItem.Draft(subject: "Lib::func one()", file: "Sources/Lib/A.swift", line: 1)
        let result = { (scored: [SignalScore], unjudged: String?) in
            let computation = SignalComputation(rule: "rule", candidates: 10, scored: scored, unjudged: unjudged)
            return SignalEngine.result(.safeToLeave, computation, thresholds: SignalThresholds())
        }
        let empty = result([], "no function can be judged")
        let listed = result([SignalScore(draft, score: 1)], "no function can be judged")

        #expect(empty.leftOut == "no function can be judged")
        #expect(empty.rule == "rule" && empty.candidates == 10 && empty.items.isEmpty)
        #expect(listed.leftOut == nil && listed.members.count == 1)
        #expect(result([], nil).leftOut == nil)
    }

    @Test("without tests, tests not keeping up is left out, however few changes there are, and the others aren't")
    func noTests() throws {
        let often = try Self.signals(changes: 3, others: [:])
        let once = try Self.signals(changes: 1, others: [:])

        #expect(often[.testsNotKeepingUp]?.leftOut == Self.noTests)
        #expect(often[.testsNotKeepingUp]?.candidates == 2)
        #expect(once[.testsNotKeepingUp]?.leftOut == Self.noTests)
        #expect(often[.hotspot]?.members.map(\.subject) == ["Lib::func busy(_: Int) -> Int"])
        #expect(often[.bugProne]?.members.map(\.subject) == ["Lib::func busy(_: Int) -> Int"])
        #expect(often[.safeToLeave]?.members.map(\.subject) == ["Lib::func calm(_: Int) -> Int"])
        #expect(often[.unstableFixes]?.leftOut == nil && often[.unstableFixes]?.items.isEmpty == true)
    }

    @Test("""
        with tests, tests not keeping up lists an often-changed function that no test file is named for, and lists \
        none when nothing changed often
        """)
    func noTestFileByName() throws {
        let others = ["Tests/LibTests/OtherTests.swift": "func testOther() {}\n"]
        let often = try Self.signals(changes: 3, others: others)
        let twice = try Self.signals(changes: 2, others: others)

        #expect(often[.testsNotKeepingUp]?.leftOut == nil)
        #expect(often[.testsNotKeepingUp]?.members.map(\.subject) == ["Lib::func busy(_: Int) -> Int"])
        #expect(often[.testsNotKeepingUp]?.items.first?.history?.anyTestChanges == 0)
        #expect(twice[.testsNotKeepingUp]?.leftOut == nil)
        #expect(twice[.testsNotKeepingUp]?.items.isEmpty == true)
    }

    @Test("tests that aren't committed leave tests not keeping up out, and no other signal; committed, they don't")
    func testsNotCommitted() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        for step in 0..<5 {
            try repository.write(["Sources/Lib/Busy.swift": Self.busy(step)])
            try repository.commit("Change busy, \(step)", day: step)
        }
        try repository.write(["Tests/LibTests/BusyTests.swift": "func testBusy() {}\n"])
        let workspace = try repository.workspace()

        let before = Self.byName(try workspace.signals(id: try workspace.scanWorkingTree().id))
        try repository.commit("Add the test", day: 5)
        let after = Self.byName(try workspace.signals(id: try workspace.scanWorkingTree().id))

        #expect(before[.testsNotKeepingUp]?.leftOut
            == "none of the package's tests has a history, as when they aren't committed yet or are in a submodule")
        #expect(before[.testsNotKeepingUp]?.items.isEmpty == true)
        #expect(before[.testsNotKeepingUp]?.candidates == 1)
        #expect(before[.hotspot]?.leftOut == nil && before[.hotspot]?.members.isEmpty == false)
        #expect(after[.testsNotKeepingUp]?.leftOut == nil)
        #expect(after[.testsNotKeepingUp]?.members.map(\.subject) == ["Lib::func busy(_: Int) -> Int"])
    }

    @Test("a package folder that isn't committed leaves every history signal out; once committed, none is")
    func notCommitted() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write(["Sources/Outer/Outer.swift": "func outer() {}\n"])
        try repository.commit("Add the outer package", day: 0)
        try repository.write([
            "Packages/Inner/Package.swift": "// swift-tools-version: 6.0\n",
            "Packages/Inner/Sources/Inner/Inner.swift": Self.busy(0),
            "Packages/Inner/Tests/InnerTests/InnerTests.swift": "func testInner() {}\n"
        ])
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.root.appendingPathComponent("Packages/Inner"),
            configurationFile: nil,
            storeOverride: repository.root.appendingPathComponent(".git/stats.sqlite").path,
            build: SnapshotHarness.build,
            describer: HistoryRepository.DiskDescriber(),
            tools: SnapshotHarness.noTools
        )

        let before = Self.byName(try workspace.signals(id: try workspace.scanWorkingTree().id))
        try repository.commit("Add the inner package", day: 1)
        let after = Self.byName(try workspace.signals(id: try workspace.scanWorkingTree().id))

        for name in Self.historySignals {
            #expect(before[name]?.leftOut
                == "none of the package's production functions outside generated files has a history, as when "
                + "they aren't committed yet", "\(name)")
            #expect(after[name]?.leftOut == nil, "\(name)")
        }
    }

    @Test("""
        a committed test, or a committed generated file, doesn't make up for production functions that \
        aren't committed
        """)
    func onlyTestsCommitted() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            "Package.swift": "// swift-tools-version: 6.0\n",
            "Sources/Inner/Generated/Made.swift": "func made() {}\n",
            "Tests/InnerTests/InnerTests.swift": "func testInner() {}\n"
        ])
        try repository.commit("Start the package", day: 0)
        try repository.write(["Sources/Inner/Inner.swift": Self.busy(0)])
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: repository.root.appendingPathComponent(".git/stats.sqlite").path,
            build: SnapshotHarness.build,
            describer: HistoryRepository.DiskDescriber(),
            tools: SnapshotHarness.noTools
        )

        let signals = Self.byName(try workspace.signals(id: try workspace.scanWorkingTree().id))

        for name in Self.historySignals {
            let reason = signals[name]?.leftOut ?? ""
            #expect(reason.hasPrefix("none of the package's production functions outside"), "\(name)")
        }
    }

    @Test("report and top print the reason and not 0 members, and the JSON keeps the pool")
    func rendering() throws {
        let signal = try #require(try Self.signals(changes: 3, others: [:])[.testsNotKeepingUp])

        let section = MarkdownSignals.render([signal], history: nil)
        let top = MarkdownSignals.top(signal, limit: 5)
        let json = String(bytes: try ScanReportEncoder.encode(signal), encoding: .utf8) ?? ""

        #expect(section == ["", "### Tests not keeping up", "", "Left out: \(Self.noTests)."])
        #expect(top == "# Tests not keeping up\n\nLeft out: \(Self.noTests).\n")
        #expect(json.contains("\"candidates\" : 2") || json.contains("\"candidates\":2"))
    }
}
