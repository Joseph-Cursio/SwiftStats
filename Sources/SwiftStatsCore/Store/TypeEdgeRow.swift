//
//  TypeEdgeRow.swift
//  SwiftStatsCore
//
//  The `typeEdge` table (store v7, M7b, design §5.4, §7.1): one row per
//  non-test referrer of a production type by USR, in a snapshot holding
//  index results. The referrer is an owner type, by USR and identity, or
//  a container, by its description, never both; `toTypeFile` and
//  `fromTypeFile` are '' when not file-scoped, as in `typeIndex`. `mask`
//  ORs the pair's reference classes, site classes and placement bits, and
//  the position is the first reference's. The table exists from v7;
//  its rows are written with the index rows once the index collects
//  them (design §12 step 6b), and until then no snapshot holds any.
//

import GRDB

/// One referrer of a production type, as one row.
struct TypeEdgeRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "typeEdge"

    /// The snapshot.
    var snapshotId: Int64
    /// Its place in design §5.4's order, from 0.
    var ordinal: Int
    /// The referenced type's USR.
    var toUsr: String
    /// Its target.
    var toModule: String
    /// Its type path.
    var toTypePath: String
    /// Its file when file-scoped; '' otherwise.
    var toTypeFile: String
    /// The owner referrer's USR; null for a container.
    var fromUsr: String?
    /// Its target.
    var fromModule: String?
    /// Its type path.
    var fromTypePath: String?
    /// Its file when file-scoped, else ''; null for a container.
    var fromTypeFile: String?
    /// The container referrer's description; null for an owner.
    var fromContainer: String?
    /// The OR of the pair's bits.
    var mask: Int
    /// The first reference's file.
    var file: String?
    /// Its line.
    var line: Int?
    /// Its column.
    var column: Int?
}
