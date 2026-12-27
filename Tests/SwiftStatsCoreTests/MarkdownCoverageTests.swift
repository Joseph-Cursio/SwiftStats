//
//  MarkdownCoverageTests.swift
//  SwiftStatsCoreTests
//
//  The report's Coverage section (PRD §7.8, M5): the Coverage fixture's
//  recorded run as the section shows it, and a carried run of failing
//  tests with saturated counts and more unmapped entries than it lists.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Markdown coverage")
struct MarkdownCoverageTests {
    /// The section's part on what only started programs ran, when the
    /// fixture's records that `isRan` picks are marked so.
    private static func startedPrograms(_ isRan: (CoverageRecord) -> Bool) throws -> [String] {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let report = try #require(scanned.report.coverage)
        let marked = CoverageReport(
            records: report.records.map { record in
                CoverageRecord(
                    key: record.key,
                    lines: record.lines,
                    regions: record.regions,
                    testTargets: record.testTargets,
                    reason: record.reason,
                    link: record.link,
                    linkedTests: record.linkedTests,
                    directTests: record.directTests,
                    inStartedPrograms: isRan(record) ? .ran : nil
                )
            },
            attachments: report.attachments,
            unmapped: report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )
        let changed = CoverageSnapshots.replacing(
            scanned,
            git: scanned.info.git,
            coverage: marked,
            run: CoverageSnapshots.ran(options: [])
        )
        let lines = MarkdownCoverage.render(changed.report)
        guard let start = lines.firstIndex(where: { $0.hasPrefix("Functions that only a program") }) else {
            return []
        }
        return Array(lines[start...].prefix { $0.hasPrefix("Public functions") == false })
    }

    @Test("the section shows status, bundles, scopes, functions without data, public functions and unmapped entries")
    func fixture() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")

        let lines = MarkdownCoverage.render(scanned.report)

