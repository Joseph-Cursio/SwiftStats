//
//  CollectedFile.swift
//  SwiftStatsCoreTests
//
//  What a structural identity property compares of one file, before or
//  after an edit (design §4.2): its raw records, those records after
//  `KeyCollisions.resolve` with the warnings it gave, the lines its
//  top-level statements span, and each statement's first and last line.
//  Each test computes them in its own body (design D3) and hands them
//  here, so the shared check never calls a subject.
//

@testable import SwiftStatsCore

/// One file's records, raw and resolved, and its top-level statements' lines.
struct CollectedFile: Sendable {
    /// The records the collector gave, in its order.
    let records: [FunctionRecord]
    /// The records after collisions were resolved, in the same order.
    let resolved: [FunctionRecord]
    /// The messages of the warnings resolving gave, in its order.
    let warnings: [String]
    /// The lines, from 1, the file's top-level statements span.
    let statementLines: Set<Int>
    /// Each top-level statement's first through last line, from 1, in
    /// order.
    let statementSpans: [ClosedRange<Int>]

    /// The facts of a file whose collector gave `records`, resolved as
    /// `resolution`, with top-level statements on `statementLines`, each
    /// spanning one of `statementSpans`.
    init(
        records: [FunctionRecord],
        resolution: (records: [FunctionRecord], warnings: [ScanWarning]),
        statementLines: Set<Int>,
        statementSpans: [ClosedRange<Int>]
    ) {
        self.records = records
        resolved = resolution.records
        warnings = resolution.warnings.map(\.message)
        self.statementLines = statementLines
        self.statementSpans = statementSpans
    }
}
