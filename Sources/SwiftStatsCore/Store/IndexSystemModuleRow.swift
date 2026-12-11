//
//  IndexSystemModuleRow.swift
//  SwiftStatsCore
//
//  The `indexSystemModule` table (store v7, M7b, design §5.4, §7.1): one
//  row per system module a target's index units depend on, in a snapshot
//  holding index results. The table exists from v7; its rows are written
//  with the index rows once the index collects them (design §12 step 6b),
//  and until then no snapshot holds any.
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
}
