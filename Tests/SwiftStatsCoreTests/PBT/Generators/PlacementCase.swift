//
//  PlacementCase.swift
//  SwiftStatsCoreTests
//
//  P6.1 to P6.4's input (design §3, §4.3): `RecordGen`'s records, laid out
//  by `RecordCase` with every line number doubled, so an odd line lies
//  between any two lines that held records and none starts there. Each key
//  gains its record's pre-order index (` [3]`), so keys are unique, as a
//  scan's are once collisions are resolved. A root's record and everything
//  nested in it are test code when the draft says so (a test at an even
//  root index, a helper at an odd one). Twins lie beside records: the same
//  range under a key that sorts before or after the record's (`Lib::!`,
//  `Lib::~`), listed after or before it; the same start and another end;
//  or the same end, starting one column later under a key after the
//  record's. The top-level code, when there is one, has as statement
//  lines the chosen free odd lines of its file (lines no root spans) and
//  runs from the first to the last, so it holds the roots declared
//  between them, as a scan's does. Types lie around a root, from column 2
//  of the line above to column 1 of the line below (so two consecutive
//  roots' types don't meet), maybe with a twin of the same range named
//  before or after it, or with a twin of its start ending one column past
//  the root's end, named after it; or over a whole file, as an extension
//  would. The positions placed are derived, not drawn: each record's and
//  type's start and end and the columns just outside them, column 1 of
//  every odd line from line 1 to three lines past the file's last record
//  line, and line 0. Records are listed in pre-order with each twin beside
//  its record, then the top-level code.
//

@testable import SwiftStatsCore
import Testing

/// Records, types and top-level code to place positions on.
struct PlacementCase: Sendable, CustomTestStringConvertible {
    /// A position of a file.
    struct Point: Sendable, Hashable, CustomTestStringConvertible {
        /// The file.
        let file: String
        /// The position.
        let position: SourcePosition

        /// The file, line and column.
        var testDescription: String {
            "\(file):\(position.line):\(position.column)"
        }
    }

    /// The decisions the case was built from.
    let draft: PlacementDraft
    /// The records, in their listing order.
    let records: [FunctionRecord]
    /// The types, in their listing order.
    let types: [TypeRecord]
    /// Each file's top-level statement lines; a file without top-level
    /// code is absent.
    let topLevelLines: [String: Set<Int>]
    /// The positions placed, by file, then line, then column.
    let points: [Point]
    /// The records by file, each file's in listing order.
    private let recordsByFile: [String: [FunctionRecord]]
    /// The types by file, each file's in listing order.
    private let typesByFile: [String: [TypeRecord]]
    /// The records by key (keys are unique in a case).
    private let recordsByKey: [String: FunctionRecord]

    /// Each record's key, file, range and role, each type's name, file and
    /// range, and the statement lines.
    var testDescription: String {
        let listed = records.map { "\($0.key) at \($0.file) \(Self.text(of: $0.range)) \($0.role.rawValue)" }
        let declared = types.map { "type \($0.name) at \($0.file) \(Self.text(of: $0.range))" }
        let statements = topLevelLines.sorted { $0.key < $1.key }.map { "statements \($0.key) \($0.value.sorted())" }
        return (listed + declared + statements).joined(separator: "; ")
    }

    /// The case `draft` describes, built as the header says.
    init(draft: PlacementDraft) {
        let generated = RecordCase(drafts: draft.drafts)
        let base = Self.baseRecords(of: generated, testRoots: draft.testRoots)
        let lastLines = Dictionary(grouping: base, by: \.file).mapValues { fileRecords in
            (fileRecords.map(\.range.end.line).max() ?? 0) + 1
        }
        let roots = base.indices.filter { generated.parents[$0] == nil }.map { base[$0] }
        var listed = Self.withTwins(base, twins: draft.twins)
        var statements: [String: Set<Int>] = [:]
        if draft.topLevelFile > 0 {
            let file = RecordGen.files[(draft.topLevelFile - 1) % RecordGen.files.count]
            let lines = Self.statementLines(
                in: file,
                roots: roots,
                lastLine: lastLines[file] ?? 1,
                chosen: draft.statements
            )
            if let first = lines.min(), let last = lines.max() {
                listed.append(Self.topLevelRecord(in: file, from: first, to: last))
                statements[file] = Set(lines)
            }
        }
        let declared = Self.types(draft.types, roots: roots, lastLines: lastLines)
        self.draft = draft
        records = listed
        types = declared
        topLevelLines = statements
        points = Self.points(records: listed, types: declared, lastLines: lastLines)
        recordsByFile = Dictionary(grouping: listed, by: \.file)
        typesByFile = Dictionary(grouping: declared, by: \.file)
        recordsByKey = Dictionary(listed.map { ($0.key, $0) }) { first, _ in first }
    }

    /// `range` as `line:column-line:column`.
    static func text(of range: SourceSpan) -> String {
        "\(range.start.line):\(range.start.column)-\(range.end.line):\(range.end.column)"
    }

    /// Whether `range` holds `position`, its line and column compared as
    /// pairs here, not by `SourceSpan.contains` or `SourcePosition`'s
    /// order, which placement itself calls, so a defect in either can't
    /// change the postconditions with the subject (design D12).
    static func holds(_ range: SourceSpan, _ position: SourcePosition) -> Bool {
        (range.start.line, range.start.column) <= (position.line, position.column)
            && (position.line, position.column) <= (range.end.line, range.end.column)
    }

    /// The records of `point`'s file of `roles` that hold it: its range
    /// holds the position, and top-level code only on a statement line.
    func holders(of point: Point, roles: PositionPlacement.Roles) -> [FunctionRecord] {
        let statements = topLevelLines[point.file] ?? []
        return (recordsByFile[point.file] ?? []).filter { record in
            (roles == .every || record.role == .production)
                && Self.holds(record.range, point.position)
                && (record.kind != .topLevelCode || statements.contains(point.position.line))
        }
    }

    /// The record of `file` keyed `key`, if any.
    func record(keyed key: String, in file: String) -> FunctionRecord? {
        recordsByKey[key].flatMap { $0.file == file ? $0 : nil }
    }

    /// The types of `point`'s file whose range holds it, as `holds(_:_:)`
    /// compares.
    func typesHolding(_ point: Point) -> [TypeRecord] {
        (typesByFile[point.file] ?? []).filter { Self.holds($0.range, point.position) }
    }
}
