//
//  SyntaxUnresolvedExtensionRow.swift
//  SwiftStatsCore
//
//  The `syntaxUnresolvedExtension` table (store v7, M7b, design §2.5,
//  §7.1): one row per extension SwiftCodeMetrics couldn't place.
//

import GRDB

/// One unresolved extension, as one row.
struct SyntaxUnresolvedExtensionRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "syntaxUnresolvedExtension"

    /// The snapshot.
    var snapshotId: Int64
    /// The extension's target.
    var module: String
    /// The extended type, as written.
    var extendedType: String
    /// The extension's file.
    var file: String
    /// The line it starts on.
    var line: Int

    /// The extension this row holds.
    var unresolved: SyntaxUnresolvedExtension {
        SyntaxUnresolvedExtension(module: module, extendedType: extendedType, file: file, line: line)
    }

    /// The row for `unresolved` in snapshot `snapshotId`.
    init(_ unresolved: SyntaxUnresolvedExtension, snapshotId: Int64) {
        self.snapshotId = snapshotId
        module = unresolved.module
        extendedType = unresolved.extendedType
        file = unresolved.file
        line = unresolved.line
    }
}
