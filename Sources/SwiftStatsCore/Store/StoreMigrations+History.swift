//
//  StoreMigrations+History.swift
//  SwiftStatsCore
//
//  Store v2 (M3): each snapshot's history run and its families' history.
//  Store v12 (PRD §7.13, issue 180) adds each family's changes whose commit
//  also changed a test file, whatever that file is named for.
//

import GRDB

extension StoreMigrations {
    /// M3: each snapshot's history run and its families' history.
    static func version2(_ database: Database) throws {
        try database.create(table: HistoryRunRow.databaseTableName) { table in
            snapshotColumn(table).primaryKey()
            table.column("commitHash", .text).notNull()
            table.column("date", .text).notNull()
            table.column("windowDays", .integer).notNull()
            table.column("windowStart", .text).notNull()
            table.column("mergeStyle", .text).notNull()
            table.column("commits", .integer).notNull()
            table.column("windowCommits", .integer).notNull()
        }
        try database.create(table: FamilyHistoryRow.databaseTableName) { table in
            snapshotColumn(table).indexed()
            table.column("family", .text).notNull()
            table.column("file", .text).notNull()
            table.column("line", .integer).notNull()
            table.column("generated", .boolean).notNull()
            let counts = [
                "changes", "sweepChanges", "allChanges", "fixes", "allFixes", "reverts", "repeatedFixes", "testChanges"
            ]
            for name in counts {
                table.column(name, .integer)
            }
            table.column("fixScore", .double)
            table.column("fixRate", .double)
            table.column("hasTests", .boolean).notNull()
            table.column("firstSeen", .text)
            table.column("lastChanged", .text)
            table.column("tracedBy", .text).notNull()
        }
        try database.execute(sql: "PRAGMA user_version = 2")
    }

    /// Each family's changes that also changed any test file. Rows written
    /// before it get null: only those matching by name were counted.
    static func version12(_ database: Database) throws {
        try database.alter(table: FamilyHistoryRow.databaseTableName) { table in
            table.add(column: "anyTestChanges", .integer)
        }
        try database.execute(sql: "PRAGMA user_version = 12")
    }
}
