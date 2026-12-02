//
//  IndexCarryBase.swift
//  SwiftStatsCoreTests
//
//  The held snapshot and the rescan the index carry model perturbs (design
//  §5.1), from the samples the index carry tests use: the small package of
//  `IndexCarrySamples` (a type whose method holds a local function, a free
//  function and a test) with five files added, so that each perturbation
//  of the catalogue has a record, a type or a file of its own (four more
//  free functions; a type with a computed property's accessors and a
//  method, a file-scoped type with a method and an empty file-scoped type
//  declared after it but before it by name, in one file; two files
//  holding no declaration; a second test), scanned once, held with the
//  hand-made build, index and dead-code blocks made the scan's own
//  (`IndexCarrySamples.held`: the index listing every record and the
//  scan's file hashes, a `swiftc` finding, a warning describing the
//  results; the build's timing of a function the package lacks given to
//  its first record, as a build maps timings only to records) and a
//  warning of another collector, and rescanned a day later
//  by a scan whose build didn't run, at the same commit `c1`, on a clean
//  tree or over the same uncommitted changes. The held results are what
//  the store reads back for a rescan (`HeldIndex`'s header, `hold`): where
//  the snapshot stood in git, its `build`, `index` and `periphery` runs,
//  the three blocks, each roll-up scope's type-check total, the `swiftc`
//  findings and the warnings describing the results, every record of
//  every role with its full span, family and owning type, every type
//  record with its span, and every scanned file's hash. A base carries:
//  nothing it compares differs.
//

import Foundation
@testable import SwiftStatsCore

/// A held snapshot with T1 results and a rescan of the same tree.
struct IndexCarryBase: Sendable {
    /// The tree both scans saw: a clean tree at `c1`, or uncommitted
    /// changes at `c1` hashed `aaa`, as for the other carries.
    typealias Tree = CoverageCarryBase.Tree

    /// Which of H's readers ran, as a set of held-side commands leaves
    /// them: the carry compares a reader's rules only when it ran, and the
    /// family references and file hashes are the index's only when it ran
    /// (`IndexCarry`'s header: "a reader that was skipped or failed has
    /// none to compare"; `HeldIndex.files`: "the index's hashes ..., or,
    /// when the index didn't run, the scan's").
    struct HeldView: Hashable, Sendable {
        /// Whether H's `index` run ran.
        let indexRan: Bool
        /// Whether H's `periphery` run ran.
        let peripheryRan: Bool
    }

    /// Why the bases couldn't be built.
    enum Failure: Error {
        /// The held snapshot held no T1 results to read back.
        case nothingHeld
    }

    /// The library's first file, `IndexCarrySamples`' own.
    static let libFile = IndexCarrySamples.libPath
    /// The file of four free functions.
    static let moreFile = "Sources/Lib/More.swift"
    /// The file of a type with accessors and two file-scoped types,
    /// `Hidden` and, after it, `Beta`.
    static let shapesFile = "Sources/Lib/Shapes.swift"
    /// A file holding no declaration.
    static let emptyFile = "Sources/Lib/Empty.swift"
    /// A second file holding no declaration, before `emptyFile` by path.
    static let blankFile = "Sources/Lib/Blank.swift"
    /// The files added to `IndexCarrySamples`' package.
    static let files = [
        moreFile: """
            func alpha() -> Int { 1 }

            func beta() -> Int { 2 }

            func gamma() -> Int { 3 }

            func delta(_ value: Int) -> Int { value }

            """,
        shapesFile: """
            struct Alpha {
                var size: Int {
                    get { 1 }
                    set {}
                }

                func area() -> Int { 2 }
            }

            private struct Hidden {
                func peek() -> Int { 3 }
            }

            private struct Beta {}

            """,
        emptyFile: "// Nothing here.\n",
        blankFile: "// Nothing here either.\n",
        "Tests/LibTests/MoreTests.swift": "func testTwo() {\n    _ = alpha()\n}\n"
    ]
    /// A warning of a collector outside the T1 group, which the held
    /// snapshot's report holds and the store doesn't read back with its
    /// results.
    static let otherWarning = ScanWarning(file: nil, message: "coverage: a warning of another collector")
    /// The bases, built once from one scan of the package.
    static let built = Result { try build() }

