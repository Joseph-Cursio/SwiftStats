//
//  SyntaxRecordJoin.swift
//  SwiftStatsCore
//
//  Joins the syntax walk's records to SwiftStats' function records (PRD
//  §7.3; M7b, design §3.1), once, by position: the two tools find the same
//  declarations, so a record and SwiftCodeMetrics' share a file, a start
//  line and column, and a kind. SwiftStats counts a byte order mark in
//  line 1's columns and SwiftCodeMetrics doesn't, so its line-1 columns
//  are shifted by the mark's length. The join fills each record's
//  complexity from the module pass's record, which equals the file pass's
//  plus coupling, and its coupling values from the same record
//  (`FunctionCouplingMapper`), and keeps which record joined.
//  SwiftCodeMetrics also scores functions declared in a macro's arguments,
//  which SwiftStats keeps no record for. Those scores, and any other that
//  joins no record, are reported as warnings rather than dropped (PRD
//  §12), and so is a record that joins no score, except a subscript with
//  explicit accessors, which is scored through them.
//

import SwiftCodeMetrics

/// Joins SwiftCodeMetrics' records to SwiftStats'.
enum SyntaxRecordJoin {
    /// Where a joined SwiftCodeMetrics record is in the walk: its target's
    /// place in `PackageSyntax.modules`, and its place in that target's
    /// `analysis.functions`.
    struct Match: Hashable, Sendable {
        /// The target's place in `PackageSyntax.modules`.
        let module: Int
        /// The record's place in the target's `analysis.functions`.
        let record: Int
    }

    /// The records with their complexity and coupling, the
    /// SwiftCodeMetrics record each one joined, and the join's warnings.
    struct Joined: Sendable {
        /// The records, in their given order, each with its complexity
        /// and coupling when a SwiftCodeMetrics record joined it (and a
        /// subscript with explicit accessors with the coupling its
        /// accessors place on it).
        let records: [FunctionRecord]
        /// The SwiftCodeMetrics record joined to the record at the same
        /// place in `records`, or nil.
        let matches: [Match?]
        /// A warning for each record no SwiftCodeMetrics record joined
        /// (subscripts scored through their accessors aside), in record
        /// order, then one for each SwiftCodeMetrics record that joined no
        /// record, by join key, then the coupling values' warnings, by
        /// file, line and message.
        let warnings: [ScanWarning]
    }

    /// `records` joined to `syntax`'s records, the byte order marks read
    /// from `files`, and given their coupling values.
    static func join(
        _ records: [FunctionRecord],
        syntax: PackageSyntax,
        files: [(module: String, file: ParsedFile)]
    ) -> Joined {
        let marked = Set(files.filter(\.file.hasByteOrderMark).map(\.file.path))
        var matched: [String: Match] = [:]
        var unjoined: [String: ScanWarning] = [:]
        for (moduleIndex, module) in syntax.modules.enumerated() {
            for file in module.files {
                for index in file.records {
                    let function = module.analysis.functions[index]
                    guard let kind = function.kind.swiftStatsKind, let lines = function.lines else {
                        continue
                    }
                    let isAfterMark = lines.startLine == 1 && marked.contains(file.path)
                    let column = lines.startColumn + (isAfterMark ? ParsedFile.byteOrderMarkLength : 0)
                    let start = SourcePosition(line: lines.startLine, column: column)
                    let key = joinKey(file: file.path, start: start, kind: kind)
                    matched[key] = Match(module: moduleIndex, record: index)
                    let message = "complexity of \(function.name) at line \(lines.startLine) "
                        + "(inside a macro's arguments?) joins no record"
                    unjoined[key] = ScanWarning(file: file.path, message: message)
                }
            }
        }
        // A subscript with explicit accessors is scored through them.
        let accessorParents = Set(records.filter { $0.kind == .accessor }.compactMap(\.parentKey))
        var warnings: [ScanWarning] = []
        var joined = Set<String>()
        var matches: [Match?] = []
        let scored = records.map { record in
            var copy = record
            let key = joinKey(file: record.file, start: record.range.start, kind: record.kind.rawValue)
            let match = matched[key]
            copy.complexity = match.map { match in
                let function = syntax.modules[match.module].analysis.functions[match.record]
                return ComplexityScorer.complexity(of: function.complexity)
            }
            matches.append(match)
            joined.insert(key)
            let isScoredThroughAccessors = record.kind == .subscriptDeclaration && accessorParents.contains(record.key)
            if copy.complexity == nil, isScoredThroughAccessors == false {
                warnings.append(ScanWarning(file: record.file, message: "no complexity score for \(record.key)"))
            }
            return copy
        }
        for key in Set(matched.keys).subtracting(joined).sorted() {
            if let warning = unjoined[key] {
                warnings.append(warning)
            }
        }
        let scoredOnly = Joined(records: scored, matches: matches, warnings: warnings)
        return FunctionCouplingMapper.attach(to: scoredOnly, syntax: syntax)
    }

    /// Where a record starts, and what kind it is.
    private static func joinKey(file: String, start: SourcePosition, kind: String) -> String {
        "\(file)|\(start.line)|\(start.column)|\(kind)"
    }
}
