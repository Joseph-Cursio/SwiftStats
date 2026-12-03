import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The `--since` merge as a model (test design §5.2, M1), phases 25a, 25b
/// and 25c: runs that wrote no results file, runs that wrote one, and
/// chains of runs, each merged onto the previous one's report
/// (`MutationMergePBT+Chains`). The base
/// is the Mutation fixture's recorded full run, mapped as
/// `MutationMergeTests` maps it (`MergeBase`); a case edits, deletes, adds,
/// renames in case and respells paths in the new tree, lists paths
/// deleted, holds them unlisted, strips a row's hash, keeps rows for a path
/// in neither tree, reclasses paths in the base, selects paths, and, when
/// the run wrote a results file (complete or not, written through
/// `ResultsLines` and read through `MutationResultsFile.read`), retests
/// paths by a mutant line or a not-covered mutant (a path held as rows
/// only too) and chooses paths (`MergeGen`). `MutationMerge.merged(results:run:suspects:)` must give
/// every path the entry the model (`MergeModel`, from the merge's header)
/// gives it, keep one entry per path of either tree and exactly the rows
/// the model keeps plus the run's fresh ones, be complete exactly when the
/// run's results are (or it wrote none) and no path is unresolved, copy
/// exactly the base runs its rows and entries name, renumbered, then add
/// the run's own, move only the edited path's disposition when one more
/// path is edited, and give the same report whatever order the base's rows
/// and the selection come in, the files in NFC order. Examples and
/// planted-defect meta-tests calling the same checks are in
/// `MutationMergePBT+Examples`, `+ResultExamples`, `+ChainExamples`,
/// `+Defects`, `+ResultDefects` and `+ChainDefects`.
@Suite("Mutation merge: properties", .tags(.pbt))
struct MutationMergePBT {
    /// The base runs of the property: design §5.2's 100 (a run applies a
    /// case, reading its results file twice when it wrote one, and merges
    /// three times, as drawn, reordered, and with the locality path edited,
    /// about five milliseconds in a debug build, most of it the merges
    /// placing the carried rows again). The rarest class the property
    /// requires, a chosen path that isn't production keeping its rows,
    /// fires in 142 of `MergeGenTests`' 1,000 cases, so 100 runs miss it
    /// with chance `(1 - 0.142)^100`, about 2.3 × 10^-7 (91 runs meet
    /// design D14's 10^-6). A path in neither tree keeping its rows fires
    /// in 149 (miss chance about 9.9 × 10^-8). Each branch's complete
    /// merges are required on their own: without a results file they fire
    /// in 163, with one in 165; incomplete results with nothing unresolved
    /// fire in 175, a respelling (the one draw whose new tree spells a base
    /// path in another form) in 203, a selected production path with
    /// results in 206, an unchanged path moved into production in 225, and
    /// every other required class in 377 or more.
    static let modelRuns = 100

