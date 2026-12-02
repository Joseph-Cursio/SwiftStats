//
//  CoverageCarryBase.swift
//  SwiftStatsCoreTests
//
//  The held snapshot and the rescan the coverage carry model perturbs
//  (design §5.1), from the recorded samples the carry tests use: the
//  shapes package (`CoverageSamples`) scanned once, held with its coverage
//  as the failing run mapped and linked by this build's rules collected it
//  (`CarrySamples.run`), with the warning that mapping gives when names
//  can't be demangled and a warning of another kind, and rescanned a day
//  later by a plain scan (its coverage run not asked for) at the same
//  commit `c1`, on a clean tree or over the same uncommitted changes.
//  The held coverage is what the store reads back for a rescan
//  (`HeldCoverage`'s header): where the snapshot stood in git, its coverage
//  run, its coverage and when it was collected, the warnings mapping it
//  gave, and the span of each of its production records (`hold`). A base
//  carries: nothing it compares differs.
//

import Foundation
@testable import SwiftStatsCore

/// A held snapshot with coverage and a rescan of the same tree.
struct CoverageCarryBase: Sendable {
    /// The tree both scans saw.
    enum Tree: CaseIterable, Sendable {
        /// A clean tree at `c1`.
        case clean
        /// Uncommitted changes at `c1`, hashed `aaa`.
        case dirty
    }

    /// Why the bases couldn't be built.
    enum Failure: Error {
        /// The held snapshot held no coverage to read back.
        case nothingHeld
    }

    /// A warning of a kind no coverage mapping gives, which the held
    /// snapshot's report holds and the store doesn't read back with its
    /// coverage.
    static let otherWarning = ScanWarning(file: "Sources/Lib/Lib.swift", message: "a warning of another collector")
    /// The bases, built once from one scan of the shapes package.
    static let built = Result { try build() }

    /// The tree both scans saw.
    let tree: Tree
    /// The snapshot a `scan --coverage` stored: the scan, its coverage and
    /// coverage run, and both warnings.
    let heldSnapshot: ScannedSnapshot
    /// Its coverage as the store reads it back for a rescan.
    let held: HeldCoverage
    /// The rescan, a day later, whose coverage run wasn't asked for.
    let scan: ScannedSnapshot

    /// The bases, one per tree, in `Tree`'s order.
    static func all() throws -> [Self] {
        try built.get()
    }

    /// The coverage `snapshot` holds, collected at `collectedAt`, as the
    /// store reads it back for a rescan (`HeldCoverage`'s header): its git
    /// state, its coverage run, its coverage as the store's rows give it
    /// back, the warnings among its report's that mapping coverage gives,
    /// and its production records' spans; nil when its coverage run didn't
    /// run or it holds no coverage.
    static func hold(_ snapshot: ScannedSnapshot, collectedAt: String) -> HeldCoverage? {
        let run = snapshot.info.collectors.first { $0.name == CoverageAdapter.name }
        guard let run, run.state == .ran, let coverage = snapshot.report.coverage else {
            return nil
        }
        let spans = snapshot.report.records.filter { $0.role == .production }.map { record in
            (
                record.key,
                HeldCoverage.Span(file: record.file, startLine: record.range.start.line, endLine: record.range.end.line)
            )
        }
        return HeldCoverage(
            git: snapshot.info.git,
            run: run,
            coverage: StoredCoverage(collectedAt: collectedAt, report: CoverageRows.normalized(coverage)),
            warnings: snapshot.report.warnings.filter(PackageScanner.coverageMappingWarnings.contains),
            spans: Dictionary(spans) { first, _ in first }
        )
    }

    /// Whether `left` and `right` hold the same git state, run, coverage,
    /// warnings and spans.
    static func same(_ left: HeldCoverage, _ right: HeldCoverage) -> Bool {
        left.git == right.git && left.run == right.run && left.coverage == right.coverage
            && left.warnings == right.warnings && left.spans == right.spans
    }

    /// The git state of `tree` at `c1`.
    static func git(of tree: Tree) -> GitState {
        tree == .clean ? CarrySamples.clean : CarrySamples.dirty("aaa")
    }

    /// One base per tree, from one scan of the shapes package.
    private static func build() throws -> [Self] {
        let plain = try CarrySamples.scan(git: CarrySamples.clean)
        let coverage = CoverageRows.normalized(try CoverageSamples.shapes(records: plain.report.records))
        return try Tree.allCases.map { tree in
            let state = git(of: tree)
            let stored = CoverageSnapshots.replacing(
                plain,
                git: state,
                coverage: coverage,
                run: CarrySamples.run,
                warnings: [PackageScanner.undemangledWarning, otherWarning]
            )
            guard let heldCoverage = hold(stored, collectedAt: stored.info.date) else {
                throw Failure.nothingHeld
            }
            let info = SnapshotInfo(
                package: plain.info.package,
                git: state,
                date: SnapshotScanner.format(SnapshotHarness.date + CarrySamples.day),
                toolchain: plain.info.toolchain,
                collectors: plain.info.collectors
            )
            let rescan = ScannedSnapshot(info: info, report: plain.report)
            return Self(tree: tree, heldSnapshot: stored, held: heldCoverage, scan: rescan)
        }
    }

    /// The key of the first of the rescan's records `target` names, or
    /// the target's name when none is (the base checks hold each).
    func key(of target: CoverageCarryTarget) -> String {
        scan.report.records.first(where: target.matches)?.key ?? "\(target)"
    }

    /// Whether the held coverage holds a record keyed `key`.
    func holds(_ key: String) -> Bool {
        held.coverage.report.records.contains { $0.key == key }
    }
}
