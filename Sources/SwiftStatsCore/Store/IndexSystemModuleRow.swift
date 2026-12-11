//
//  IndexSystemModuleRow.swift
//  SwiftStatsCore
//
//  The `indexSystemModule` table (store v7, M7b, design §5.4, §7.1): one
//  row per system module a target's index units depend on, in a snapshot
//  holding index results, written with the index rows (`IndexRows`) when
//  the run's options hold an `edges:` rule.
//

import GRDB

/// One target's system-module dependency, as one row.
struct IndexSystemModuleRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "indexSystemModule"

    /// The snapshot.
    var snapshotId: Int64
    /// The target.
    var module: String
    /// The system module it depends on.
    var systemModule: String

    /// The pair this row holds.
    var pair: IndexSystemModule {
        IndexSystemModule(module: module, systemModule: systemModule)
    }

    /// The row for `pair` in snapshot `snapshotId`.
    init(_ pair: IndexSystemModule, snapshotId: Int64) {
        self.snapshotId = snapshotId
        module = pair.module
        systemModule = pair.systemModule
    }
}
