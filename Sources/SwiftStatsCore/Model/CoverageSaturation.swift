//
//  CoverageSaturation.swift
//  SwiftStatsCore
//
//  Where a kept file holds a saturated count (M5): `Int64.max` or more,
//  from counter updates lost in parallel test processes. It reads as
//  covered.
//

/// A line holding a saturated count.
public struct CoverageSaturation: Codable, Hashable, Sendable {
    /// Path of the file, relative to the package root.
    public let file: String
    /// The line a saturated region or segment starts on.
    public let line: Int

    /// Creates a place. Fields are documented on their properties.
    public init(file: String, line: Int) {
        self.file = file
        self.line = line
    }

    /// The places in `file` where `counts` (by line) are saturated.
    static func places(of counts: [(line: Int, count: Int64)], in file: String) -> [Self] {
        counts.filter { CoverageCount.isSaturated($0.count) }.map { Self(file: file, line: $0.line) }
    }

    /// Places by file, in NFC by its bytes (decided 2026-12-08), then
    /// line: the order the mapping lists them in, which the run's row
    /// keeps.
    static func order(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        return lhs.line < rhs.line
    }
}