    /// The tree both scans saw.
    let tree: Tree
    /// The snapshot a `scan --index` stored: the scan, its T1 results and
    /// runs, the `swiftc` finding and both warnings.
    let heldSnapshot: ScannedSnapshot
    /// Its results as the store reads them back for a rescan.
    let held: HeldIndex
    /// The rescan, a day later, whose build wasn't asked for.
    let scan: ScannedSnapshot

    /// The bases, one per tree, in `Tree`'s order.
    static func all() throws -> [Self] {
        try built.get()
    }

    /// The git state of `tree` at `c1`.
    static func git(of tree: Tree) -> GitState {
        tree == .clean ? IndexCarrySamples.clean : IndexCarrySamples.dirty("aaa")
    }

    /// The T1 results `snapshot`, whose build ran at `collectedAt`, holds
    /// as the store reads them back for a rescan (`HeldIndex`'s header):
    /// its git state; its `build`, `index` and `periphery` runs; the three
    /// blocks; each roll-up scope's type-check total, from its roll-ups;
    /// its `swiftc` findings; the warnings among its report's that describe
    /// the results; every record with its full span, family and owning
    /// type; every type record with its span; and each scanned file's
    /// hash, the index's when it ran, else the scan's. Nil when its build
    /// didn't run or left no results. The rows hold the blocks whole and a
    /// scan builds them through the rows (`IndexRows.normalized`), so
    /// blocks that came from the rows, as every report here did, read
    /// back as themselves; the store walk checks it.
    static func hold(_ snapshot: ScannedSnapshot, collectedAt: String) -> HeldIndex? {
        let run = { (name: String) in snapshot.info.collectors.first { $0.name == name } }
        let report = snapshot.report
        guard let build = run(BuildAdapter.name), build.state == .ran, let results = report.build,
              let index = run(IndexAdapter.name), let periphery = run(PeripheryAdapter.name) else {
            return nil
        }
        let hashes = report.index?.files.map { ($0.path, $0.sha256) }
            ?? report.files.map { ($0.path, Optional($0.sha256)) }
        return HeldIndex(
            git: snapshot.info.git,
            build: build,
            readers: [index, periphery],
            collectedAt: collectedAt,
            buildReport: results,
            typeCheckTotals: totals(of: report),
            index: report.index,
            deadCode: report.deadCode,
            findings: report.findings.filter { $0.tool == WarningReader.tool },
            warnings: report.warnings.filter(IndexCarry.describesResults),
            records: places(of: report.records),
            types: report.types.map(HeldIndex.TypeSpan.init),
            files: Dictionary(hashes) { first, _ in first }
        )
    }

    /// The type-check total of each roll-up scope of `report` that has
    /// type-check figures, as the store's `typecheck.milliseconds.total`
    /// rows hold them (`TypeCheckTotals`' header).
    static func totals(of report: ScanReport) -> TypeCheckTotals {
        let totals = report.rollups.compactMap { rollup in
            rollup.typecheck.map { figures in
                (TypeCheckTotals.Scope(scope: rollup.scope, name: rollup.name), figures.milliseconds.total)
            }
        }
        return TypeCheckTotals(milliseconds: Dictionary(totals) { first, _ in first })
    }

