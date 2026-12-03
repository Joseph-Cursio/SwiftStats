//
//  RecordCase.swift
//  SwiftStatsCoreTests
//
//  P4.7's input (design §3, §4.2): structurally valid records, built from
//  `RecordDraft`s, in pre-order (a parent before its children, as the
//  collector lists them). A root's key is `Lib::` and its declaration, with
//  ` @ <file>` after it when it is file-scoped (its own file, never
//  another); a child's key is its parent's, ` / ` and its declaration, and
//  its parent key is its parent's key; depth is at most three. Each file is
//  laid out top down: a record starts on a line of its own, indented by
//  depth, or, when it and the sibling before it fit on one line, on that
//  sibling's line two columns after its end, so starts are distinct within
//  a file; a child's range lies inside its parent's, between its parent's
//  first and last lines, and siblings don't overlap. A record's body lines
//  (`RecordGen.bodyLines`) are drawn apart from its body hash, so one hash
//  comes with one body line on one record and several on another, as a
//  body joined onto one line or split over several keeps its hash (B19's
//  case, which decision U7 settled on 2026-12-01), and a record spans
//  enough lines to hold them: one line only when its body is one line and
//  it has no children. The parent of each record is kept by index, so a
//  check needn't find it by key.
//

@testable import SwiftStatsCore
import Testing

/// Structurally valid records and each one's parent.
struct RecordCase: Sendable, CustomTestStringConvertible {
    /// The drafts the records were built from.
    let drafts: [RecordDraft]
    /// The records, in pre-order.
    let records: [FunctionRecord]
    /// The index in `records` of each record's parent; nil for a root.
    let parents: [Int?]

    /// Each record's index, key, file and range, and its parent's index.
    var testDescription: String {
        records.indices.map { index in
            let record = records[index]
            let range = record.range
            let place = "\(range.start.line):\(range.start.column)-\(range.end.line):\(range.end.column)"
            let parent = parents[index].map { " in #\($0)" } ?? ""
            return "#\(index) \(record.key) at \(record.file) \(place)\(parent)"
        }
        .joined(separator: "; ")
    }

    /// The records `drafts` describe, laid out as the header says.
    init(drafts: [RecordDraft]) {
        var layout = RecordLayout()
        var lastRoot: [String: SourceSpan] = [:]
        for draft in drafts {
            let file = RecordGen.files[draft.file % RecordGen.files.count]
            lastRoot[file] = layout.place(draft, parent: nil, file: file, depth: 0, after: lastRoot[file])
        }
        let entries = layout.entries
        self.drafts = drafts
        // Every entry's span was set when its children were placed.
        records = zip(entries, layout.spans.compactMap(\.self)).map { entry, span in
            entry.record(range: span, parentKey: entry.parent.map { entries[$0].key })
        }
        parents = entries.map(\.parent)
    }
}