        #expect(lines == [
            "Status: tests passed.",
            "Test bundles: `ProbeTests`, `SwiftTestKitTests`.",
            "",
            "|  | Lines | Regions | Functions with data | Executed | No data |",
            "| --- | --- | --- | --- | --- | --- |",
            "| production | 69/87 (79.31%) | 42/59 (71.19%) | 37 | 28 | 2 |",
            "| Exe | 3/7 (42.86%) | 1/6 (16.67%) | 2 | 1 | 0 |",
            "| Probe | 66/80 (82.50%) | 41/53 (77.36%) | 35 | 27 | 1 |",
            "| Unlinked | no data | no data | 0 | 0 | 1 |",
            "",
            "Per-function coverage is a separate, partial view: functions need not add up to the totals above, "
                + "which also count code outside functions.",
            "",
            "Functions with no coverage data: 2 (1 no coverage data; 1 not linked into any test bundle).",
            "",
            "Public functions (heuristic, by name: the test's target ran it and the test, or a test helper it calls, "
                + "calls it with fitting labels or reads it (a subscript: names its type)):",
            "",
            "|  | Public | With coverage | Linked | Unlinked | Reached generically | Extension members | "
                + "Linked tests (median / p90 / max) |",
            "| --- | --- | --- | --- | --- | --- | --- | --- |",
            "| production | 33 | 31 | 23 | 8 | 0 | 0 | 1 / 1 / 2 |",
            "| Exe | 0 | 0 | 0 | 0 | 0 | 0 | — / — / — |",
            "| Probe | 32 | 31 | 23 | 8 | 0 | 0 | 1 / 1 / 2 |",
            "| Unlinked | 1 | 0 | 0 | 0 | 0 | 0 | — / — / — |",
            "",
            "No saturated counts.",
            "",
            "Files left out by design: 2 build products and dependencies, 0 outside the package, 4 test files, "
                + "1 in other packages, 0 not Swift.",
            "",
            "Unmapped entries: 1.",
            "",
            "| File | Lines | Count | Function | Reason |",
            "| --- | --- | --- | --- | --- |",
            "| Sources/Probe/Excluded.swift | 2–4 | 1 | `Probe.excludedHelper() -> Swift.Int` | excluded |"
        ])
    }

    @Test("a carried run of failing tests says so, counts saturated lines, and lists the first 50 unmapped entries")
    func carriedFailing() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let report = try #require(scanned.report.coverage)
        let entry = try #require(report.unmapped.first)
        let failing = CoverageReport(
            records: report.records,
            attachments: report.attachments,
            unmapped: Array(repeating: entry, count: MarkdownCoverage.listedUnmapped + 1),
            dropped: report.dropped,
            bundles: report.bundles,
            tests: "failing",
            saturated: [
                CoverageSaturation(file: "Sources/Probe/Counter.swift", line: 11),
                CoverageSaturation(file: "Sources/Probe/Counter.swift", line: 16)
            ],
            files: report.files
        )
        let reason = "tests failing (swift test exited 1); coverage merged from the test processes' profiles"
        let run = CollectorRunInfo(
            name: CoverageAdapter.name,
            state: .ran,
            reason: CoverageCarry.carriedPrefix + "2026-11-01T10:00:00Z; " + reason,
            version: "LLVM version 21.0.0",
            identity: "swift:test swift",
            identityLabel: nil,
            options: [],
            durationMilliseconds: 0
        )
        let carried = CoverageSnapshots.replacing(scanned, git: scanned.info.git, coverage: failing, run: run)

        let lines = MarkdownCoverage.render(carried.report)

        #expect(Array(lines.prefix(3)) == [
            "Status: \(reason).",
            "Carried from the scan of 2026-11-01T10:00:00Z: the tree and its functions' lines are unchanged since.",
            "Test bundles: `ProbeTests`, `SwiftTestKitTests`."
        ])
        #expect(lines.contains("Saturated counts: 2 lines in 1 files, read as covered (parallel tests lose counter "
            + "updates, so counts can vary between runs)."))
        #expect(lines.contains("Unmapped entries: 51."))
        let listed = lines.filter { $0.hasPrefix("| Sources/Probe/Excluded.swift |") }
        #expect(listed.count == MarkdownCoverage.listedUnmapped)
        #expect(lines.last == "1 more in the JSON report.")
    }

    @Test("the functions no test ran and a started program did are counted and listed by place, with their lines")
    func startedPrograms() throws {
        // Every record but a subscript whose accessors carry its coverage.
        let lines = try Self.startedPrograms { $0.lines != nil || $0.reason != nil }

        #expect(lines == [
            "Functions that only a program the tests started, or a dynamic library they loaded, ran: 11. They don't "
                + "count as covered, since what it wrote doesn't say which test ran it, or whether it was built from "
                + "this code.",
            "",
            "| File | Line | Function | Lines run by the tests themselves |",
            "| --- | --- | --- | --- |",
            "| Sources/Exe/main.swift | 2 | `Exe::<top-level code>` | 0/2 (0%) |",
            "| Sources/Probe/Accessors.swift | 6 | `Probe::Box::var both: Int { set }` | 0/1 (0%) |",
            "| Sources/Probe/Accessors.swift | 14 | `Probe::Box::subscript(_: Int) -> Int / { set }` | 0/1 (0%) |",
            "| Sources/Probe/Counter.swift | 31 | `Probe::func neverCalled() -> Int` | 0/3 (0%) |",
            "| Sources/Probe/Nested.swift | 3 | `Probe::func outer(_: Bool) -> Int / func inner(_: Int) -> Int` "
                + "| 0/3 (0%) |",
            "| Sources/Probe/Nested.swift | 14 | `Probe::func sameLine() -> Int / func one() -> Int` | 0/1 (0%) |",
            "| Sources/Probe/Overloads.swift | 7 | `Probe::func describe(_: String) -> String` | 0/3 (0%) |",
            "| Sources/Probe/Overloads.swift | 16 | `Probe::func mode() -> String #if !(DEBUG)` | no data |",
            "| Sources/Probe/Secrets.swift | 8 | `Probe::func secondSecret() -> Int` | 0/3 (0%) |",
            "| Sources/Probe/Wrappers.swift | 9 | `Probe::Clamped::var wrappedValue: Int { set }` | 0/1 (0%) |",
            "| Sources/Unlinked/Unlinked.swift | 2 | `Unlinked::func unlinked() -> Int` | no data |",
            ""
        ])
        #expect(try Self.startedPrograms { $0.testTargets.isEmpty == false }.isEmpty)
    }

    @Test("the first 50 of them are listed, and the rest are said to be in the JSON report")
    func manyStartedPrograms() throws {
        let count = MarkdownCoverage.listedInProgram + 1
        let source = (1...count).map { "func f\($0)() {}\n" }.joined()
        let package = try TemporaryPackage(["Sources/Lib/Lib.swift": source])
        defer { package.remove() }
        let scanned = try SnapshotHarness.scan(package, commit: "c1", build: SnapshotHarness.build, tools: .nowhere)
        let coverage = CoverageReport(
            records: scanned.report.records.map { record in
                CoverageRecord(
                    key: record.key,
                    lines: CoverageTally(covered: 0, total: 1),
                    regions: CoverageTally(covered: 0, total: 1),
                    testTargets: [],
                    reason: nil,
                    link: nil,
                    linkedTests: nil,
                    inStartedPrograms: .ran
                )
            },
            attachments: [],
            unmapped: [],
            dropped: CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 0),
            bundles: ["LibTests"],
            tests: "passed",
            saturated: [],
            files: []
        )
        let covered = CoverageSnapshots.replacing(
            scanned,
            git: scanned.info.git,
            coverage: coverage,
            run: CoverageSnapshots.ran(options: [])
        )

        let lines = MarkdownCoverage.render(covered.report)

        #expect(lines.contains { $0.contains("they loaded, ran: \(count). ") })
        // By line, not by name: f2 before f10.
        #expect(lines.filter { $0.hasPrefix("| Sources/Lib/Lib.swift |") }.map { $0.split(separator: "|")[1] }
            == (1..<count).map { " \($0) " })
        #expect(lines.contains("1 more in the JSON report (`inStartedPrograms`)."))
    }
}
