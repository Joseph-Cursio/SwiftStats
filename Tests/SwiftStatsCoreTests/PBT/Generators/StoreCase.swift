//
//  StoreCase.swift
//  SwiftStatsCoreTests
//
//  The decisions behind one store round-trip input (P12.4), applied to the
//  Samples by `StoreSampleBase`: which blocks are saved, which of the
//  scan's records are kept and in which order, whether the lists the
//  rows put back in the scan JSON's order are reversed, which mutants are
//  left out and which Unicode names kill the rest, and whether the
//  coverage and the T1 results are dated apart from the snapshot, as when
//  carried from an earlier scan.
//

import Testing

/// The decisions behind a store round-trip case.
struct StoreCase: Sendable, CustomTestStringConvertible {
    /// The date coverage is saved as collected at when dated apart.
    static let coverageDate = "2026-12-01T09:30:00Z"
    /// The date T1 results are saved as collected at when dated apart.
    static let indexDate = "2026-11-30T18:45:00Z"

    /// The blocks saved.
    let blocks: Set<StoreBlock>
    /// The scan's records kept, a bit per record in scan order, the first
    /// record the lowest bit.
    let keptRecords: Int
    /// Whether the kept records are saved in reverse scan order.
    let recordsReversed: Bool
    /// Whether the lists the rows sort are saved reversed.
    let listsReversed: Bool
    /// Every `mutantStride`-th mutant is left out.
    let mutantStride: Int
    /// Which mutant of each stride is left out, modulo `mutantStride`.
    let mutantOffset: Int
    /// Where the kept mutants' Unicode killers start among
    /// `StoreSampleBase.killers`.
    let killerOffset: Int
    /// Whether the coverage and the T1 results are dated apart.
    let datedApart: Bool

    /// The case with the lists the rows sort in the scan's order.
    var inScanOrder: Self {
        Self(
            blocks: blocks,
            keptRecords: keptRecords,
            recordsReversed: recordsReversed,
            listsReversed: false,
            mutantStride: mutantStride,
            mutantOffset: mutantOffset,
            killerOffset: killerOffset,
            datedApart: datedApart
        )
    }

    /// The date the coverage is saved as collected at, or nil for the
    /// snapshot's own.
    var coverageCollectedAt: String? {
        datedApart ? Self.coverageDate : nil
    }

    /// The date the T1 results are saved as collected at, or nil for the
    /// snapshot's own.
    var indexCollectedAt: String? {
        datedApart ? Self.indexDate : nil
    }

    /// The case, as a failure report shows it.
    var testDescription: String {
        let saved = blocks.sorted().map(\.rawValue).joined(separator: ", ")
        return "saving [\(saved)], records mask \(keptRecords)\(recordsReversed ? " reversed" : ""), "
            + "lists \(listsReversed ? "reversed" : "in scan order"), mutant \(mutantOffset % mutantStride) of "
            + "every \(mutantStride) left out, killers from \(killerOffset)\(datedApart ? ", dated apart" : "")"
    }

    /// Whether `block` is saved.
    func saves(_ block: StoreBlock) -> Bool {
        blocks.contains(block)
    }

    /// Whether the record at `position` in scan order is kept.
    func keeps(record position: Int) -> Bool {
        keptRecords >> position & 1 == 1
    }

    /// Whether the mutant at `position` in the Samples' results is kept.
    func keeps(mutant position: Int) -> Bool {
        position % mutantStride != mutantOffset % mutantStride
    }
}
