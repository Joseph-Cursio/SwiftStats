//
//  RecordEntry.swift
//  SwiftStatsCoreTests
//
//  What `RecordCase` knows of a record before its range is laid out: its
//  draft, declaration, file, key, parent and the fields inherited from the
//  parent. It becomes a `FunctionRecord` once its range is known.
//

@testable import SwiftStatsCore

/// A generated record waiting for its range.
struct RecordEntry: Sendable {
    /// The record's draft.
    let draft: RecordDraft
    /// The record's declaration.
    let declaration: RecordDeclaration
    /// The record's file.
    let file: String
    /// The record's key.
    let key: String
    /// The index of the parent's entry; nil for a root.
    let parent: Int?
    /// The `#if` condition the record is under: its root's.
    let ifConfig: String?
    /// The record's access: `private` for a file-scoped root, `internal`
    /// for another root, `local` for a nested record.
    let access: FunctionAccess

    /// The record, with `range`, `parentKey` as its parent's key, the
    /// lines the range spans as its stripped lines, and its body hash's
    /// body lines.
    func record(range: SourceSpan, parentKey: String?) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: RecordGen.module,
            kind: declaration.kind,
            name: declaration.name,
            accessorKind: nil,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            bodyLines: RecordGen.bodyLines(of: draft.hash),
            parameterCount: declaration.parameterCount,
            isDocumented: false,
            isAsync: false,
            bodyHash: RecordGen.bodyHash(of: draft.hash),
            parentKey: parentKey,
            ifConfig: ifConfig,
            role: .production,
            access: access
        )
    }
}
