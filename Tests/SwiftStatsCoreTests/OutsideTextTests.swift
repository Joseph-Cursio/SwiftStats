//
//  OutsideTextTests.swift
//  SwiftStatsCoreTests
//
//  Text that others wrote, in the Markdown report: a failed tool's error
//  text in the collectors table, commits' subjects in the History tables
//  and compiler messages in the warnings tables. Each shows as it was
//  written, in code spans, where `<Int>` would otherwise vanish as an HTML
//  tag, `*value*` turn italic and a backtick open a span of its own.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Tool, git and compiler text in the Markdown report.
@Suite("Text from outside in reports")
struct OutsideTextTests {
    /// Text that Markdown would change in four ways.
    private static let text = "cannot convert Array<Int> to *value* [see `log`] a | b"
    /// `text` as a table's cell writes it.
    private static let cell = "``cannot convert Array<Int> to *value* [see `log`] a \\| b``"

    @Test("a failed tool's error text is one code span for each of its lines in the collectors table")
    func collectorReason() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let failure = ScanError.commandFailed("swiftlint lint", 1, Self.text + "\nsecond line")
        let status = AdapterResult.failed("swiftlint", error: failure, options: []).status
        let run = CollectorRunInfo(
            name: status.name,
            state: status.state,
            reason: status.reason,
            version: nil,
            identity: nil,
            identityLabel: nil,
            options: status.options,
            durationMilliseconds: 0
        )
        let report = SnapshotReport(
            snapshot: scanned.info.with(run: run),
            signals: [],
            thresholds: SignalThresholds(),
            scan: scanned.report
        )

        let markdown = MarkdownReport.render(report).components(separatedBy: "\n")

        let row = try #require(markdown.first { $0.hasPrefix("| swiftlint |") })
        #expect(row.hasSuffix(" | `swiftlint lint` exited with status 1: \(Self.cell)<br>`second line` |"))
    }

    @Test("the error of a tool's output that doesn't decode is in a code span")
    func unreadableOutput() throws {
        let error = #expect(throws: AdapterError.self) { try SwiftLintAdapter.decode(Data("{\"a\": 1}".utf8)) }
        let reason = try #require(error).description

        #expect(reason.hasPrefix("could not read swiftlint's output: `"))
        #expect(reason.hasSuffix("`"))
        #expect(reason.contains("Array<"))
    }

    @Test("a commit's subject is one code span in the History tables")
    func commitSubject() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write(["Sources/Lib/Lib.swift": "func one() -> Int { 1 }\n"])
        try repository.commit("Start", day: 0)
        try repository.write(["Sources/Lib/Lib.swift": "func one() -> Int { 2 }\n"])
        try repository.commit("Fix: " + Self.text, day: 1)

        let history = try repository.history()

        let row = try #require(MarkdownSignals.history(history, records: []).first { $0.contains("Fix: ") })
        #expect(row.contains(" | " + Self.cell.replacingOccurrences(of: "``cannot", with: "``Fix: cannot") + " | "))
    }

    @Test("a compiler's message is one code span in both warnings tables")
    func compilerMessage() throws {
        let warning = Finding(
            tool: WarningReader.tool,
            rule: "some_id",
            category: nil,
            kind: .defect,
            severity: "warning",
            message: Self.text,
            symbol: nil,
            locations: [FindingLocation(file: "A.swift", line: 1, column: 1, attachedTo: .file, owner: nil)]
        )
        var scan = try CoverageFixture.snapshot(commit: "c1").report
        scan.findings = [warning]

        let lines = MarkdownIndex.warnings(scan, build: try .sample(records: [], attachments: []))

        #expect(lines.contains("| some_id | — | 1 | \(Self.cell) |"))
        #expect(lines.contains("| A.swift:1 | some_id | \(Self.cell) |"))
    }
}
