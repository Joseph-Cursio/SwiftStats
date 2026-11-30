//
//  PlacementCase+Layout.swift
//  SwiftStatsCoreTests
//
//  How `PlacementCase` builds its records, twins, top-level code, types
//  and positions from a draft, as its header describes.
//

@testable import SwiftStatsCore

/// The steps that build a placement case.
extension PlacementCase {
    /// `range` with every line number multiplied by
    /// `RecordGen.lineSpacing`.
    static func doubled(_ range: SourceSpan) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: range.start.line * RecordGen.lineSpacing, column: range.start.column),
            end: SourcePosition(line: range.end.line * RecordGen.lineSpacing, column: range.end.column)
        )
    }

    /// `record` with `key`, `parentKey`, `range` and `role` instead of its
    /// own.
    static func record(
        _ record: FunctionRecord,
        key: String,
        parentKey: String?,
        range: SourceSpan,
        role: CodeRole
    ) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: record.module,
            kind: record.kind,
            name: record.name,
            accessorKind: record.accessorKind,
            file: record.file,
            range: range,
            strippedLines: record.strippedLines,
            bodyLines: record.bodyLines,
            parameterCount: record.parameterCount,
            isDocumented: record.isDocumented,
            isAsync: record.isAsync,
            bodyHash: record.bodyHash,
            parentKey: parentKey,
            ifConfig: record.ifConfig,
            role: role,
            access: record.access
        )
    }

    /// The role of the records under root `ordinal`: production unless
    /// its bit in `testRoots` is set, then a test at an even ordinal and a
    /// helper at an odd one.
    static func role(ofRoot ordinal: Int, testRoots: Int) -> CodeRole {
        guard ordinal >= 0, (testRoots >> ordinal) & 1 == 1 else {
            return .production
        }
        return ordinal & 1 == 0 ? .test : .helper
    }

    /// `generated`'s records with lines doubled, keys made unique by their
    /// index and each role its root's.
    static func baseRecords(of generated: RecordCase, testRoots: Int) -> [FunctionRecord] {
        let keys = generated.records.indices.map { "\(generated.records[$0].key) [\($0)]" }
        var ordinal = -1
        return generated.records.indices.map { index in
            if generated.parents[index] == nil {
                ordinal += 1
            }
            return record(
                generated.records[index],
                key: keys[index],
                parentKey: generated.parents[index].map { keys[$0] },
                range: doubled(generated.records[index].range),
                role: role(ofRoot: ordinal, testRoots: testRoots)
            )
        }
    }

    /// The twin `twin`, the `ordinal`th drawn, gives `record`.
    static func twin(_ twin: TwinDraft, ordinal: Int, of record: FunctionRecord) -> FunctionRecord {
        let range = record.range
        let span: SourceSpan
        switch twin.shape {
        case .endTwin:
            span = SourceSpan(
                start: SourcePosition(line: range.start.line, column: range.start.column + 1),
                end: range.end
            )

        case .equalAfter, .equalBefore:
            span = range

        case .longer:
            span = SourceSpan(
                start: range.start,
                end: SourcePosition(line: range.end.line, column: range.end.column + 1)
            )

        case .shorter:
            span = SourceSpan(
                start: range.start,
                end: SourcePosition(line: range.start.line, column: range.start.column + 1)
            )
        }
        let lead = RecordGen.module + "::"
        let mark = twin.sortsBefore ? RecordGen.keyBefore : RecordGen.keyAfter
        return Self.record(
            record,
            key: lead + mark + "\(ordinal) " + record.key.dropFirst(lead.count),
            parentKey: record.parentKey,
            range: span,
            role: twin.isTest ? .test : record.role
        )
    }

    /// `base` with each of `twins` beside its record, before or after it
    /// as the twin says.
    static func withTwins(_ base: [FunctionRecord], twins: [TwinDraft]) -> [FunctionRecord] {
        var before = [[FunctionRecord]](repeating: [], count: base.count)
        var after = before
        for (ordinal, twinDraft) in twins.enumerated() where base.isEmpty == false {
            let index = twinDraft.record % base.count
            let added = twin(twinDraft, ordinal: ordinal, of: base[index])
            if twinDraft.isListedBefore {
                before[index].append(added)
            } else {
                after[index].append(added)
            }
        }
        return base.indices.flatMap { before[$0] + [base[$0]] + after[$0] }
    }

    /// The statement lines of `file`, whose last free line is `lastLine`:
    /// of its odd lines that no root of `roots` spans, in order, those whose
    /// bit in `chosen` is set (the first `RecordGen.statementBits` only).
    static func statementLines(in file: String, roots: [FunctionRecord], lastLine: Int, chosen: Int) -> [Int] {
        let spans = roots.filter { $0.file == file }.map(\.range)
        let free = stride(from: 1, through: lastLine, by: RecordGen.lineSpacing).filter { line in
            spans.allSatisfy { line <= $0.start.line || $0.end.line <= line }
        }
        return free
            .prefix(RecordGen.statementBits)
            .enumerated()
            .filter { (chosen >> $0.offset) & 1 == 1 }
            .map(\.element)
    }

    /// The top-level-code record of `file`, from column 1 of line `first`
    /// to its statement width on line `last`.
    static func topLevelRecord(in file: String, from first: Int, to last: Int) -> FunctionRecord {
        FunctionRecord(
            key: RecordGen.module + "::<top-level code> @ " + file,
            module: RecordGen.module,
            kind: .topLevelCode,
            name: "<top-level>",
            accessorKind: nil,
            file: file,
            range: SourceSpan(
                start: SourcePosition(line: first, column: 1),
                end: SourcePosition(line: last, column: RecordGen.statementWidth)
            ),
            strippedLines: 1,
            bodyLines: 1,
            parameterCount: nil,
            isDocumented: false,
            isAsync: false,
            bodyHash: RecordGen.bodyHash(of: 0),
            parentKey: nil,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }

    /// A struct of `file` named `name` over `range`.
    static func type(_ name: String, file: String, range: SourceSpan) -> TypeRecord {
        TypeRecord(
            module: RecordGen.module,
            kind: .structType,
            name: name,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            memberCount: 1,
            isLocal: false,
            ifConfig: nil,
            conformances: []
        )
    }

    /// The types `drafts` declare around `roots`, whose files' last free
    /// lines are `lastLines`: the `k`th named `Box<k>`, its twin `Aaa<k>`
    /// (listed after it) or `Zzz<k>` (listed before), and its start twin
    /// `Yyy<k>` (listed after it).
    static func types(_ drafts: [TypeDraft], roots: [FunctionRecord], lastLines: [String: Int]) -> [TypeRecord] {
        guard roots.isEmpty == false else {
            return []
        }
        return drafts.enumerated().flatMap { ordinal, draft -> [TypeRecord] in
            let root = roots[draft.root % roots.count]
            let around = SourceSpan(
                start: SourcePosition(line: root.range.start.line - 1, column: RecordGen.typeColumn),
                end: SourcePosition(line: root.range.end.line + 1, column: 1)
            )
            let box = type("Box\(ordinal)", file: root.file, range: around)
            switch draft.shape {
            case .around:
                return [box]

            case .startTwin:
                let shorter = SourceSpan(
                    start: around.start,
                    end: SourcePosition(line: root.range.end.line, column: root.range.end.column + 1)
                )
                return [box, type("Yyy\(ordinal)", file: root.file, range: shorter)]

            case .twinAfter:
                return [type("Zzz\(ordinal)", file: root.file, range: around), box]

            case .twinBefore:
                return [box, type("Aaa\(ordinal)", file: root.file, range: around)]

            case .wholeFile:
                let whole = SourceSpan(
                    start: SourcePosition(line: 1, column: 1),
                    end: SourcePosition(line: lastLines[root.file] ?? 1, column: 1)
                )
                return [type("Box\(ordinal)", file: root.file, range: whole)]
            }
        }
    }

    /// The positions to place, as the header says, in order.
    static func points(records: [FunctionRecord], types: [TypeRecord], lastLines: [String: Int]) -> [Point] {
        var positions = Set<Point>()
        let spans = records.map { ($0.file, $0.range) } + types.map { ($0.file, $0.range) }
        for (file, range) in spans {
            let start = range.start
            let end = range.end
            for (line, column) in [
                (start.line, start.column), (start.line, start.column - 1),
                (end.line, end.column), (end.line, end.column + 1)
            ] {
                positions.insert(Point(file: file, position: SourcePosition(line: line, column: column)))
            }
        }
        for file in RecordGen.files {
            positions.insert(Point(file: file, position: SourcePosition(line: 0, column: 1)))
            let past = (lastLines[file] ?? 1) + RecordGen.lineSpacing
            for line in stride(from: 1, through: past, by: RecordGen.lineSpacing) {
                positions.insert(Point(file: file, position: SourcePosition(line: line, column: 1)))
            }
        }
        return positions.sorted { lhs, rhs in
            (lhs.file, lhs.position.line, lhs.position.column) < (rhs.file, rhs.position.line, rhs.position.column)
        }
    }
}
