import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The `--since` merge as a model (test design §5.2, M1), phase 25a: runs
/// that wrote no results file (`MergeGen`'s cases, their results file
/// dropped). The base is the Mutation fixture's recorded
/// full run, mapped as `MutationMergeTests` maps it (`MergeBase`); a case
/// edits, deletes, adds, renames in case and respells paths in the new
/// tree, lists paths deleted, holds them unlisted, strips a row's hash,
/// keeps rows for a path in neither tree, reclasses paths in the base, and
/// selects paths (`MergeGen`). `MutationMerge.merged(results:run:suspects:)`
/// must give every path the entry the model (`MergeModel`, from the merge's
/// header) gives it, keep one entry per path of either tree and exactly the
/// rows the model keeps, be complete exactly when no path is unresolved,
/// copy exactly the base runs its rows and entries name, renumbered, move
/// only the edited path's disposition when one more path is edited,
/// and give the same report whatever order the base's rows and the
/// selection come in, the files in NFC order. Examples and planted-defect
/// meta-tests calling the same checks are in `MutationMergePBT+Examples`
/// and `MutationMergePBT+Defects`.
@Suite("Mutation merge: properties", .tags(.pbt))
struct MutationMergePBT {
    /// The base runs of the property: 80, below design §5.2's 100 to keep
    /// PR 6 within its time (a run applies a case and merges three times,
    /// as drawn, reordered, and with the locality path edited, about three
    /// milliseconds in a debug build, most of it the merges placing the
    /// carried rows again). Over 1,000 of `casesWithoutResults` from
    /// `MergeGenTests`' seed, the rarest class the property requires, a
    /// path in neither tree keeping its rows, fires in 168, so 80 runs miss
    /// it with chance `(1 - 0.168)^80`, about 4.1 × 10^-7 (76 runs meet
    /// design D14's 10^-6); complete merges fire in 309, an unchanged path
    /// moved into production in 364, one moved out of production with rows
    /// in 377, and each outcome a run without results can reach, a reclass
    /// and incomplete results in 468 or more.
    static let modelRuns = 80

    /// The cases of the property: `MergeGen`'s, each with its results file
    /// dropped, so its run wrote none (step 25b's runs that wrote one come
    /// with their postconditions).
    static let casesWithoutResults = MergeGen.cases.map { input in
        MergeCase(
            tree: input.tree,
            held: input.held,
            selected: input.selected,
            results: nil,
            local: input.local,
            rowKeys: input.rowKeys,
            selectionKeys: input.selectionKeys
        )
    }

    /// The merge of `changes` onto `base`, through `mapper`, by a run that
    /// wrote no results file.
    static func merged(_ base: MutationBase, changes: MutationChanges, mapper: MutationMapper) -> MutationMerge.Merged {
        MutationMerge(base: base, mapper: mapper, changes: changes).merged(results: nil, run: nil, suspects: .unjudged)
    }