    /// Where each of `records` is, by key, as `HeldIndex`'s header says a
    /// carry compares records: its file, its full span, its family's id as
    /// this build groups records into families (`FunctionFamily`), and its
    /// owning type with the file of a file-scoped one; the first of a key
    /// wins.
    static func places(of records: [FunctionRecord]) -> [String: HeldIndex.Place] {
        var families: [String: String] = [:]
        for family in FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) }) {
            for member in family.members where families[member.key] == nil {
                families[member.key] = family.id
            }
        }
        var places: [String: HeldIndex.Place] = [:]
        for record in records where places[record.key] == nil {
            places[record.key] = HeldIndex.Place(
                file: record.file,
                range: record.range,
                family: families[record.key] ?? record.key,
                typePath: record.typePath,
                typeFile: record.typeFile
            )
        }
        return places
    }

    /// Whether `left` and `right` hold the same git state, runs, date,
    /// blocks, totals, findings, warnings, records, types and files.
    static func same(_ left: HeldIndex, _ right: HeldIndex) -> Bool {
        left.git == right.git && left.runs == right.runs && left.collectedAt == right.collectedAt
            && left.buildReport == right.buildReport && left.typeCheckTotals == right.typeCheckTotals
            && left.index == right.index && left.deadCode == right.deadCode && left.findings == right.findings
            && left.warnings == right.warnings && left.records == right.records && left.types == right.types
            && left.files == right.files
    }

    /// One base per tree, from one scan of the package.
    private static func build() throws -> [Self] {
        let scanned = try IndexCarrySamples.scan(git: IndexCarrySamples.clean, files: files, date: SnapshotHarness.date)
        let indexed = try IndexCarrySamples.held(scanned)
        guard let results = indexed.report.build,
              let status = indexed.report.collectors.first(where: { $0.name == BuildAdapter.name }) else {
            throw Failure.nothingHeld
        }
        let timings = timed(results, as: scanned.report.records)
        let report = indexed.report
            .with(build: timings, totals: IndexStoreSamples.typeCheckTotals, status: status)
            .with(warnings: [otherWarning])
        return try Tree.allCases.map { tree in
            let state = git(of: tree)
            let stored = ScannedSnapshot(info: info(indexed.info, git: state, date: indexed.info.date), report: report)
            guard let heldResults = hold(stored, collectedAt: stored.info.date) else {
                throw Failure.nothingHeld
            }
            let date = SnapshotScanner.format(IndexCarrySamples.later(1))
            let rescan = ScannedSnapshot(info: info(scanned.info, git: state, date: date), report: scanned.report)
            return Self(tree: tree, heldSnapshot: stored, held: heldResults, scan: rescan)
        }
    }

    /// `build` timing only `records`, as a build's mapping times records
    /// (the store keeps a timing only as a record's columns, `BuildRows`):
    /// the hand-made block's timing of a function the package lacks is
    /// `records`' first record's, and the timings are in the rows' order.
    private static func timed(_ build: BuildReport, as records: [FunctionRecord]) -> BuildReport {
        let keys = Set(records.map(\.key))
        let timings = build.records.map { timing in
            keys.contains(timing.key) ? timing : BuildRecordTiming(
                key: records.first?.key ?? timing.key,
                milliseconds: timing.milliseconds,
                slowestExpression: timing.slowestExpression
            )
        }
        return BuildRows.normalized(BuildReport(
            complete: build.complete,
            records: timings,
            attachments: build.attachments,
            unmapped: build.unmapped,
            dropped: build.dropped,
            totals: build.totals,
            changedFiles: build.changedFiles,
            unparsedTimingLines: build.unparsedTimingLines,
            escapedLines: build.escapedLines,
            otherWarningLines: build.otherWarningLines,
            warningsDropped: build.warningsDropped,
            warningsUnmapped: build.warningsUnmapped,
            pluginWarnings: build.pluginWarnings
        ))
    }

    /// `old` at `git` on `date`.
    private static func info(_ old: SnapshotInfo, git: GitState, date: String) -> SnapshotInfo {
        SnapshotInfo(package: old.package, git: git, date: date, toolchain: old.toolchain, collectors: old.collectors)
    }

    /// Which of H's readers ran once `set`'s held-side commands fail or
    /// skip them.
    func view(by set: [CarryGen.IndexPerturbation]) -> HeldView {
        let ran = { (name: String, commands: [CarryGen.IndexPerturbation]) in
            held.readers.contains { $0.name == name && $0.state == .ran }
                && set.contains(where: commands.contains) == false
        }
        return HeldView(
            indexRan: ran(IndexAdapter.name, [.indexFailed, .indexSkipped]),
            peripheryRan: ran(PeripheryAdapter.name, [.peripheryFailed, .peripherySkipped])
        )
    }
}
