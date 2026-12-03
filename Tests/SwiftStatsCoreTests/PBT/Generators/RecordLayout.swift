//
//  RecordLayout.swift
//  SwiftStatsCoreTests
//
//  How `RecordCase` lays drafts out, file by file, top down: a record
//  starts on a line of its own, indented by depth, or, when it and the
//  sibling before it each fit on one line, on that sibling's line two
//  columns after its end. A record fits on one line when its body is one
//  line and it has no children; otherwise its children follow its first
//  line and it ends on a line after them and after its body's lines.
//

@testable import SwiftStatsCore

/// The records placed so far and the next free line of each file.
struct RecordLayout {
    /// The records placed so far, in pre-order.
    private(set) var entries: [RecordEntry] = []
    /// Each entry's range, set once its children are placed.
    private(set) var spans: [SourceSpan?] = []
    /// The next free line of each file.
    private var nextLine: [String: Int] = [:]

    /// The key of a record declared as `declaration`, under `parent` or,
    /// for a root, in `file`, file-scoped when `isFileScoped` is set.
    private func key(
        of declaration: RecordDeclaration,
        parent: RecordEntry?,
        file: String,
        isFileScoped: Bool
    ) -> String {
        if let parent {
            return parent.key + RecordGen.segmentSeparator + declaration.text
        }
        return RecordGen.module + "::" + declaration.text + (isFileScoped ? RecordGen.fileMarker + file : "")
    }

    /// Places `draft` at `depth` in `file`, under the entry `parent`,
    /// after its sibling's range `previous`, then its children; returns
    /// its range.
    mutating func place(
        _ draft: RecordDraft,
        parent: Int?,
        file: String,
        depth: Int,
        after previous: SourceSpan?
    ) -> SourceSpan {
        let declaration = RecordGen.declaration(draft.declaration, depth: depth)
        let parentEntry = parent.map { entries[$0] }
        let index = entries.count
        entries.append(RecordEntry(
            draft: draft,
            declaration: declaration,
            file: file,
            key: key(of: declaration, parent: parentEntry, file: file, isFileScoped: draft.isFileScoped),
            parent: parent,
            ifConfig: parentEntry?.ifConfig ?? declaration.condition,
            access: parentEntry == nil ? (draft.isFileScoped ? .private : .internal) : .local
        ))
        spans.append(nil)

        let indent = 1 + depth * RecordGen.indentWidth
        let bodyLines = RecordGen.bodyLines(of: draft.lines)
        let line = nextLine[file, default: 1]
        let span: SourceSpan
        if draft.children.isEmpty, bodyLines == 1 {
            var start = SourcePosition(line: line, column: indent)
            if draft.sharesLine, let previous, previous.start.line == previous.end.line {
                start = SourcePosition(line: previous.end.line, column: previous.end.column + RecordGen.lineGap)
            } else {
                nextLine[file] = line + 1
            }
            let end = SourcePosition(line: start.line, column: start.column + RecordGen.width)
            span = SourceSpan(start: start, end: end)
        } else {
            nextLine[file] = line + 1
            var sibling: SourceSpan?
            for child in draft.children {
                sibling = place(child, parent: index, file: file, depth: depth + 1, after: sibling)
            }
            let endLine = max(nextLine[file, default: 1], line + 1 + bodyLines)
            nextLine[file] = endLine + 1
            let start = SourcePosition(line: line, column: indent)
            span = SourceSpan(start: start, end: SourcePosition(line: endLine, column: indent + 1))
        }
        spans[index] = span
        return span
    }
}
