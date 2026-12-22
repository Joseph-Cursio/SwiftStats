//
//  IndexEdgeRows.swift
//  SwiftStatsCore
//
//  An index report's type edges and system modules as the store's v7 rows
//  (M7b, design §5.2, §5.4), which `IndexRows` holds exactly when the index
//  run's options hold an `edges:` rule: each type edge at its place in the
//  report's order, from 0, and each target's system modules. A type edge's
//  pair (referenced USR, owner USR, container) is unique, checked on write
//  and read, since SQLite's `UNIQUE` treats NULLs as distinct; on read the
//  ordinals must run from 0, and the system modules are put back by
//  target, then module, in NFC by bytes, code point order breaking a tie
//  (as `TypeEdges` sorts them).
//

import GRDB

/// An index report's type-edge and system-module rows.
struct IndexEdgeRows: Equatable {
    /// Each referrer of a production type, by ordinal.
    let typeEdges: [TypeEdgeRow]
    /// Each target's system modules.
    let systemModules: [IndexSystemModuleRow]

    /// The rows of `lists` in snapshot `snapshotId`. It throws a damaged
    /// report when a type edge's mask or referrer doesn't read, or two
    /// type edges share a pair, none of which a scan gives.
    init(_ lists: IndexEdgeLists, snapshotId: Int64) throws {
        typeEdges = try lists.typeEdges.enumerated().map { ordinal, edge in
            try TypeEdgeRow(edge, ordinal: ordinal, snapshotId: snapshotId)
        }
        systemModules = lists.systemModules.map { IndexSystemModuleRow($0, snapshotId: snapshotId) }
        try Self.checkPairs(typeEdges, snapshotId: snapshotId)
    }

    /// The rows of snapshot `id` in `database`.
    init(id: Int64, in database: Database) throws {
        let mine = Column("snapshotId") == id
        typeEdges = try TypeEdgeRow.filter(mine).order(Column("ordinal")).fetchAll(database)
        systemModules = try IndexSystemModuleRow.filter(mine).fetchAll(database)
    }

    /// Throws a damaged report when two of `rows`, in snapshot
    /// `snapshotId`, share a pair: referenced USR, owner USR and container.
    private static func checkPairs(_ rows: [TypeEdgeRow], snapshotId: Int64) throws {
        var pairs: Set<[SpelledName?]> = []
        for row in rows where pairs.insert(
            [row.toUsr, row.fromUsr, row.fromContainer].map { $0.map(SpelledName.init) }
        ).inserted == false {
            throw StoreError.corruptReport("two typeEdge rows of snapshot \(snapshotId) share a pair")
        }
    }

    /// The lists these rows of snapshot `snapshotId` hold. It throws when
    /// a row doesn't read, the ordinals don't run from 0 or two type edges
    /// share a pair.
    func lists(snapshotId: Int64) throws -> IndexEdgeLists {
        let ordered = typeEdges.sorted { $0.ordinal < $1.ordinal }
        guard ordered.map(\.ordinal) == Array(ordered.indices) else {
            throw StoreError.corruptReport("the typeEdge ordinals of snapshot \(snapshotId) don't run from 0")
        }
        try Self.checkPairs(ordered, snapshotId: snapshotId)
        return IndexEdgeLists(
            typeEdges: try ordered.map { try $0.edge },
            systemModules: systemModules.map(\.pair).sorted { lhs, rhs in
                [lhs.module, lhs.systemModule].lexicographicallyPrecedes(
                    [rhs.module, rhs.systemModule],
                    by: FunctionCouplingMapper.textPrecedes
                )
            }
        )
    }

    /// Inserts the rows in `database`.
    func insert(_ database: Database) throws {
        for row in typeEdges {
            try row.insert(database)
        }
        for row in systemModules {
            try row.insert(database)
        }
    }
}
