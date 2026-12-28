//
//  MarkdownShortNamesTests.swift
//  SwiftStatsCoreTests
//
//  Where the Markdown reports shorten a long function name (issue 183):
//  beside the line it starts on, so in the signal tables, the coverage
//  section and the change-coupling pairs, whose lines come from the scan's
//  records. A family the snapshot no longer has is whole. A report with a
//  shortened name explains it, and the JSON keeps the whole name.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Markdown short names")
struct MarkdownShortNamesTests {
    /// The file the package holds.
    private static let file = "Sources/Lib/Lib.swift"
    /// The signature of its long initialiser.
    private static let signature = "init(mutations: [String], coverage: Double, coverageSkipped: Bool, "
        + "duration: Double, operators: [String], projectPath: String, reporter: String)"
    /// How Markdown shows it.
    private static let short = "Outcome::init(mutations:coverage:coverageSkipped:+4 more) …"

    /// A package with a long initialiser on line 2, a private property on
    /// line 3 and another on line 4, scanned.
    private static func scanned() throws -> ScannedSnapshot {
        let source = """
            struct Outcome {
                \(signature) {}
                private var ratio: Double { 1 }
                var total: Int { 2 }
            }

            """
        let package = try TemporaryPackage([file: source])
        defer { package.remove() }
        return try SnapshotHarness.scan(package, commit: "c1")
    }

    /// A pair of the families `first` and `second` of `file`.
    private static func pair(_ first: String, _ second: String) -> CouplingPair {
        CouplingPair(
            familyA: first,
            fileA: file,
            familyB: second,
            fileB: file,
            support: 3,
            changesA: 3,
            changesB: 3
        )
    }

    /// A signal with one item, `subject` on `line`.
    private static func signal(_ subject: String, line: Int) -> SignalResult {
        let draft = SignalItem.Draft(subject: subject, file: file, line: line)
        let item = SignalItem(draft, rank: 1, score: 1, member: true)
        return SignalResult(name: .hotspot, leftOut: nil, rule: "", candidates: 1, items: [item])
    }

    @Test("overloads with the same labels show one short name and their own lines; without a line a name is whole")
    func overloads() {
        let key = { (type: String) in "Lib::T::func f(_: \(String(repeating: type, count: 120)))" }

        #expect(MarkdownSignals.display(key("A"), file: Self.file, line: 3) == "`T::func f(_:) …` (\(Self.file):3)")
        #expect(MarkdownSignals.display(key("B"), file: Self.file, line: 9) == "`T::func f(_:) …` (\(Self.file):9)")
        #expect(MarkdownSignals.display(key("A"), file: Self.file, line: nil)
            == "`\(key("A").dropFirst("Lib::".count))` (\(Self.file))")
    }

    @Test("""
        change coupling shows the line each family starts on, a private property's too, and a family the snapshot \
        no longer has whole, without one
        """)
    func changeCoupling() throws {
        let records = try Self.scanned().report.records
        let families = FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) }).map(\.id)
        let long = try #require(families.first { $0.contains("init(") })
        let ratio = try #require(families.first { $0.contains("var ratio") })
        let total = try #require(families.first { $0.contains("var total") })
        let gone = "Lib::Gone::" + Self.signature
        let shell = try IndexStoreSamples.history(commit: "c1")
        let history = HistoryReport(
            commit: shell.commit,
            date: shell.date,
            windowDays: shell.windowDays,
            windowStart: shell.windowStart,
            mergeStyle: shell.mergeStyle,
            commits: shell.commits,
            windowCommits: shell.windowCommits,
            commitLog: [],
            fixCommits: [],
            revertCommits: [],
            sweepCommits: [],
            families: [],
            coupling: [Self.pair(long, total), Self.pair(ratio, gone)],
            warnings: []
        )

        let rows = MarkdownSignals.history(history, records: records).filter { $0.hasSuffix("| 3 | 3 / 3 |") }

        #expect(ratio.contains(" @ " + Self.file))
        #expect(rows == [
            "| `\(Self.short)` (\(Self.file):2) | `Outcome::var total: Int` (\(Self.file):4) | 3 | 3 / 3 |",
            "| `Outcome::var ratio: Double` (\(Self.file):3) | `Gone::\(Self.signature)` (\(Self.file)) | 3 | 3 / 3 |"
        ])
    }

    @Test("a member function only a started program ran is shortened, though its name keeps the module")
    func startedPrograms() throws {
        let scanned = try Self.scanned()
        let record = try #require(scanned.report.records.first { $0.key.contains("init(") })
        let coverage = CoverageReport(
            records: [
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
            ],
            attachments: [],
            unmapped: [],
            dropped: CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 0),
            bundles: ["LibTests"],
            tests: "passed",
            saturated: [],
            files: []
        )
        let changed = CoverageSnapshots.replacing(
            scanned,
            git: scanned.info.git,
            coverage: coverage,
            run: CoverageSnapshots.ran(options: [])
        )

        let row = "| \(Self.file) | 2 | `Lib::\(Self.short)` | 0/1 (0%) |"
        #expect(MarkdownCoverage.render(changed.report).contains(row))
    }

    @Test("report and top explain a shortened name, under the header and after the table, and only when there is one")
    func note() throws {
        let scanned = try Self.scanned()
        let long = Self.signal("Lib::Outcome::" + Self.signature, line: 2)
        let plain = Self.signal("Lib::Outcome::var total: Int", line: 4)
        let report = { (signal: SignalResult) in
            let made = SnapshotReport(
                snapshot: scanned.info,
                signals: [signal],
                thresholds: SignalThresholds(),
                scan: scanned.report
            )
            return MarkdownReport.render(made).components(separatedBy: "\n")
        }
        let top = { (signal: SignalResult) in MarkdownSignals.top(signal, limit: 5).components(separatedBy: "\n") }
        let note = "A function name ending in `…` is shortened: parameter types, effects and result are left out, and "
            + "`+N more` counts further parameters. The JSON has the whole name."

        let lines = report(long)
        let signals = try #require(lines.firstIndex(of: "## Signals"))
        #expect(lines[signals - 2] == note)
        #expect(lines.contains { $0.contains("`\(Self.short)` (\(Self.file):2)") })
        #expect(report(plain).contains(note) == false)
        #expect(Array(top(long).suffix(3)) == ["", note, ""])
        #expect(top(plain).contains(note) == false)
    }

    @Test("the JSON has the whole name")
    func json() throws {
        let subject = "Lib::Outcome::" + Self.signature
        let data = try ScanReportEncoder.encode(Self.signal(subject, line: 2))

        #expect(String(bytes: data, encoding: .utf8)?.contains("\"\(subject)\"") == true)
    }
}
