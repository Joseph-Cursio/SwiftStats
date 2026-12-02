//
//  ChainGen+Labels.swift
//  SwiftStatsCoreTests
//
//  The classes one run of an M1 chain falls in (test design §5.2, step
//  25c, D14), read from the run applied and the report its merge left:
//  for a later run, which run of the chain it is, what its base (the
//  previous merge's report) holds (several runs, a deleted path, rows of a
//  path it has no entry for, which the new tree may hold again, an
//  unlisted path), what the merge did with
//  the base's runs and suspect tests (dropped, renumbered, a copied run
//  copied again) and the model's outcomes; and for any run whose merge is
//  complete, that it is merged again, with a results file or without one.
//  A run's runs are told apart by the commits they tested, which differ
//  run to run (`MergeBase.commit(ofRun:)`), and suspect tests by name.
//

@testable import SwiftStatsCore

extension ChainGen {
    /// What a chain counts when a later run's model gives a path
    /// `outcome`.
    static func later(_ outcome: MergeModel.Outcome) -> String {
        "later run: outcome \(outcome.rawValue)"
    }

    /// The classes run `index` of a chain (from 0), applied as `run`,
    /// falls in, its merge having left `merged`.
    static func labels(ofRun index: Int, in run: MergeBase.Run, merged: MutationReport) -> [String] {
        let again = merged.complete ? [run.results == nil ? againWithout : againWith] : []
        guard index > 0 else {
            return again
        }
        let base = run.base.report
        let copies = merged.runs.filter { $0.carriedFrom == run.base.source }
        let held = Dictionary(base.runs.map { ($0.commit, $0) }) { first, _ in first }
        let kept = Dictionary(merged.suspectTests.map { ($0.name, $0.run) }) { first, _ in first }
        let entries = Set(base.files.map { MergeModel.normal($0.path) })
        let rowsOnly = Set(base.mutants.map { MergeModel.normal($0.path) }).subtracting(entries)
        let tree = Set(run.tree.keys.map(MergeModel.normal))
        let outcomes = Set(run.states.values.compactMap(MergeModel.outcome))
        let classes = [
            (index == 1, secondRun),
            (index == thirdRunIndex, thirdRun),
            (base.runs.count > 1, severalRuns),
            (base.runs.count > copies.count, runDropped),
            (copies.contains { copy in held[copy.commit].map { $0.ordinal != copy.ordinal } ?? false }, runRenumbered),
            (copies.contains { copy in held[copy.commit]?.carriedFrom != nil }, copiedAgain),
            (base.suspectTests.contains { kept[$0.name] == nil }, suspectDropped),
            (base.suspectTests.contains { test in kept[test.name].map { $0 != test.run } ?? false }, suspectRenumbered),
            (base.files.contains { $0.disposition == .deleted }, baseDeleted),
            (rowsOnly.isEmpty == false, baseRowsOnly),
            (rowsOnly.contains(where: tree.contains), rowsAddedBack),
            (base.files.contains { $0.disposition == .unlisted }, baseUnlisted)
        ]
        return classes.filter(\.0).map(\.1)
            + MergeModel.Outcome.allCases.filter(outcomes.contains).map(later)
            + again
    }
}
