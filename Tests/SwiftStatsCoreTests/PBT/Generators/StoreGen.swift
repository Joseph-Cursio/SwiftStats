//
//  StoreGen.swift
//  SwiftStatsCoreTests
//
//  Decisions over the Samples for the store round trip (P12.4, design
//  §4.5; U4: no snapshot generator): each block saved or left out, a
//  subset of the scan's records in scan order or reversed, the lists the
//  rows sort reversed or not, one mutant in every two to five left out,
//  where the Unicode killers start, and the coverage and T1 results dated
//  apart or not. Every decision is even, so each class a property
//  requires comes in about half the runs or more. Every branch is total
//  (no filter, so nothing is rejected).
//

import PropertyBased

/// Generators of store round-trip cases.
enum StoreGen {
    /// How many records the base's scan holds (forced:
    /// `IndexStoreSamples`' library, `one()`, `two()` and `testOne()`).
    static let recordCount = 3
    /// Every subset of the blocks, as a mask.
    static let blockMasks = 0...((1 << StoreBlock.allCases.count) - 1)
    /// Every subset of the records, as a mask.
    static let recordMasks = 0...((1 << recordCount) - 1)
    /// How far apart the mutants left out are (assumed: one in two to one
    /// in five leaves out a different set each time, and keeps most).
    static let mutantStrides = 2...5
    /// Which mutant of a stride is left out, taken modulo the stride.
    static let mutantOffsets = 0...(mutantStrides.upperBound - 1)
    /// Where the killers start.
    static let killerOffsets = 0...(StoreSampleBase.killers.count - 1)

    /// A store round-trip case.
    static let cases = zip(
        Gen<Int>.value(in: blockMasks),
        Gen<Int>.value(in: recordMasks),
        Gen.bool,
        Gen.bool,
        Gen<Int>.value(in: mutantStrides),
        Gen<Int>.value(in: mutantOffsets),
        Gen<Int>.value(in: killerOffsets),
        Gen.bool
    )
    .map { blocks, records, recordsReversed, listsReversed, stride, offset, killers, dated in
        StoreCase(
            blocks: StoreBlock.blocks(in: blocks),
            keptRecords: records,
            recordsReversed: recordsReversed,
            listsReversed: listsReversed,
            mutantStride: stride,
            mutantOffset: offset,
            killerOffset: killers,
            datedApart: dated
        )
    }
}