    /// Invariant: without a results file, the merge gives every path the
    /// model's entry, keeps one entry per path of either tree and exactly
    /// the rows of carried paths and of paths in neither tree, is complete
    /// exactly when no path is unresolved, copies exactly the base runs a
    /// kept row or carried entry names, numbered from 0 and naming the
    /// base, every row, entry and suspect test renumbered with them, moves
    /// only an edited path's
    /// disposition, and doesn't depend on the order of the base's rows or
    /// the selection, its files in NFC order.
    /// Why it holds: `MutationMerge.swift`'s header (a path exists when the
    /// new tree holds it, compared in NFC; without results a selected
    /// production path is unlisted; any other unchanged path keeps the
    /// base's rows, carried, a path the base held unlisted staying so; a
    /// base path the new tree lacks is deleted; a changed or new production
    /// path, one with a hashless row, and one the base held untested are
    /// unresolved and make the results incomplete; an unchanged path the
    /// base held as production that isn't one now keeps none of its rows;
    /// test paths selected or deleted are marked); `MutationMerge+Paths`'
    /// header (the base's deleted paths left out; rows of a path in
    /// neither tree kept, `isRowsOnly`); `MutationFileDisposition`'s
    /// docstrings; `MutationReport.runs` (the runs the mutants refer to)
    /// and `MutationRunRecord`'s header (a carried run names the snapshot
    /// it came from); `MutationRows`' report order (files by path).
    /// Why it might not: one base (the fixture's run, two rows per
    /// production file, plus a decomposed `Café.swift`) and nineteen paths;
    /// the base holds rows for production paths and, after a reclass, for
    /// paths it held as production that aren't now, one run, no suspect
    /// test, and no unresolved path (an incomplete base is refused,
    /// `MutationBase`), so renumbering and the suspect tests are trivial
    /// until steps 25b and 25c; only production paths' rows lose a hash
    /// (`MergeSlot`'s assumed bound, a reading left open); no two of a
    /// tree's paths, or of the base's, are one path in NFC (design §0 B12);
    /// the selection is spelled precomposed, so it matches the decomposed
    /// tree in NFC only; the biconditional restates the merge's expression
    /// (a regression pin); locality claims dispositions only.
    /// Oracle: model (`MergeModel`) and postconditions; planted defects
    /// (step 25a), each detected in 20 of 20 runs: a selected test path
    /// unlisted, a selected production path not unlisted, a hashless row
    /// carried, a path's class move ignored either way, only into or only
    /// out of production, a changed path carried, a changed production
    /// path untested, a changed path that isn't production unresolved, a
    /// path the base held unlisted carried, either mark dropped, a deleted
    /// path shown untested, the base's deleted entries kept in its tree, a
    /// rows-only path's rows dropped, every row kept, completeness ignoring
    /// unresolved paths, the files in byte order rather than NFC, the
    /// selection read short by one, a selection spelled in another form
    /// unmatched, a copied run naming no base, and runs numbered from 1. A
    /// base run copied that nothing names shows only when no row or entry
    /// names a run, which none of `MergeGenTests`' thousand cases does (the
    /// property caught it in 2 of 20 runs), so the `nothingCarried` example
    /// and a meta-test catch it. A shrunk
    /// counterexample often fails locality alone (an edit of one path), so
    /// the outcome check's planted defects are also kept as meta-tests in
    /// `MutationMergePBT+Defects`.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        without a results file the merge gives every path the model's entry, keeps one entry per path and exactly \
        the rows of carried and rows-only paths, is complete exactly when nothing is unresolved, copies exactly the \
        runs it names, moves only an edited path, and doesn't depend on row or selection order
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func mergeFollowsTheModel() async throws {
        let base = try MergeBase.shared()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: Self.casesWithoutResults) { input in
            PBTTrace.note(input)
            guard let run = try? base.applying(input) else {
                Issue.record("the case didn't apply: \(input.testDescription)")
                PBTTrace.firstFailure(input, latch: latch)
                return
            }
            MergeGen.labels(of: input, in: run).forEach(tally.fire)
            let mapper = base.mapper
            let merged = MutationMerge(base: run.base, mapper: mapper, changes: run.changes)
                .merged(results: nil, run: nil, suspects: .unjudged)
            let reordered = MutationMerge(base: run.reordered, mapper: mapper, changes: run.reorderedChanges)
                .merged(results: nil, run: nil, suspects: .unjudged)
            let local = MutationMerge(base: run.base, mapper: mapper, changes: run.localChanges)
                .merged(results: nil, run: nil, suspects: .unjudged)
            let kept = [
                Self.checkOutcome(run.states, report: merged.report),
                Self.checkConservation(run, report: merged.report),
                Self.checkComplete(run.states, report: merged.report),
                Self.checkReferences(run, report: merged.report),
                Self.checkLocality(run, merged: merged.report, local: local.report),
                Self.checkOrder(merged, reordered: reordered)
            ]
            if kept.contains(false) {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        let required = MergeGen.required.filter { MergeGen.resultsOnly.contains($0) == false }
        tally.requireFired(required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
