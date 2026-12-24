//
//  SyntaxTypeEdgeRow.swift
//  SwiftStatsCore
//
//  The `syntaxTypeEdge` table (store v7, M7b, design §2.4, §7.1): one row
//  per syntax type edge of a snapshot, its endpoints named by their
//  `syntaxType` ordinals in the same snapshot, its kinds a JSON array of
//  raw values in order, its target class a raw value. `file` and `line`
//  are null when no credited reference has a position. Store v10 adds
//  `conditionalReferences` (issue 147).
//

import GRDB

/// One syntax type edge, as one row.
struct SyntaxTypeEdgeRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "syntaxTypeEdge"

    /// The snapshot.
    var snapshotId: Int64
    /// The source's ordinal.
    var fromOrdinal: Int
    /// The target's ordinal.
    var toOrdinal: Int
    /// Why the source depends on the target: a JSON array of raw values.
    var kinds: String
    /// The target's class, by raw value; null when SwiftCodeMetrics gave
    /// none.
    var targetClass: String?
    /// Whether it is held `weak` or `unowned`.
    var weakOrUnowned: Bool
    /// The type references credited to it.
    var references: Int
    /// Whether every credited reference spells the target through a
    /// typealias.
    var aliasOnly: Bool
    /// Those inside an `#if`; null in a row from before store v10.
    var conditionalReferences: Int?
    /// The first positioned reference's file.
    var file: String?
    /// Its line.
    var line: Int?

    /// The row for `edge`, from the type at `fromOrdinal` to the one at
    /// `toOrdinal`, in snapshot `snapshotId`.
    init(_ edge: SyntaxTypeEdge, fromOrdinal: Int, toOrdinal: Int, snapshotId: Int64) {
        self.snapshotId = snapshotId
        self.fromOrdinal = fromOrdinal
        self.toOrdinal = toOrdinal
        kinds = RowJSON.text(edge.kinds.map(\.rawValue))
        targetClass = edge.targetClass?.rawValue
        weakOrUnowned = edge.weakOrUnowned
        references = edge.references
        aliasOnly = edge.aliasOnly
        conditionalReferences = edge.conditionalReferences
        file = edge.file
        line = edge.line
    }

    /// The edge this row holds, between `source` and `target`; it throws
    /// `RowJSON.Unreadable` when a kind or the class is no known raw value,
    /// or the kinds don't read.
    func edge(from source: SyntaxTypeIdentity, to target: SyntaxTypeIdentity) throws -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: source,
            target: target,
            kinds: try RowJSON.names(kinds).map { try RowJSON.named(SyntaxTypeEdge.Kind.self, from: $0) },
            targetClass: try targetClass.map { try RowJSON.named(SyntaxTypeEdge.TargetClass.self, from: $0) },
            weakOrUnowned: weakOrUnowned,
            references: references,
            aliasOnly: aliasOnly,
            conditionalReferences: conditionalReferences,
            file: file,
            line: line
        )
    }
}
