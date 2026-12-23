//
//  CodeFixture.swift
//  SwiftStatsCoreTests
//
//  Function families and clone units read from a source text, for tests of
//  the code divergent clones compares (PRD §8).
//

import Foundation
@testable import SwiftStatsCore

/// Families and units of source texts.
enum CodeFixture {
    /// A column past the end of any fixture line.
    private static let endColumn = 200

    /// The families of `source` at `file` in module `Lib`, in source order.
    static func families(_ source: String, file: String) -> [FunctionFamily] {
        let rows = HistoryParser.parse(source, path: file, module: "Lib", isTest: false).rows
        return FunctionFamily.families(rows).sorted { $0.startLine < $1.startLine }
    }

    /// The code of `source` at `file` in module `Lib`.
    static func code(_ source: String, file: String) -> FileCode? {
        SourceDecoding.parsedFile(Data(source.utf8), path: file).map { FileCode($0, module: "Lib") }
    }

    /// A unit covering `family` whole.
    static func whole(_ family: FunctionFamily) -> CloneUnit {
        CloneUnit(
            family: family,
            lines: family.strippedLines,
            start: family.startLine,
            end: family.root?.endLine ?? family.startLine,
            whole: true,
            fragment: nil
        )
    }

    /// A unit covering lines `lines` of `family`.
    static func fragment(_ family: FunctionFamily, lines: ClosedRange<Int>) -> CloneUnit {
        let range = SourceSpan(
            start: SourcePosition(line: lines.lowerBound, column: 1),
            end: SourcePosition(line: lines.upperBound, column: endColumn)
        )
        return CloneUnit(
            family: family,
            lines: lines.count,
            start: lines.lowerBound,
            end: lines.upperBound,
            whole: false,
            fragment: range
        )
    }
}
