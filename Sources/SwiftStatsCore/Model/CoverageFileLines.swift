//
//  CoverageFileLines.swift
//  SwiftStatsCore
//
//  A kept file's line coverage (M5): every mapped line's count by
//  llvm-cov's file line rule, the same lines `llvm-cov export -format=lcov`
//  gives, the ranges an inactive `#if` skips, and what it says of the crash
//  markers the lines' counts don't settle. Scope totals, markers and clone copies read these.
//

/// One kept file's line data.
public struct CoverageFileLines: Codable, Hashable, Sendable {
    /// Path of the file, relative to the package root.
    public let file: String
    /// Its mapped lines, in runs of one count, by line.
    public let lines: [CoverageLineRun]
    /// The lines skipped regions cover, sorted.
    public let skipped: [CoverageLineRange]
    /// Its crash markers on lines whose count doesn't say whether they
    /// ran, by line, then rule; none in coverage collected before issue 65.
    public let markers: [CoverageMarkerLine]
    /// Whether the file is generated; false in coverage collected before
    /// issue 65, which doesn't say.
    public let generated: Bool

    /// Creates a file's lines. Fields are documented on their properties.
    public init(
        file: String,
        lines: [CoverageLineRun],
        skipped: [CoverageLineRange],
        markers: [CoverageMarkerLine],
        generated: Bool
    ) {
        self.file = file
        self.lines = lines
        self.skipped = skipped
        self.markers = markers
        self.generated = generated
    }
}
