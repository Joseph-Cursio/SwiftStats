//
//  StoreSampleBase.swift
//  SwiftStatsCoreTests
//
//  The Samples a store round-trip case is made from (design §4.5, P12.4;
//  U4: the slim store tier, no snapshot generator): the small library of
//  `IndexStoreSamples` (two functions and a test) scanned once, and every
//  block the store keeps as rows, each from the Samples that cover its
//  table's nullable columns: `StoreRowSamples`' property candidates,
//  clone classes and law checks; `CoverageSamples.stored()`, hand-made
//  coverage with saturated counts and unsorted unmapped entries;
//  `MutationCarrySamples.results()`, the Coverage fixture's recorded
//  SwiftMutator run as a scan maps it; and `IndexStoreSamples`' build,
//  index and dead-code blocks, type-check totals and history with
//  change-coupling pairs, given a commit log of three commits and each
//  record's family history, two of the commits changing it. The blocks are
//  taken as the Samples write them, not passed through the rows, so
//  normalising them has work to do. A case's snapshot attaches the blocks
//  it saves to the scan as a scan attaches them (`ScanReport.with`), each
//  collector's run ran, the history's with git's identity as a scan's.
//

import Foundation
@testable import SwiftStatsCore

/// The scan and the Samples' blocks a store round-trip case is made from.
struct StoreSampleBase: Sendable {
    /// The names the kept mutants are killed by, in turn: a decomposed and
    /// a precomposed é (canonically equal, different bytes), Japanese, an
    /// emoji, a line break, quotes with a comma, a backslash, a NUL, a byte
    /// order mark and a line separator. `killedBy` is user text that may
    /// hold any character (`RowJSON`'s header).
    static let killers = [
        "te\u{301}st()", "t\u{E9}st()", "\u{30C6}\u{30B9}\u{30C8}()", "\u{1F9EA} check()", "line\nbreak()",
        "quote \"and\", comma()", "back\\slash()", "nul\u{0}()", "\u{FEFF}bom()", "\u{2028}separator()"
    ]
    /// How many killers a kept mutant that some test killed gets.
    static let killersPerMutant = 2
    /// The commit the scan is taken at.
    static let commit = "c1"
    /// The version the history's git gives (`git --version`).
    static let gitVersion = "git version 2.50.1"
    /// What the family histories' counts are set apart by, so a column
    /// read back into another shows.
    static let countsApart = (
        allChanges: 10, allFixes: 20, reverts: 30, repeatedFixes: 40, testChanges: 50, anyTestChanges: 60
    )
    /// The history's commit log, newest first: a fix, a sweep and a plain
    /// commit.
    static let commitLog = [
        HistoryLogEntry(hash: "c1", date: "2027-01-14T08:00:00Z", sweep: false, fix: true),
        HistoryLogEntry(hash: "b2", date: "2027-01-10T08:00:00Z", sweep: true, fix: false),
        HistoryLogEntry(hash: "a3", date: "2027-01-05T08:00:00Z", sweep: false, fix: false)
    ]

    /// The library scanned with no tools: no blocks, no history.
    let plain: ScannedSnapshot
    /// `StoreRowSamples`' property candidates.
    let properties: PropertyReport
    /// `StoreRowSamples`' clone classes.
    let clones: CloneReport
    /// `StoreRowSamples`' law checks.
    let laws: LawReport
    /// `CoverageSamples`' hand-made coverage.
    let coverage: CoverageReport
    /// `MutationCarrySamples`' recorded run, as the rows hold it.
    let mutation: MutationReport
    /// `IndexStoreSamples`' build block.
    let build: BuildReport
    /// `IndexStoreSamples`' type-check totals.
    let totals: TypeCheckTotals
    /// `IndexStoreSamples`' index block, listing the library's records.
    let index: IndexReport
    /// `IndexStoreSamples`' dead-code block.
    let deadCode: DeadCodeReport
    /// `IndexStoreSamples`' history, holding two coupling pairs, with
    /// `commitLog` and each record's family history (`familyHistory`).
    let history: HistoryReport

    /// How many records the scan holds: a case keeps any subset of them.
    var recordCount: Int {
        plain.report.records.count
    }

    /// The base: the library scanned once, and the Samples' blocks.
    static func make() throws -> Self {
        let package = try TemporaryPackage(IndexStoreSamples.files)
        defer { package.remove() }
        let scanned = try SnapshotHarness.scan(package, commit: commit)
        let shell = try StoreRowSamples.report(scanned.report, records: scanned.report.records)
        guard let candidates = shell.properties, let classes = shell.clones else {
            throw StoreError.corruptReport("StoreRowSamples gave no candidates or clones")
        }
        return Self(
            plain: scanned,
            properties: candidates,
            clones: classes,
            laws: shell.laws,
            coverage: try CoverageSamples.stored(),
            mutation: try MutationCarrySamples.results(),
            build: try IndexStoreSamples.build(),
            totals: IndexStoreSamples.typeCheckTotals,
            index: try IndexStoreSamples.index(records: scanned.report.records),
            deadCode: try IndexStoreSamples.deadCode(),
            history: withFamilies(try IndexStoreSamples.history(commit: commit), records: scanned.report.records)
        )
    }

