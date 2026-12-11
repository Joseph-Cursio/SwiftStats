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
//  explicit accessors, which is scored through them. Each target's files
//  are its own, so a scan joins one target at a time, as the walk hands
//  it over (`SyntaxReduction`), and merges the parts: the records back in
//  their given order and the warnings in the order one join gives them.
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

        /// The records of target `name`, at `module` in the walk, with
        /// their matches renamed to name place 0 of a one-target walk, as
        /// a target's reduction reads them; no warnings.
        func slice(module: Int, named name: String) -> Self {
            var kept: [FunctionRecord] = []
            var renamed: [Match?] = []
            for (index, record) in records.enumerated() where record.module == name {
                kept.append(record)
                renamed.append(matches[index].flatMap { match in
                    match.module == module ? Match(module: 0, record: match.record) : nil
                })
            }
            return Self(records: kept, matches: renamed, warnings: [])
        }
    }

    /// One join of some records, before it is merged: the records, their
    /// matches and the join's warnings, each kind as merging needs it.
    struct Part: Sendable {
        /// The records, in their given order, scored and coupled.
        let records: [FunctionRecord]
        /// The SwiftCodeMetrics record joined to the record at the same
        /// place in `records`, or nil.
        let matches: [Match?]
        /// A warning for each record no score joined, by its place in
        /// `records`.
        let unscored: [Int: ScanWarning]
        /// A warning for each SwiftCodeMetrics record that joined no
        /// record, by join key.
        let unjoined: [String: ScanWarning]
        /// The coupling values' warnings, by file, line and message.
        let problems: [FunctionCouplingMapper.Problem]
    }

    /// A part and where it goes: the places of its records among all the
    /// records, and the place of its target in the walk its matches are
    /// to name, or nil to keep them as they are.
    struct Placed: Sendable {
        /// The place of each of the part's records among all the records.
        let places: [Int]
        /// The target's place in the walk, or nil.
        let module: Int?
        /// The part.
        let part: Part
    }

    /// `records` joined to `syntax`'s records, the byte order marks read
    /// from `files`, and given their coupling values.
    static func join(
        _ records: [FunctionRecord],
        syntax: PackageSyntax,
        files: [(module: String, file: ParsedFile)]
    ) -> Joined {
        let whole = part(records, syntax: syntax, files: files)
        return merged([Placed(places: Array(records.indices), module: nil, part: whole)], count: records.count)
    }

    /// `records` joined to `syntax`'s records, the byte order marks read
    /// from `files`, and given their coupling values, before merging.
    static func part(
        _ records: [FunctionRecord],
        syntax: PackageSyntax,
        files: [(module: String, file: ParsedFile)]
    ) -> Part {
        let marked = Set(files.filter(\.file.hasByteOrderMark).map(\.file.path))
        let (matched, scores) = scores(of: syntax, marked: marked)
        var unjoined = scores
        // A subscript with explicit accessors is scored through them.
        let accessorParents = Set(records.filter { $0.kind == .accessor }.compactMap(\.parentKey))
        var unscored: [Int: ScanWarning] = [:]
        var matches: [Match?] = []
        let scored = records.enumerated().map { place, record in
            var copy = record
            let key = joinKey(file: record.file, start: record.range.start, kind: record.kind.rawValue)
            let match = matched[key]
            copy.complexity = match.map { match in
                let function = syntax.modules[match.module].analysis.functions[match.record]
                return ComplexityScorer.complexity(of: function.complexity)
            }
            matches.append(match)
            unjoined[key] = nil
            let isScoredThroughAccessors = record.kind == .subscriptDeclaration && accessorParents.contains(record.key)
            if copy.complexity == nil, isScoredThroughAccessors == false {
                unscored[place] = ScanWarning(file: record.file, message: "no complexity score for \(record.key)")
            }
            return copy
        }
        let coupled = FunctionCouplingMapper.attach(
            to: Joined(records: scored, matches: matches, warnings: []),
            syntax: syntax
        )
        return Part(
            records: coupled.records,
            matches: matches,
            unscored: unscored,
            unjoined: unjoined,
            problems: coupled.problems
        )
    }

    /// The records `parts` hold, each at its place among `count` (a place
    /// no part fills is left out), their matches naming their parts'
    /// targets, and the warnings: the records' in
    /// record order, then the SwiftCodeMetrics records' by join key, then
    /// the coupling values' by file, line and message.
    static func merged(_ parts: [Placed], count: Int) -> Joined {
        var records: [FunctionRecord?] = Array(repeating: nil, count: count)
        var matches: [Match?] = Array(repeating: nil, count: count)
        var unscored: [(place: Int, warning: ScanWarning)] = []
        var unjoined: [String: ScanWarning] = [:]
        var problems: [FunctionCouplingMapper.Problem] = []
        for placed in parts {
            let part = placed.part
            for (index, place) in placed.places.enumerated() {
                records[place] = part.records[index]
                matches[place] = part.matches[index].map { match in
                    Match(module: placed.module ?? match.module, record: match.record)
                }
                if let warning = part.unscored[index] {
                    unscored.append((place, warning))
                }
            }
            unjoined.merge(part.unjoined) { first, _ in first }
            problems += part.problems
        }
        let warnings = unscored.sorted { $0.place < $1.place }.map(\.warning)
            + unjoined.keys.sorted().compactMap { unjoined[$0] }
            + problems.sorted(by: FunctionCouplingMapper.Problem.precedes).map { problem in
                ScanWarning(file: problem.file, message: problem.message)
            }
        let kept = records.indices.compactMap { place in
            records[place].map { (record: $0, match: matches[place]) }
        }
        return Joined(records: kept.map(\.record), matches: kept.map(\.match), warnings: warnings)
    }

    /// The place of each of `syntax`'s records by join key, the byte order
    /// marks of the files in `marked` counted in line 1's columns, and the
    /// warning each one gives when it joins no record.
    private static func scores(
        of syntax: PackageSyntax,
        marked: Set<String>
    ) -> (matched: [String: Match], unjoined: [String: ScanWarning]) {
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
        return (matched, unjoined)
    }

    /// Where a record starts, and what kind it is.
    private static func joinKey(file: String, start: SourcePosition, kind: String) -> String {
        "\(file)|\(start.line)|\(start.column)|\(kind)"
    }
}
