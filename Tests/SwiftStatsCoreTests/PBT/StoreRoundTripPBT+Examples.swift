//
//  StoreRoundTripPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  P12.4's examples, each saving a chosen case over the Samples and
//  calling the round trip's and the normal form's shared checks: every
//  block and record saved in scan order, and every block saved with the
//  records and the lists the rows sort reversed, dated apart and with
//  Unicode killers, read back sorted and byte for byte.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension StoreRoundTripPBT {
    /// A case saving every block of the Samples, each record kept, in scan
    /// order or with the records and sorted lists reversed and the blocks
    /// dated apart (`reversed`), one mutant in five left out.
    static func wholeCase(reversed: Bool) -> StoreCase {
        StoreCase(
            blocks: Set(StoreBlock.allCases),
            keptRecords: (1 << StoreGen.recordCount) - 1,
            recordsReversed: reversed,
            listsReversed: reversed,
            mutantStride: StoreGen.mutantStrides.upperBound,
            mutantOffset: StoreGen.mutantOffsets.upperBound,
            killerOffset: 0,
            datedApart: reversed
        )
    }

    /// `blocks` as their rows normalise them.
    static func normalised(_ blocks: StoreBlocks) -> StoreBlocks {
        StoreBlocks(
            coverage: blocks.coverage.map { CoverageRows.normalized($0) },
            mutation: blocks.mutation.map { MutationRows.normalized($0) },
            build: blocks.build.map { BuildRows.normalized($0) },
            index: blocks.index.map { IndexRows.normalized($0) },
            deadCode: blocks.deadCode.map { DeadCodeRows.normalized($0) }
        )
    }

    @Test("every block of the Samples, with every record, reads back as its rows normalise it, and is normal")
    func wholeSamplesReadBack() throws {
        let base = try StoreSampleBase.make()
        let input = Self.wholeCase(reversed: false)
        let saved = base.snapshot(for: input)
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let id = try made.store.save(
            saved,
            coverageCollectedAt: input.coverageCollectedAt,
            indexCollectedAt: input.indexCollectedAt
        )
        let read = Result { ReadBack(report: try made.store.report(id: id), stored: try made.store.load(id: id)) }
        let once = Self.normalised(StoreBlocks(saved.report))

        #expect(Self.checkRoundTrip(input, saved: saved, expected: once, read: read))
        #expect(Self.checkNormalForm(
            input,
            saved: StoreBlocks(saved.report),
            once: once,
            twice: Self.normalised(once),
            scanOrder: once
        ))
        let stored = try read.get().stored
        #expect(StoreBlocks(stored).json.allSatisfy { $0 != nil })
        #expect(stored.candidates.count == base.properties.candidates.count && stored.couplingPairs.count == 2)
    }

    @Test("reversed records and lists read back in the scan JSON's order, dated apart, killers byte for byte")
    func reversedSamplesReadBack() throws {
        let base = try StoreSampleBase.make()
        let input = Self.wholeCase(reversed: true)
        let saved = base.snapshot(for: input)
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let id = try made.store.save(
            saved,
            coverageCollectedAt: input.coverageCollectedAt,
            indexCollectedAt: input.indexCollectedAt
        )
        let read = Result { ReadBack(report: try made.store.report(id: id), stored: try made.store.load(id: id)) }
        let once = Self.normalised(StoreBlocks(saved.report))
        let ordered = StoreBlocks(base.snapshot(for: input.inScanOrder).report)

        #expect(Self.checkRoundTrip(input, saved: saved, expected: once, read: read))
        #expect(Self.checkNormalForm(
            input,
            saved: StoreBlocks(saved.report),
            once: once,
            twice: Self.normalised(once),
            scanOrder: Self.normalised(ordered)
        ))
        let stored = try read.get().stored
        let killers = Set((stored.mutation?.report.mutants ?? []).flatMap(\.killedBy).map { Array($0.utf8) })
        #expect(killers.contains(Array("te\u{301}st()".utf8)) && killers.contains(Array("t\u{E9}st()".utf8)))
        #expect(stored.coverage?.collectedAt == StoreCase.coverageDate)
        #expect(stored.index?.report.records.map(\.key) == saved.report.records.map(\.key))
        #expect(saved.report.coverage?.records.map(\.key) != stored.coverage?.report.records.map(\.key))
    }
}
