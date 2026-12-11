//
//  SyntaxCouplingRows.swift
//  SwiftStatsCore
//
//  A `syntaxCoupling` block as the store's v7 rows (M7b, design §7.1,
//  §7.2): each syntax type at its ordinal in identity order, each edge by
//  its endpoints' ordinals, each import pair and each unresolved
//  extension; the cycles are the types' numbers, and the cross-check has
//  no rows. The rows hold every other field of the block, and it is put
//  back together in the scan JSON's orders, so a scan builds its block
//  through them (`normalized(_:)`): a fresh scan and a stored one can't
//  give different JSON. A column that doesn't read throws
//  `StoreError.damagedCoupling`, never a decoding error. Whether a
//  snapshot holds the block at all is its report's coupling definition,
//  never the number of rows (`SnapshotStore+Coupling`).
//

import GRDB

/// A `syntaxCoupling` block's rows.
struct SyntaxCouplingRows: Equatable {
    /// The snapshot.
    let snapshotId: Int64
    /// Each syntax type, by ordinal.
    let types: [SyntaxTypeRow]
    /// Each edge.
    let edges: [SyntaxTypeEdgeRow]
    /// Each import pair.
    let moduleEdges: [SyntaxModuleEdgeRow]
    /// Each unresolved extension.
    let unresolvedExtensions: [SyntaxUnresolvedExtensionRow]

    /// The rows of `report` in snapshot `snapshotId`: the types at their
    /// places in identity order, and each edge by its endpoints' places.
    /// It throws a damaged report when two types share an identity or an
    /// edge names a type the block doesn't list, neither of which a scan
    /// builds. Identities are equal as `SyntaxTypeIdentity` says, so two
    /// spellings of one path in different normal forms are one identity, as
    /// SwiftCodeMetrics' type keys and the scan's record keys treat them.
    init(_ report: SyntaxCouplingReport, snapshotId: Int64) throws {
        self.snapshotId = snapshotId
        let ordered = report.types.sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) }
        var ordinals: [SyntaxTypeIdentity: Int] = [:]
        for (ordinal, type) in ordered.enumerated() {
            guard ordinals.updateValue(ordinal, forKey: type.identity) == nil else {
                throw StoreError.corruptReport("two syntax types share the identity \(type.identity.parts)")
            }
        }
        types = ordered.enumerated().map { ordinal, type in
            SyntaxTypeRow(type, ordinal: ordinal, snapshotId: snapshotId)
        }
        edges = try report.typeEdges.map { edge in
            guard let from = ordinals[edge.source], let destination = ordinals[edge.target] else {
                throw StoreError.corruptReport(
                    "the syntax type edge \(edge.source.parts) → \(edge.target.parts) names a type the block lacks"
                )
            }
            return SyntaxTypeEdgeRow(edge, fromOrdinal: from, toOrdinal: destination, snapshotId: snapshotId)
        }
        moduleEdges = report.moduleEdges.map { SyntaxModuleEdgeRow($0, snapshotId: snapshotId) }
        unresolvedExtensions = report.unresolvedExtensions.map { unresolved in
            SyntaxUnresolvedExtensionRow(unresolved, snapshotId: snapshotId)
        }
    }

    /// Snapshot `id`'s rows, read in `database`, possibly none. A column
    /// that doesn't decode as its row's type throws
    /// `StoreError.damagedCoupling`.
    init(id: Int64, in database: Database) throws {
        let mine = Column("snapshotId") == id
        snapshotId = id
        do {
            types = try SyntaxTypeRow.filter(mine).order(Column("ordinal")).fetchAll(database)
            edges = try SyntaxTypeEdgeRow.filter(mine).fetchAll(database)
            moduleEdges = try SyntaxModuleEdgeRow.filter(mine).fetchAll(database)
            unresolvedExtensions = try SyntaxUnresolvedExtensionRow.filter(mine).fetchAll(database)
        } catch let error as RowDecodingError {
            throw StoreError.damagedCoupling(snapshot: id, reason: "a row doesn't decode: \(error)")
        } catch let error as DecodingError {
            throw StoreError.damagedCoupling(snapshot: id, reason: "a row doesn't decode: \(error)")
        }
    }

    /// `report` as its rows read it back, the block a fresh scan holds (M5's
    /// rule). A block the rows can't hold throws
    /// `ScanError.couplingUnstorable`, so the scan stops at the cause
    /// instead of printing a block no store would take.
    static func normalized(_ report: SyntaxCouplingReport) throws -> SyntaxCouplingReport {
        do {
            return try Self(report, snapshotId: 0).stored().report(crossCheck: report.crossCheck)
        } catch StoreError.corruptReport(let reason) {
            throw ScanError.couplingUnstorable(reason)
        } catch let error as StoreError {
            throw ScanError.couplingUnstorable(error.description)
        }
    }

    /// Whether the texts `lhs` come before `rhs`, element by element, each
    /// by `NFC.precedes` with code point order breaking a tie: the import
    /// pairs' order (`ModuleCouplingMapper`).
    private static func precedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs, by: FunctionCouplingMapper.textPrecedes)
    }

    /// The block these rows hold, in the scan JSON's orders: types by
    /// ordinal, edges by their endpoints' ordinals, import pairs by
    /// importing target, then imported module, and unresolved extensions
    /// by target, file, line and extended type, texts in NFC with code
    /// point order breaking ties. An enum column holding no known raw
    /// value, a JSON column that doesn't read, ordinals that don't run
    /// from 0, or an edge naming an ordinal no type holds throws
    /// `StoreError.damagedCoupling`.
    func stored() throws -> StoredSyntaxCoupling {
        let ordered = types.sorted { $0.ordinal < $1.ordinal }
        guard ordered.map(\.ordinal) == Array(ordered.indices) else {
            throw damaged("the syntax types' ordinals don't run from 0")
        }
        do {
            let values = try ordered.map { try $0.values() }
            let identities = values.map(\.identity)
            let edgeValues = try edges.sorted { lhs, rhs in
                (lhs.fromOrdinal, lhs.toOrdinal) < (rhs.fromOrdinal, rhs.toOrdinal)
            }
            .map { row in
                guard identities.indices.contains(row.fromOrdinal), identities.indices.contains(row.toOrdinal) else {
                    throw damaged("the edge \(row.fromOrdinal) → \(row.toOrdinal) names an ordinal no type holds")
                }
                return try row.edge(from: identities[row.fromOrdinal], to: identities[row.toOrdinal])
            }
            return StoredSyntaxCoupling(
                types: values,
                edges: edgeValues,
                moduleEdges: try moduleEdges.map { try $0.edge() }.sorted { lhs, rhs in
                    Self.precedes([lhs.fromModule, lhs.toModule], [rhs.fromModule, rhs.toModule])
                },
                unresolvedExtensions: ModuleCouplingMapper.sorted(unresolvedExtensions.map(\.unresolved))
            )
        } catch let error as RowJSON.Unreadable {
            throw damaged("a column holds `\(error.text)`, which doesn't read")
        }
    }

    /// Inserts the rows in `database`.
    func insert(_ database: Database) throws {
        for row in types {
            try row.insert(database)
        }
        for row in edges {
            try row.insert(database)
        }
        for row in moduleEdges {
            try row.insert(database)
        }
        for row in unresolvedExtensions {
            try row.insert(database)
        }
    }

    /// The damaged-coupling error for these rows' snapshot, for `reason`.
    private func damaged(_ reason: String) -> StoreError {
        StoreError.damagedCoupling(snapshot: snapshotId, reason: reason)
    }
}
