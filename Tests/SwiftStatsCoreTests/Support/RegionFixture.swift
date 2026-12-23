//
//  RegionFixture.swift
//  SwiftStatsCoreTests
//
//  Regions of made-up coverage entries, for tests of what they say.
//

@testable import SwiftStatsCore

/// Makes parts of a coverage export.
enum RegionFixture {
    /// The region over `columns` of line 1, of `kind`, in file `fileID`,
    /// that ran `count` times.
    static func region(_ columns: Range<Int>, _ count: Int64, kind: Int, fileID: Int) -> CoverageRegion {
        CoverageRegion(
            start: SourcePosition(line: 1, column: columns.lowerBound),
            end: SourcePosition(line: 1, column: columns.upperBound),
            executionCount: count,
            fileID: fileID,
            expandedFileID: 0,
            kind: kind
        )
    }

    /// The code region over `columns` of line 1 that ran `count` times.
    static func region(_ columns: Range<Int>, _ count: Int64) -> CoverageRegion {
        region(columns, count, kind: CoverageRegion.codeKind, fileID: 0)
    }

    /// The code region over `columns` of line 1, in file `fileID`.
    static func region(_ columns: Range<Int>, _ count: Int64, fileID: Int) -> CoverageRegion {
        region(columns, count, kind: CoverageRegion.codeKind, fileID: fileID)
    }

    /// The region of `kind` over `columns` of line 1.
    static func region(_ columns: Range<Int>, _ count: Int64, kind: Int) -> CoverageRegion {
        region(columns, count, kind: kind, fileID: 0)
    }
}
