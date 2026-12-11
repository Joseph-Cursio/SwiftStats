//
//  LegacyComplexityJoin.swift
//  SwiftStatsCoreTests
//
//  The complexity join SwiftStats made before M7b's one walk (step 2b),
//  kept as the reference the walk's join is checked against: each file
//  scored on its own with `SwiftCodeMetrics.functionMetrics`, given the
//  target's name as its module, and the scores joined to the records by
//  file, start position and kind, line-1 columns shifted by a byte order
//  mark's length. The body is `ComplexityScorer.score` as it stood at
//  `c281da7`, with the library's own scores kept by join key beside the
//  records, so a test can compare them with the module pass's.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

/// The pre-M7b complexity join.
enum LegacyComplexityJoin {
    /// The join's outcome.
    struct Outcome {
        /// The records with their scores.
        let records: [SwiftStatsCore.FunctionRecord]
        /// A warning for each record the library gave no score, then one
        /// for each score that joined no record.
        let warnings: [ScanWarning]
        /// The library's scores, by join key.
        let scores: [String: ComplexityScores]
    }

    /// The UTF-8 byte order mark's length, which SwiftStats counts on line 1.
    private static let byteOrderMarkLength = 3

    /// `records` with their scores, and a warning for each record the
    /// library gave no score.
    static func score(
        _ records: [SwiftStatsCore.FunctionRecord],
        files: [(module: String, file: ParsedFile)],
        ignoresCaseStatements: Bool
    ) -> Outcome {
        var options = MetricsOptions()
        options.complexity.swiftLintIgnoresCaseStatements = ignoresCaseStatements
        var scores: [String: ComplexityScores] = [:]
        var unjoined: [String: ScanWarning] = [:]
        for (module, file) in files {
            let analysis = SwiftCodeMetrics.functionMetrics(
                of: SourceFileInput(path: file.path, tree: file.tree),
                module: module,
                options: options
            )
            for function in analysis.functions {
                guard let kind = function.kind.swiftStatsKind, let lines = function.lines else {
                    continue
                }
                let isAfterMark = lines.startLine == 1 && file.hasByteOrderMark
                let column = lines.startColumn + (isAfterMark ? byteOrderMarkLength : 0)
                let start = SourcePosition(line: lines.startLine, column: column)
                let key = joinKey(file: file.path, start: start, kind: kind)
                scores[key] = function.complexity
                let message = "complexity of \(function.name) at line \(lines.startLine) "
                    + "(inside a macro's arguments?) joins no record"
                unjoined[key] = ScanWarning(file: file.path, message: message)
            }
        }
        // A subscript with explicit accessors is scored through them.
        let accessorParents = Set(records.filter { $0.kind == .accessor }.compactMap(\.parentKey))
        var warnings: [ScanWarning] = []
        var joined = Set<String>()
        let scored = records.map { record in
            var copy = record
            let key = joinKey(record)
            copy.complexity = scores[key].map(ComplexityScorer.complexity(of:))
            joined.insert(key)
            let isScoredThroughAccessors = record.kind == .subscriptDeclaration && accessorParents.contains(record.key)
            if copy.complexity == nil, isScoredThroughAccessors == false {
                warnings.append(ScanWarning(file: record.file, message: "no complexity score for \(record.key)"))
            }
            return copy
        }
        for key in Set(scores.keys).subtracting(joined).sorted() {
            if let warning = unjoined[key] {
                warnings.append(warning)
            }
        }
        return Outcome(records: scored, warnings: warnings, scores: scores)
    }

    /// Where `record` starts, and what kind it is.
    static func joinKey(_ record: SwiftStatsCore.FunctionRecord) -> String {
        joinKey(file: record.file, start: record.range.start, kind: record.kind.rawValue)
    }

    /// Where a record starts, and what kind it is.
    private static func joinKey(file: String, start: SourcePosition, kind: String) -> String {
        "\(file)|\(start.line)|\(start.column)|\(kind)"
    }
}