    /// The merge of `run` as drawn, through `mapper`.
    static func merged(_ run: MergeBase.Run, mapper: MutationMapper) -> MutationMerge.Merged {
        MutationMerge(base: run.base, mapper: mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
    }

    /// The merge of `run` with the base's rows and the selection reordered,
    /// through `mapper`.
    static func reordered(_ run: MergeBase.Run, mapper: MutationMapper) -> MutationMerge.Merged {
        MutationMerge(base: run.reordered, mapper: mapper, changes: run.reorderedChanges)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
    }

    /// The merge of `run` with its locality path edited again, through
    /// `mapper`.
    static func local(_ run: MergeBase.Run, mapper: MutationMapper) -> MutationMerge.Merged {
        MutationMerge(base: run.base, mapper: mapper, changes: run.localChanges)
            .merged(results: run.localResults, run: run.record, suspects: run.suspects)
    }

    /// Invariant: with or without a results file, the merge gives every
    /// path the model's entry, keeps one entry per path of either tree and
    /// exactly the rows of carried paths and of paths in neither tree the
    /// run has no mutant in, marked carried and placed again on this scan's
    /// records, and the run's fresh ones, is complete exactly when the
    /// run's results are (or it wrote none) and no path is unresolved,
    /// copies exactly the base runs a kept row or carried entry names,
    /// numbered from 0 and naming the base, then the run's own naming none,
    /// every row, entry and suspect test renumbered with them, is dated
    /// when the newest run's first session started, moves only an edited
    /// path's disposition, and doesn't depend on the order of the base's
    /// rows or the selection, its files in NFC order.
    /// Why it holds: `MutationMerge.swift`'s header (the new tree is the
    /// run's last header's, or the copy's own hashes without results; a
    /// path exists when the new tree holds it, compared in NFC; a production
    /// path the run chose, or any path it has a mutant in, is retested, its
    /// rows the run's; without results a selected production path is
    /// unlisted; any other unchanged path none of whose base rows lacks a
    /// file hash keeps the base's rows, carried, placed again on this scan's
    /// records, a path the base held unlisted staying so; a base path the
    /// new tree lacks is deleted; a changed or new production path, one with
    /// a hashless row, and one the base held untested are unresolved and
    /// make the results incomplete; a path that isn't production with a
    /// hashless row, and an unchanged path the base held as production that
    /// isn't one now, keep none of their rows; test paths selected or
    /// deleted are marked);
    /// `MutationMerge+Paths`' header (the base's deleted paths left out; the
    /// paths the run has a mutant in, tested or not covered, and the ones it
    /// chose; rows of a path in neither tree kept unless the run tested it,
    /// `isRowsOnly`);
    /// `MutationResults.complete`; `MutationFileDisposition`'s docstrings;
    /// `MutationReport.collectedAt` ("when the newest run's first session
    /// started"); `MutationReport.runs` (the runs the mutants refer to) and
    /// `MutationRunRecord`'s header (a carried run names the snapshot it came
    /// from); `MutationRows`' report order (files by path).
    /// Why it might not: one base (the fixture's run, two rows per production
    /// file, plus a decomposed `Café.swift`) and nineteen paths; the base
    /// holds rows for production paths and, after a reclass, for paths it
    /// held as production that aren't now, and one row for a test or other
    /// path it held untested (a row a full run leaves nowhere, but the
    /// header carries), one run, no suspect test, and no
    /// unresolved path (an incomplete base is refused, `MutationBase`), so a
    /// base run is never renumbered until step 25c; a results file is one
    /// session, its fresh results on production paths only (`MergeSlot`'s
    /// assumed bound, as in a full run), each naming one of the path's
    /// keys; only production paths' rows lose a hash (another assumed
    /// bound); no two of a tree's paths, or of the base's, are one path in
    /// NFC (design §0 B12); the selection, the run's choice and its keys
    /// spell `Café.swift` precomposed, so they match the decomposed tree in
    /// NFC only; the biconditional restates the merge's expression (a
    /// regression pin); locality claims dispositions only.
    /// Oracle: model (`MergeModel`) and postconditions; planted defects,
    /// each detected in 20 of 20 runs unless said. Step 25a's, rerun on
    /// this generator: a selected test path unlisted, a selected
    /// production path not unlisted, a hashless row carried, a path's class
    /// move ignored either way, only into or only out of production, a
    /// changed path carried, a changed production path untested, a changed
    /// path that isn't production unresolved, a path the base held unlisted
    /// carried, either mark dropped, a deleted path shown untested, the
    /// base's deleted entries kept in its tree, a rows-only path's rows
    /// dropped, every row kept, completeness ignoring unresolved paths, the
    /// files in byte order rather than NFC, the selection read short by
    /// one, a selection spelled in another form unmatched, a copied run
    /// naming no base, and runs numbered from 1. Step 25b's: either half of
    /// "chosen, or has a mutant in" dropped, carrying checked before
    /// retesting, a selected production path unlisted with results, the
    /// run's completeness ignored, the fresh rows dropped or numbered as the
    /// base's run, the run's record naming the base, its suspect tests
    /// numbered 0, a retested entry naming no run, the copy's tree read for
    /// the header's, not-covered mutants ignored, a chosen or fresh path
    /// spelled in another form unmatched, a retested path's base rows kept,
    /// the run numbered one past its place, and choosing retesting a path
    /// that isn't production (it drops the rows the base held for a chosen
    /// test or other path; a `+ResultDefects` meta-test plants that effect
    /// too). A base run copied that nothing names shows only when no row or
    /// entry names a run (every production path
    /// retested, edited or gone), which the property met in 20 of 20 runs
    /// (2 of 20 without results files), so the `nothingCarried` example and
    /// a meta-test catch it too. A shrunk counterexample often fails
    /// locality alone (an edit of one path), so the outcome check's planted
    /// defects are also kept as meta-tests in `MutationMergePBT+Defects` and
    /// `+ResultDefects`. The review's: a retested path in neither tree
    /// keeping its base rows (its antecedent fires in about one case in
    /// fifty, so `rowsOnlyRetestedWithResults` and a meta-test catch it
    /// too), a respelled entry spelled as the base and a respelled path
    /// compared by its bytes, the results dated by the base or by the run's
    /// end, a deleted entry keeping the base's hash and a live one the
    /// base's, and a carried row keeping its base anchor, place, owner or
    /// reason, or losing the reuse of its result; each 20 of 20.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        with or without a results file the merge gives every path the model's entry, keeps one entry per path and \
        exactly the carried, rows-only and fresh rows, is complete exactly when the results are and nothing is \
        unresolved, numbers the runs it names, is dated by the newest run, moves only an edited path, and doesn't \
        depend on row or selection order
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func mergeFollowsTheModel() async throws {
        let base = try MergeBase.shared()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: MergeGen.cases) { input in
            PBTTrace.note(input)
            guard let run = try? base.applying(input) else {
                Issue.record("the case's results file didn't read: \(input.testDescription)")
                PBTTrace.firstFailure(input, latch: latch)
                return
            }
            MergeGen.labels(of: input, in: run).forEach(tally.fire)
            let mapper = base.mapper
            let merged = MutationMerge(base: run.base, mapper: mapper, changes: run.changes)
                .merged(results: run.results, run: run.record, suspects: run.suspects)
            let reordered = MutationMerge(base: run.reordered, mapper: mapper, changes: run.reorderedChanges)
                .merged(results: run.results, run: run.record, suspects: run.suspects)
            let local = MutationMerge(base: run.base, mapper: mapper, changes: run.localChanges)
                .merged(results: run.localResults, run: run.record, suspects: run.suspects)
            let kept = [
                Self.checkOutcome(run.states, report: merged.report),
                Self.checkConservation(run, report: merged.report),
                Self.checkComplete(run.states, results: run.runResults, report: merged.report),
                Self.checkReferences(run, report: merged.report),
                Self.checkTime(run, report: merged.report),
                Self.checkLocality(run, merged: merged.report, local: local.report),
                Self.checkOrder(merged, reordered: reordered)
            ]
            if kept.contains(false) {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(MergeGen.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