    /// The history of the record at `position`, `record`: changed by every
    /// commit of `commitLog` but the one at `position`, in log order, its
    /// counts and scores apart so a column read into another shows.
    static func familyHistory(of record: FunctionRecord, at position: Int) -> FamilyHistory {
        let ordinals = commitLog.indices.filter { $0 != position % commitLog.count }
        let fixes = ordinals.filter { commitLog[$0].fix }.count
        return FamilyHistory(
            family: record.key,
            file: record.file,
            line: record.range.start.line,
            generated: false,
            changes: ordinals.count,
            sweepChanges: ordinals.filter { commitLog[$0].sweep }.count,
            allChanges: ordinals.count + Self.countsApart.allChanges,
            fixes: fixes,
            allFixes: fixes + Self.countsApart.allFixes,
            fixScore: Double(fixes + position) / Double(commitLog.count),
            fixRate: Double(fixes) / Double(ordinals.count),
            reverts: position + Self.countsApart.reverts,
            repeatedFixes: position + Self.countsApart.repeatedFixes,
            testChanges: position + Self.countsApart.testChanges,
            anyTestChanges: position + Self.countsApart.anyTestChanges,
            hasTests: ordinals.contains(0),
            firstSeen: commitLog[ordinals.last ?? 0].date,
            lastChanged: commitLog[ordinals.first ?? 0].date,
            tracedBy: .key,
            changedBy: CommitOrdinals(ordinals)
        )
    }

    /// `history` with `commitLog` and the family history of each of
    /// `records`.
    static func withFamilies(_ history: HistoryReport, records: [FunctionRecord]) -> HistoryReport {
        HistoryReport(
            commit: history.commit,
            date: history.date,
            windowDays: history.windowDays,
            windowStart: history.windowStart,
            mergeStyle: history.mergeStyle,
            commits: history.commits,
            windowCommits: history.windowCommits,
            commitLog: commitLog,
            fixCommits: history.fixCommits,
            revertCommits: history.revertCommits,
            sweepCommits: history.sweepCommits,
            families: records.enumerated().map { familyHistory(of: $0.element, at: $0.offset) },
            coupling: history.coupling,
            warnings: history.warnings
        )
    }

    /// The run of collector `name` that ran: the T1 collectors' as
    /// `IndexStoreSamples` records them, coverage's and SwiftMutator's as
    /// their snapshot builders do, the history's as a scan records it
    /// (`HistoryRun`), its identity `gitVersion`'s, so a diff compares it.
    static func ran(_ name: String) -> CollectorRunInfo {
        switch name {
        case CoverageAdapter.name:
            CoverageSnapshots.ran(options: ["tests: failing"])

        case MutationAdapter.name:
            MutationSnapshots.ran(identity: MutationSnapshots.identity)

        case HistoryCollector.name:
            HistoryRun(gitVersion: gitVersion, milliseconds: 0).info(
                CollectorStatus(name: name, state: .ran, version: gitVersion, reason: nil, options: [])
            )

        default:
            IndexStoreSamples.run(name, .ran)
        }
    }

    /// The snapshot `input` decides: the kept records in their order, with
    /// the M4 facts when saved, and each saved block attached as a scan
    /// attaches it, its collector's run ran.
    func snapshot(for input: StoreCase) -> ScannedSnapshot {
        let kept = plain.report.records.enumerated().filter { input.keeps(record: $0.offset) }.map(\.element)
        let records = input.recordsReversed ? kept.reversed() : kept
        var report = rebuilt(records: records, facts: input.saves(.rowFacts))
        var info = plain.info
        let ranStatus = { (name: String) -> CollectorStatus in
            info = info.with(run: Self.ran(name))
            return Self.ran(name).status
        }
        if input.saves(.build) {
            let timings = build(for: input, records: records)
            report = report.with(build: timings, totals: totals, status: ranStatus(BuildAdapter.name))
        }
        if input.saves(.index) {
            report = report.with(index: index(for: input, records: records), status: ranStatus(IndexAdapter.name))
        }
        if input.saves(.deadCode) {
            report = report.with(deadCode: deadCode(for: input), status: ranStatus(PeripheryAdapter.name))
        }
        if input.saves(.history) {
            let saved = history(for: input, records: records)
            report = report.with(history: saved, status: ranStatus(HistoryCollector.name))
        }
        if input.saves(.coverage) {
            report = report.with(coverage: coverage(for: input), status: ranStatus(CoverageAdapter.name), warnings: [])
        }
        if input.saves(.mutation) {
            report = report.with(mutation: mutation(for: input), status: ranStatus(MutationAdapter.name), warnings: [])
        }
        return ScannedSnapshot(info: info, report: report)
    }

    /// The plain scan's report with `records`, and with the M4 facts when
    /// `facts` says so, else none and the scan's own law report.
    private func rebuilt(records: [FunctionRecord], facts: Bool) -> ScanReport {
        let old = plain.report
        return ScanReport(
            schemaVersion: old.schemaVersion,
            tool: old.tool,
            metrics: old.metrics,
            package: old.package,
            configuration: old.configuration,
            targets: old.targets,
            records: records,
            types: old.types,
            files: old.files,
            rollups: old.rollups,
            sitrep: old.sitrep,
            collectors: old.collectors,
            findings: old.findings,
            tests: old.tests,
            dependencies: old.dependencies,
            warnings: old.warnings,
            effects: old.effects,
            properties: facts ? properties : nil,
            clones: facts ? clones : nil,
            laws: facts ? laws : old.laws,
            coverage: nil,
            mutation: nil
        )
    }
}
