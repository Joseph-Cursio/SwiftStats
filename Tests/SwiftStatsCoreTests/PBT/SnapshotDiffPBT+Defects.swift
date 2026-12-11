//
//  SnapshotDiffPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  P12.7's planted defects: what a diff that reported a family, a zero
//  roll-up delta or a warning in a self-diff, judged a collector's options
//  different from themselves, or depended on the stored rows' order would
//  give, fed to the self-diff's check; and what a diff that checked the
//  body's lines on the older side alone (B19, as built before U7), added
//  nothing the other way removed, named an unmatched family by the other
//  side's file (one way) or by both sides' files (both ways), reported a
//  function's delta, a roll-up delta or test bundles one way only,
//  compared the index one way only, warned of a shared key one way only,
//  or depended on the rows' order would give, fed to the symmetry's. Each
//  check must detect each.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SnapshotDiffPBT {
    /// A planted defect's diff, and its diffs over the rows in other
    /// orders.
    struct PlantedDiff {
        /// The defect.
        let defect: String
        /// The diff it gives.
        let diff: SnapshotDiffReport
        /// Its diffs over the rows in other orders.
        let reordered: [SnapshotDiffReport]
    }

    /// The figure a planted roll-up delta starts from.
    static let plantedBefore = 1.0
    /// The figure it ends at.
    static let plantedAfter = 2.0

    /// A roll-up delta of the project's production functions from
    /// `before` to `after`.
    static func functionsDelta(from before: Double, to after: Double) -> RollupDelta {
        RollupDelta(
            scope: .project,
            name: "production",
            collector: SwiftStatsCollector.name,
            delta: MetricDelta(metric: "functions", before: before, after: after)
        )
    }

    /// `diff` with `families`, `rollups`, `warnings` and `collectors` in
    /// place of its own.
    static func rebuilt(
        _ diff: SnapshotDiffReport,
        families: [FamilyChange],
        rollups: [RollupDelta],
        warnings: [String],
        collectors: [CollectorComparison]
    ) -> SnapshotDiffReport {
        SnapshotDiffReport(
            schemaVersion: diff.schemaVersion,
            older: diff.older,
            newer: diff.newer,
            collectors: collectors,
            families: families,
            functions: diff.functions,
            types: diff.types,
            rollups: rollups,
            bundles: diff.bundles,
            warnings: warnings
        )
    }

    /// `diff` with `functions` and `bundles` in place of its own.
    static func rebuilt(
        _ diff: SnapshotDiffReport,
        functions: [FunctionDelta],
        bundles: CoverageBundleChange?
    ) -> SnapshotDiffReport {
        SnapshotDiffReport(
            schemaVersion: diff.schemaVersion,
            older: diff.older,
            newer: diff.newer,
            collectors: diff.collectors,
            families: diff.families,
            functions: functions,
            types: diff.types,
            rollups: diff.rollups,
            bundles: bundles,
            warnings: diff.warnings
        )
    }

    /// `diff` with `families` in place of its own.
    static func rebuilt(_ diff: SnapshotDiffReport, families: [FamilyChange]) -> SnapshotDiffReport {
        rebuilt(diff, families: families, rollups: diff.rollups, warnings: diff.warnings, collectors: diff.collectors)
    }

    /// `diff` with `rollups` in place of its own.
    static func rebuilt(_ diff: SnapshotDiffReport, rollups: [RollupDelta]) -> SnapshotDiffReport {
        rebuilt(diff, families: diff.families, rollups: rollups, warnings: diff.warnings, collectors: diff.collectors)
    }

    /// `diff` with `warnings` in place of its own.
    static func rebuilt(_ diff: SnapshotDiffReport, warnings: [String]) -> SnapshotDiffReport {
        rebuilt(diff, families: diff.families, rollups: diff.rollups, warnings: warnings, collectors: diff.collectors)
    }

    /// `diff` with collector `name`'s outcome `outcome`.
    static func rebuilt(
        _ diff: SnapshotDiffReport,
        comparing name: String,
        as outcome: ComparisonOutcome
    ) -> SnapshotDiffReport {
        let collectors = diff.collectors.map { item in
            item.name == name ? CollectorComparison(name: name, outcome: outcome, reason: "planted") : item
        }
        return rebuilt(
            diff,
            families: diff.families,
            rollups: diff.rollups,
            warnings: diff.warnings,
            collectors: collectors
        )
    }

    /// `backward`, the diff of a two-line body renamed, as a matcher that
    /// checked the body's lines on the older side alone gives it when the
    /// older side's body is on one line: the rename unmatched, removed and
    /// added, its families found in `sides`.
    static func oldSideOnly(_ backward: SnapshotDiffReport, sides: Sides) throws -> SnapshotDiffReport {
        let renamed = try #require(backward.families.first { $0.matchedBy == .bodyHash })
        let added = FunctionFamily.families(sides.older.functions).filter { $0.id == renamed.key }
        let removed = FunctionFamily.families(sides.newer.functions).filter { $0.id == renamed.oldKey }
        let unpaired = added.map { SnapshotDiff.unmatched($0, status: .added) }
            + removed.map { SnapshotDiff.unmatched($0, status: .removed) }
        try #require(added.count == 1 && removed.count == 1)
        return rebuilt(backward, families: backward.families.filter { $0 != renamed } + unpaired)
    }

    /// `diff` with each added or removed family's older and newer files
    /// as `files` gives them for the change.
    static func refiled(
        _ diff: SnapshotDiffReport,
        files: (FamilyChange) -> (older: String?, newer: String?)
    ) -> SnapshotDiffReport {
        rebuilt(diff, families: diff.families.map { change in
            guard change.matchedBy == nil else {
                return change
            }
            let named = files(change)
            return FamilyChange(
                key: change.key,
                statuses: change.statuses,
                oldKey: change.oldKey,
                oldFile: named.older,
                newFile: named.newer,
                matchedBy: nil,
                records: change.records,
                changedRecords: change.changedRecords,
                usrChanges: change.usrChanges
            )
        })
    }

    /// `diff` with each added or removed family's older and newer files
    /// swapped, so it names each by the other side's file.
    static func filesSwapped(_ diff: SnapshotDiffReport) -> SnapshotDiffReport {
        refiled(diff) { change in (older: change.newFile, newer: change.oldFile) }
    }

    /// Expects the symmetry's check to detect each added or removed family
    /// of `forward` and `backward` named by its file on both sides. Planted
    /// both ways, the pairings still match, so only the postcondition on
    /// unmatched families can see it.
    static func expectFilesOnBothSidesDetected(
        _ sides: Sides,
        forward: SnapshotDiffReport,
        backward: SnapshotDiffReport,
        sourceLocation: SourceLocation
    ) {
        let planted = { (diff: SnapshotDiffReport) in
            refiled(diff) { change in
                let file = change.oldFile ?? change.newFile
                return (older: file, newer: file)
            }
        }
        let defect = "an unmatched family named on both sides, both ways"
        PlantedDefect.expectDetected(defect, sourceLocation: sourceLocation) {
            checkSymmetry(
                "renamed",
                sides: sides,
                forward: planted(forward),
                backward: planted(backward),
                reordered: []
            )
        }
    }

    /// What a diff that reported a function's delta, test bundles or a
    /// shared key's warning one way only would give for `backward`.
    static func plantedOneWay(_ backward: SnapshotDiffReport) throws -> [PlantedDiff] {
        let delta = Self.functionsDelta(from: Self.plantedBefore, to: Self.plantedAfter)
        let grown = FunctionDelta(key: "Lib::func two()", metrics: [delta.delta])
        let bundles = try JSONDecoder().decode(
            CoverageBundleChange.self,
            from: Data(#"{"added": ["PlantedTests"], "removed": []}"#.utf8)
        )
        return [
            PlantedDiff(
                defect: "a function's delta one way",
                diff: Self.rebuilt(backward, functions: [grown], bundles: backward.bundles),
                reordered: []
            ),
            PlantedDiff(
                defect: "test bundles added one way",
                diff: Self.rebuilt(backward, functions: backward.functions, bundles: bundles),
                reordered: []
            ),
            PlantedDiff(
                defect: "a shared key warned of one way",
                diff: Self.rebuilt(backward, warnings: [FamilyMatcher.sharedKeyWarning("Lib::func planted()")]),
                reordered: []
            )
        ]
    }

    @Test("planted defects' self-diffs fail the self-diff's laws")
    func selfDiffDefectsDetected() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let stored = try made.store.load(id: try made.store.save(try DiffSample.shapesCoverage.snapshot()))
        let diff = SnapshotDiff.diff(stored, stored, sameSnapshot: true)
        let family = try #require(FunctionFamily.families(stored.functions).first)
        let changed = Self.rebuilt(diff, families: [SnapshotDiff.unmatched(family, status: .added)])
        let zero = Self.functionsDelta(from: Self.plantedBefore, to: Self.plantedBefore)
        let defects = [
            PlantedDiff(defect: "a family in a self-diff", diff: changed, reordered: []),
            PlantedDiff(defect: "a zero roll-up delta", diff: Self.rebuilt(diff, rollups: [zero]), reordered: []),
            PlantedDiff(defect: "a warning", diff: Self.rebuilt(diff, warnings: ["planted"]), reordered: []),
            PlantedDiff(
                defect: "options judged different from themselves",
                diff: Self.rebuilt(diff, comparing: CoverageAdapter.name, as: .notComparable),
                reordered: []
            ),
            PlantedDiff(defect: "the stored rows' order changing the diff", diff: diff, reordered: [changed])
        ]

        #expect(Self.checkSelfDiff("shapes", stored: stored, diff: diff, reordered: [diff]))
        for planted in defects {
            PlantedDefect.expectDetected(planted.defect, sourceLocation: #_sourceLocation) {
                Self.checkSelfDiff("shapes", stored: stored, diff: planted.diff, reordered: planted.reordered)
            }
        }
    }

    @Test("planted defects' diffs the other way fail the symmetry's laws")
    func symmetryDefectsDetected() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.indexCarry.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.indexCarryRenamed.snapshot()))
        let sides = Sides(older: older, newer: newer)
        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)
        let delta = Self.functionsDelta(from: Self.plantedBefore, to: Self.plantedAfter)
        let defects = [
            PlantedDiff(
                defect: "the body's lines checked on the older side alone (B19)",
                diff: try Self.oldSideOnly(backward, sides: sides),
                reordered: []
            ),
            PlantedDiff(defect: "nothing added back", diff: Self.rebuilt(backward, families: []), reordered: []),
            PlantedDiff(
                defect: "an unmatched family's files swapped",
                diff: Self.filesSwapped(backward),
                reordered: []
            ),
            PlantedDiff(defect: "a delta one way", diff: Self.rebuilt(backward, rollups: [delta]), reordered: []),
            PlantedDiff(
                defect: "the index compared one way only",
                diff: Self.rebuilt(backward, comparing: IndexAdapter.name, as: .compared),
                reordered: []
            ),
            PlantedDiff(
                defect: "the stored rows' order changing the diff",
                diff: backward,
                reordered: [Self.rebuilt(forward, families: [])]
            )
        ] + (try Self.plantedOneWay(backward))

        #expect(Self.checkSymmetry("renamed", sides: sides, forward: forward, backward: backward, reordered: [forward]))
        for planted in defects {
            PlantedDefect.expectDetected(planted.defect, sourceLocation: #_sourceLocation) {
                Self.checkSymmetry(
                    "renamed",
                    sides: sides,
                    forward: forward,
                    backward: planted.diff,
                    reordered: planted.reordered
                )
            }
        }
        let here = #_sourceLocation
        Self.expectFilesOnBothSidesDetected(sides, forward: forward, backward: backward, sourceLocation: here)
    }
}
