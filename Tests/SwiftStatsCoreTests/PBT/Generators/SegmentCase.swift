//
//  SegmentCase.swift
//  SwiftStatsCoreTests
//
//  One case of the differential exporter's `segments` mode: a record's
//  regions or a file's export segments, and how a saturated count is
//  written. `json` is the input as the case file holds it, in the export's
//  own array forms, which both sides then read: a region
//  `[lineStart, columnStart, lineEnd, columnEnd, count, fileID,
//  expandedFileID, kind]`, a segment `[line, column, count, hasCount,
//  isRegionEntry, isGapRegion]`, every number written whole, never through
//  a floating-point number, and an `Int64.max` count as the unsigned
//  spelling when one is set.
//

@testable import SwiftStatsCore

/// A `segments` case.
struct SegmentCase: Sendable {
    /// What the case holds.
    enum Input: Sendable {
        /// A record's regions, well nested.
        case regions([CoverageRegion])
        /// A file's export segments, sorted by line, then column.
        case segments([CoverageSegment])
    }

    /// What the case holds.
    let input: Input
    /// How every `Int64.max` count is written; nil to write it as is.
    let saturatedSpelling: UInt64?

    /// `regions` or `segments`, as the case file names its input.
    var kind: String {
        switch input {
        case .regions:
            "regions"

        case .segments:
            "segments"
        }
    }

    /// The input as a JSON array of the export's arrays.
    var json: String {
        switch input {
        case .regions(let regions):
            Self.array(regions.map { region in
                [
                    String(region.start.line),
                    String(region.start.column),
                    String(region.end.line),
                    String(region.end.column),
                    written(region.executionCount),
                    String(region.fileID),
                    String(region.expandedFileID),
                    String(region.kind)
                ]
            })

        case .segments(let segments):
            Self.array(segments.map { segment in
                Self.fields(of: segment, count: written(segment.executionCount))
            })
        }
    }

    /// `rows` as a JSON array of arrays of the JSON values given.
    static func array(_ rows: [[String]]) -> String {
        "[" + rows.map { "[" + $0.joined(separator: ",") + "]" }.joined(separator: ",") + "]"
    }

    /// `segment`'s six fields as JSON values, its count written `count`.
    static func fields(of segment: CoverageSegment, count: String) -> [String] {
        [
            String(segment.line),
            String(segment.column),
            count,
            String(segment.hasCount),
            String(segment.isRegionEntry),
            String(segment.isGapRegion)
        ]
    }

    /// `count` as this case writes it.
    func written(_ count: Int64) -> String {
        guard count == Int64.max, let saturatedSpelling else {
            return String(count)
        }
        return String(saturatedSpelling)
    }
}
