//
//  SyntaxModuleEdgeRow.swift
//  SwiftStatsCore
//
//  The `syntaxModuleEdge` table (store v7, M7b, design §2.5, §7.1): one
//  row per import pair of a snapshot, self-imports and the implicit
//  modules included, its distinct conditions a JSON array.
//

import GRDB

/// One import pair, as one row.
struct SyntaxModuleEdgeRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "syntaxModuleEdge"

    /// The snapshot.
    var snapshotId: Int64
    /// The importing target.
    var fromModule: String
    /// The imported module.
    var toModule: String
    /// The imports.
    var facts: Int
    /// Those under an `#if`.
    var conditionalFacts: Int
    /// Those that are `@_exported`.
    var exportedFacts: Int
    /// The distinct conditions, as a JSON array.
    var conditions: String
    /// The distinct importing files.
    var files: Int

    /// The row for `edge` in snapshot `snapshotId`.
    init(_ edge: SyntaxModuleEdge, snapshotId: Int64) {
        self.snapshotId = snapshotId
        fromModule = edge.fromModule
        toModule = edge.toModule
        facts = edge.facts
        conditionalFacts = edge.conditionalFacts
        exportedFacts = edge.exportedFacts
        conditions = RowJSON.text(edge.conditions)
        files = edge.files
    }

    /// The pair this row holds; it throws `RowJSON.Unreadable` when the
    /// conditions don't read.
    func edge() throws -> SyntaxModuleEdge {
        SyntaxModuleEdge(
            fromModule: fromModule,
            toModule: toModule,
            facts: facts,
            conditionalFacts: conditionalFacts,
            exportedFacts: exportedFacts,
            conditions: try RowJSON.names(conditions),
            files: files
        )
    }
}
