//
//  MutationMergePBT+Chains.swift
//  SwiftStatsCoreTests
//
//  M1's chains (test design §5.2, step 25c): two or three `--since` runs,
//  each merged onto the previous run's report as consecutive `--since`
//  runs merge (the base a snapshot at the commit the previous run tested),
//  up to the first incomplete merge, which the product refuses as a base
//  (`MutationBase.select`). Each run's merge must meet every postcondition
//  of phases 25a and 25b with the previous merge as its base (locality
//  claiming dispositions only: a chain renumbers the runs entries name),
//  and merging a run whose merge is complete again, onto its own merge,
//  must change nothing but what names the base and the deleted entries
//  that merge listed (a base's deleted paths are outside its tree).
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The base runs of the chain property: 50, twice design §5.2's 25, as
    /// design D14 asks (a chain applies two or three runs and merges each
    /// up to four times, as drawn, reordered, with the locality path edited
    /// and again onto its own merge, about eleven milliseconds a chain in a
    /// debug build). The rarest class the property requires, a later run
    /// copying a base run under another number (and so renumbering its
    /// suspect test), fires in 255 of `MergeChainGenTests`' 1,000 chains,
    /// so 50 runs miss it with chance `(1 - 0.255)^50`, about 4 × 10^-7
    /// (25 would miss it with chance 6.3 × 10^-4); a path held as rows only
    /// and added back later fires in 263 (2.4 × 10^-7), a base holding rows
    /// only in 300, a copied run copied again in 303, a base holding an
    /// unlisted path in 312, a later run's unlisted path in 468, a later
    /// run's untested path in 492, a base listing a deleted path in 493 and
    /// every other required class in 514 or more.
    static let chainRuns = 50

    /// Idempotence: `again`, the merge of a run whose merge left `merged`
    /// merged once more onto `merged` itself, a snapshot `source` names,
    /// is the whole report `merged` but for what names the base and the
    /// deleted entries: its base is `source`, every run it copied names
    /// `source` as the snapshot it came from (`MutationRunRecord`'s
    /// header), and the deleted paths `merged` lists are gone, with their
    /// changed-test marks (a base's deleted paths are left out of its
    /// tree, `MutationMerge+Paths`, and the new tree lacks them, so they
    /// are in neither tree). Every path's hash is the base's then, so
    /// nothing is carried that wasn't, retested that wasn't, or dropped.
    static func checkIdempotent(_ merged: MutationReport, again: MutationReport, source: MutationSource) -> Bool {
        let expected = MutationReport(
            collectedAt: merged.collectedAt,
            complete: merged.complete,
            listsNotCovered: merged.listsNotCovered,
            mode: merged.mode,
            base: source,
            files: merged.files.filter { $0.disposition != .deleted },
            runs: merged.runs.map { run in
                run.carriedFrom == nil ? run : run.renumbered(run.ordinal, carriedFrom: source)
            },
            suspectTests: merged.suspectTests,
            mutants: merged.mutants,
            records: merged.records,
            attachments: merged.attachments,
            everyMutant: merged.everyMutant,
            dropped: merged.dropped,
            unmapped: merged.unmapped
        )
        let parts = [
            ("time", again.collectedAt == expected.collectedAt),
            ("completeness", again.complete == expected.complete),
            ("not-covered listing", again.listsNotCovered == expected.listsNotCovered),
            ("mode", again.mode == expected.mode),
            ("base", again.base == expected.base),
            ("files", again.files == expected.files),
            ("runs", again.runs == expected.runs),
            ("suspect tests", again.suspectTests == expected.suspectTests),
            ("rows", again.mutants == expected.mutants),
            ("records", again.records == expected.records),
            ("attachments", again.attachments == expected.attachments),
            ("totals", again.everyMutant == expected.everyMutant),
            ("dropped", again.dropped == expected.dropped),
            ("unmapped", again.unmapped == expected.unmapped)
        ]
        let held = again == expected
        let changed = parts.filter { $0.1 == false }.map(\.0)
        #expect(held, "idempotence: merging the run again onto its own merge changed its \(changed)")
        let moved = Set(again.files.map(\.path)).symmetricDifference(expected.files.map(\.path)).map(PBTTrace.ascii)
        #expect(moved.isEmpty, "idempotence: paths gained or lost \(moved.sorted())")
        return held
    }

    /// Run `index` (from 0) of a chain, `link`, applied to `base`: after
    /// `previous`, the run before it and the report its merge left, or as
    /// the first run when there is none; throws when its results file
    /// doesn't read.
    static func applied(
        _ link: MergeCase,
        run index: Int,
        after previous: (run: MergeBase.Run, report: MutationReport)?,
        to base: MergeBase
    ) throws -> MergeBase.Run {
        guard let previous else {
            return try base.applying(link)
        }
        return try base.applying(link, run: index, after: previous.run, merged: previous.report)
    }

    /// Every postcondition of one run of a chain: the shared checks of
    /// phases 25a and 25b on `merged`, `reordered` and `local`, and, when
    /// `again` (the run merged once more onto its own merge, a snapshot
    /// `source` names) is given, idempotence.
    static func checkRun(
        _ run: MergeBase.Run,
        merged: MutationMerge.Merged,
        reordered: MutationMerge.Merged,
        local: MutationMerge.Merged,
        again: (report: MutationReport, source: MutationSource)?
    ) -> Bool {
        let each = checkAll(run, merged: merged, reordered: reordered, local: local)
        let twice = again.map { checkIdempotent(merged.report, again: $0.report, source: $0.source) } ?? true
        return each && twice
    }

    /// Invariant: in a chain of two or three `--since` runs, each merged
    /// onto the previous run's report until one is incomplete, every
    /// run's merge meets every postcondition of a single merge with the
    /// previous merge as its base (the model's entries, the kept and fresh
    /// rows, completeness, the runs it names numbered from 0, locality of
    /// dispositions, stated order), and merging a run whose merge is
    /// complete again onto its own merge changes nothing but what names
    /// the base and the deleted entries it listed (a base's deleted paths
    /// are outside its tree).
    /// Why it holds: `MutationMerge.swift`'s header, as for
    /// `mergeFollowsTheModel`, read with a merged base: the base's tree is
    /// its files but the deleted (`MutationMerge+Paths`), its rows are
    /// those it kept, carried or fresh, and the runs it copied keep
    /// naming the run that tested them, copied again and renumbered when
    /// still named (`MutationReport.runs`, `MutationRunRecord`'s header:
    /// a carried run names the snapshot it came from); `MutationBase`'s
    /// header: the base of a `--since` run is the clean snapshot of the
    /// commit it names, refused when its results are incomplete.
    /// Why it might not: one fixture base, at most three runs of at most six
    /// drawn commands each (besides the paths a run covers or sweeps,
    /// `ChainGen`); a chain's first run draws the commands of phases 25a and
    /// 25b, and later runs no base command (the base is the previous
    /// merge's report) and no rows-only command (a path the first run held
    /// as rows only can be added back);
    /// each run tests its own commit and names its own suspect test; a
    /// fresh result on a production path of the new tree only (as
    /// `MergeSlot` assumes; `mergeFollowsTheModel` also draws one on a path
    /// held as rows only, which no chain does); the
    /// assumed bounds of `mergeFollowsTheModel` hold run by run; a chain
    /// stops at its first incomplete merge, so idempotence is claimed for
    /// complete merges only.
    /// Oracle: model (`MergeModel`) and postconditions, per run, and the
    /// metamorphic relation of a run merged twice; planted defects, each
    /// detected in 20 of 20 runs: carried rows, carried entries or the
    /// base's suspect tests keeping their base run numbers, a copied run
    /// keeping the snapshot an earlier merge copied it from, the
    /// run's own record numbered past every base run, the merge naming the
    /// chain's first base, the copied runs in reverse order; and, of steps
    /// 25a and 25b's, a changed path carried, a changed path that isn't
    /// production unresolved, a deleted path shown untested, the base's
    /// deleted entries kept in its tree, every row kept, the files in byte
    /// order rather than NFC, a fresh result's half of the retest condition
    /// dropped, the run's completeness ignored, and runs numbered from 1.
    /// Two need a base command, which only a chain's first run draws (and
    /// `mergeFollowsTheModel` detects both in 20 of 20): a selected path
    /// unlisted whatever its class, detected here in 20 of 20, and a path's
    /// class move ignored, detected less often here, in 17 of 20. A run
    /// named only by a carried entry left uncopied (a first run whose
    /// results only choose, then a later run carrying the chosen path) is
    /// detected in 39 of 40 runs here, and always by `entryOnlyChain`.
    /// Idempotence compares the whole report: whether the merge lists code
    /// no test ran, read from whether its base had a base of its own, is
    /// detected in 20 of 20. The review's checks run per run here too: the
    /// results dated by the base, a carried row keeping its base anchor and
    /// a deleted entry keeping its hash are each detected in 5 of 5 runs.
    /// The SwiftMutator review's: the rows of a path the base held as rows
    /// only kept though the new tree holds it again, by conservation, in
    /// 20 of 20 runs, and always by `rowsOnlyAddedBack`.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        in a chain of since runs each merged onto the previous report, every run's merge meets every \
        postcondition with the previous merge as its base, and a complete merge merged again onto itself \
        changes nothing but what names the base and the deleted entries it listed
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func chainsFollowTheModel() async throws {
        let base = try MergeBase.shared()
        let mapper = base.mapper
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.chainRuns), input: ChainGen.chains) { chain in
            PBTTrace.note(chain)
            var previous: (run: MergeBase.Run, report: MutationReport)?
            var (labels, held) = (Set<String>(), true)
            for (index, link) in chain.links.enumerated() where index == 0 || previous != nil {
                let applied = Result { try Self.applied(link, run: index, after: previous, to: base) }
                guard case .success(let run) = applied else {
                    Issue.record("run \(index + 1)'s results file didn't read (\(applied)): \(chain.testDescription)")
                    (previous, held) = (nil, false)
                    continue
                }
                let merged = MutationMerge(base: run.base, mapper: mapper, changes: run.changes)
                    .merged(results: run.results, run: run.record, suspects: run.suspects)
                let reordered = MutationMerge(base: run.reordered, mapper: mapper, changes: run.reorderedChanges)
                    .merged(results: run.results, run: run.record, suspects: run.suspects)
                let local = MutationMerge(base: run.base, mapper: mapper, changes: run.localChanges)
                    .merged(results: run.localResults, run: run.record, suspects: run.suspects)
                let snapshot = MergeBase.base(merged.report, at: MergeBase.commit(ofRun: index))
                let again = merged.report.complete ? MutationMerge(base: snapshot, mapper: mapper, changes: run.changes)
                    .merged(results: run.results, run: run.record, suspects: run.suspects) : nil
                labels.formUnion(ChainGen.labels(ofRun: index, in: run, merged: merged.report))
                let twice = again.map { (report: $0.report, source: snapshot.source) }
                held = Self.checkRun(run, merged: merged, reordered: reordered, local: local, again: twice) && held
                previous = merged.report.complete ? (run, merged.report) : nil
            }
            labels.forEach(tally.fire)
            if held == false {
                PBTTrace.firstFailure(chain, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(ChainGen.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
