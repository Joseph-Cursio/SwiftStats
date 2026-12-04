//
//  CheckerSegmentGen.swift
//  SwiftStatsCoreTests
//
//  Coverage inputs inside what `Scripts/coverage-check.py`'s
//  `build_segments` and `line_stats` read, for the differential exporter
//  (design §6): a record's regions, well nested as llvm writes them
//  (`CoverageRegionGen.regions`), or a file's export segments, sorted by
//  line, then column, with `CoverageGen`'s steps, columns, flag rates,
//  counts and anchors, each in a form llvm's segment builder writes: a
//  segment with no count has count 0 and starts no gap; one with a count
//  may enter a region, start a gap, or both (an empty region inside a gap
//  region enters with the gap's count). Left out by construction:
//  segments in no order (the export's decoder refuses such a file, design
//  B3, and `line_stats` would never return on it); a gap past
//  `CoverageGen.gapCap` lines (`line_stats` walks every line of one, so a
//  gap of 10^12 lines would never end); counts below 0, which llvm never
//  writes (the export's counts are unsigned; the two sides judge a line
//  partly run by `<= 0` and `== 0`); and a count, or a gap, on a segment
//  with no count. A saturated count is sometimes spelled past
//  `Int64.max`, as llvm-cov writes an unsigned count, which both sides
//  read as `Int64.max`.
//

import PropertyBased
@testable import SwiftStatsCore

/// Coverage regions and segments both segment readers take.
enum CheckerSegmentGen {
    /// The unsigned spellings of a saturated count: one past `Int64.max`,
    /// and `UInt64.max`.
    static let spellings: [UInt64] = [UInt64(Int64.max) + 1, UInt64.max]
    /// The share of cases whose saturated counts are spelled unsigned.
    static let unsignedRate: Float = 0.5
    /// Weight of a region list among the cases.
    static let regionWeight = 1.0
    /// Weight of a segment list among the cases.
    static let segmentWeight = 1.0

    /// A step between lines: none, one, short, or long, up to the gap cap.
    static let lineStep = Gen.frequency(
        (CoverageGen.nearWeight, Gen<Int>.value(in: 0...1)),
        (CoverageGen.shortWeight, Gen<Int>.value(in: CoverageGen.shortStep)),
        (CoverageGen.classWeight, Gen<Int>.value(in: CoverageGen.longStep))
    )

    /// One segment as llvm writes one: with no count, a count of 0 and no
    /// gap; with one, any of `CoverageGen.count`'s (never below 0).
    static let segment = zip(
        lineStep,
        Gen<Int>.value(in: CoverageGen.columnStep),
        Gen.bool(CoverageGen.countedRate),
        Gen.bool(CoverageGen.entryRate),
        Gen.bool(CoverageGen.gapRate),
        CoverageGen.count
    )
    .map { step, column, counted, entry, gap, count in
        SegmentListDraft.Segment(
            lineStep: step,
            columnStep: column,
            hasCount: counted,
            isRegionEntry: entry,
            isGapRegion: counted && gap,
            executionCount: counted ? count : 0
        )
    }

    /// A sorted segment list, its lines starting at 1, at or below 0, at
    /// `Int.min`, or ending on `Int.max`.
    static let segments = zip(segment.array(of: CoverageGen.segmentCount), CoverageGen.anchor)
        .map { segments, anchor in SegmentListDraft(segments: segments, anchor: anchor, move: nil) }

    /// One case: regions or segments, and how a saturated count is spelled.
    static let input = zip(
        Gen.frequency(
            (regionWeight, CoverageRegionGen.regions.map { SegmentCase.Input.regions($0.regions) }),
            (segmentWeight, segments.map { SegmentCase.Input.segments($0.built) })
        ),
        Pick.element(of: spellings).optional(valueRate: unsignedRate)
    )
    .map(SegmentCase.init)
    .eraseToAny()
}
