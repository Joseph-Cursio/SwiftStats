//
//  StoreRoundTripPBT+NormalForm.swift
//  SwiftStatsCoreTests
//
//  P12.4's second clause: each block's rows normalise it to a fixed point,
//  keeping its contents (normalising only reorders its lists), so
//  normalising twice changes nothing, and the lists the rows put back in
//  the scan JSON's order may come in any order. Its labels, check,
//  property and run count; its examples and planted defects are in
//  `StoreRoundTripPBT+Examples`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension StoreRoundTripPBT {
    /// The normal form's base runs: 100, more than the round trip's 25,
    /// since a run saves nothing (it normalises three times in memory,
    /// about 3 milliseconds); the design's 25 is the store's. Its rarest
    /// required class, lists reversed, came in 472 of `StoreGenTests`'
    /// 1,000 draws; design D14: `(1 - 0.472)^100`, about 2 * 10^-28.
    static let normalFormRuns = 100

    /// The classes the normal form must reach: each block saved, a record
    /// left out, the lists either way and killers saved.
    static let normalFormAntecedents = StoreBlock.allCases.map(saved)
        + [recordLeftOut, listsReversed, listsInOrder, killersSaved]

    /// How `once`, `twice` and `scanOrder` (`input`'s blocks normalised,
    /// normalised again, and normalised from the lists in scan order)
    /// break the normal form, given `saved`, the blocks as saved: one
    /// sentence each. A block is normalised exactly when saved, with the
    /// contents saved (its JSON with every list sorted: the rows hold the
    /// report whole, and only put its lists in order); normalising again
    /// gives the same blocks, by value and JSON bytes, and so does
    /// normalising the lists in scan order.
    static func normalFormBreaches(
        saved: StoreBlocks,
        once: StoreBlocks,
        twice: StoreBlocks,
        scanOrder: StoreBlocks
    ) -> [String] {
        let present = { (blocks: StoreBlocks) in blocks.json.map { $0 != nil } }
        let changed = zip(StoreBlocks.names, zip(saved.contents, once.contents)).filter { _, pair in
            pair.0 != nil && pair.1 != nil && pair.0 != pair.1
        }
        .map(\.0)
        return [
            (present(once) == present(saved), "normalises to blocks \(present(once)), saved \(present(saved))"),
            (changed.isEmpty, "changes the contents of \(changed) normalising them, not only their lists' order"),
            (twice.isSame(as: once), "changes a block normalising it again"),
            (scanOrder.isSame(as: once), "normalises a block differently from its lists in scan order")
        ]
        .filter { $0.0 == false }
        .map(\.1)
    }

    /// Whether `input`'s blocks keep the normal form, as
    /// `normalFormBreaches` reads them; records an issue for each breach.
    static func checkNormalForm(
        _ input: StoreCase,
        saved: StoreBlocks,
        once: StoreBlocks,
        twice: StoreBlocks,
        scanOrder: StoreBlocks
    ) -> Bool {
        CarryLaws.report(
            normalFormBreaches(saved: saved, once: once, twice: twice, scanOrder: scanOrder),
            subject: input.testDescription
        )
    }

    // MARK: P12.4, the normal form

    /// Invariant: each block's rows normalise it to a fixed point that
    /// keeps its contents, whatever the order of the lists they put back
    /// in the scan JSON's order.
    /// Why it holds: each rows type's header ("The rows hold the report
    /// whole, and it is put back together in the scan JSON's order, so a
    /// scan builds its ... results through them") and its `report()` doc,
    /// which names each list's order; a scan's JSON is what its rows give,
    /// so it must be what they give again.
    /// Why it might not: one small library and the Samples' blocks;
    /// reversing is one order of many, and leaves alone what the rows keep
    /// as stored (coverage's unmapped entries, the index's listings, the
    /// mutation runs); contents are compared with every list sorted, so a
    /// list put in the wrong order is left to the order clauses and the
    /// round trip.
    /// Oracle: the saved block, lists sorted (so the round trip's expected
    /// value, which the same rows build, is checked against what was
    /// saved); idempotence and order independence, by value and JSON
    /// bytes; planted defects (in a scratch copy) listed in the step
    /// notes, each detected in 20 of 20 runs.
    /// Tier: Strict (stop-ship).
    @Test(
        "normalising a block keeps its contents, normalising twice changes nothing, nor does the lists' order",
        .timeLimit(PBTBudget.timeLimit)
    )
    func normalisingIsAFixedPoint() async throws {
        let base = try StoreSampleBase.make()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        // Each block of `blocks` as its rows normalise it.
        func normalised(_ blocks: StoreBlocks) -> StoreBlocks {
            StoreBlocks(
                coverage: blocks.coverage.map { CoverageRows.normalized($0) },
                mutation: blocks.mutation.map { MutationRows.normalized($0) },
                build: blocks.build.map { BuildRows.normalized($0) },
                index: blocks.index.map { IndexRows.normalized($0) },
                deadCode: blocks.deadCode.map { DeadCodeRows.normalized($0) }
            )
        }
        await propertyCheck(count: PBTBudget.runs(Self.normalFormRuns), input: StoreGen.cases) { input in
            PBTTrace.note(input)
            Self.labels(of: input, in: base).forEach(tally.fire)
            let saved = StoreBlocks(base.snapshot(for: input).report)
            let once = normalised(saved)
            let twice = normalised(once)
            let scanOrder = normalised(StoreBlocks(base.snapshot(for: input.inScanOrder).report))
            if Self.checkNormalForm(input, saved: saved, once: once, twice: twice, scanOrder: scanOrder) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.normalFormAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
