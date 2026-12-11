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
//  the position is the first reference's. The rows are written with the
//  index rows (`IndexRows`) when the run's options hold an `edges:` rule.
//  A mask with a reserved bit, a referrer given both ways or neither, or a
//  half-null owner reads as damaged, never as an edge.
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

    /// The edge this row holds; it throws a damaged report when its mask
    /// holds a reserved bit, or its referrer isn't exactly one of an owner
    /// with every part and a container.
    var edge: IndexTypeEdge {
        get throws {
            let bits = TypeEdgeMask(rawValue: mask)
            guard bits.hasReservedBits == false else {
                throw StoreError.corruptReport("the typeEdge row \(ordinal) holds the mask \(mask)")
            }
            let parts = [fromUsr, fromModule, fromTypePath, fromTypeFile]
            var source: IndexTypeEdge.Endpoint?
            if let fromUsr, let fromModule, let fromTypePath, let fromTypeFile, fromContainer == nil {
                source = IndexTypeEdge.Endpoint(
                    usr: fromUsr,
                    module: fromModule,
                    typePath: fromTypePath,
                    typeFile: fromTypeFile.isEmpty ? nil : fromTypeFile
                )
            } else if fromContainer == nil || parts.contains(where: { $0 != nil }) {
                throw StoreError.corruptReport("the typeEdge row \(ordinal) names its referrer both ways or neither")
            }
            return IndexTypeEdge(
                ordinal: ordinal,
                target: IndexTypeEdge.Endpoint(
                    usr: toUsr,
                    module: toModule,
                    typePath: toTypePath,
                    typeFile: toTypeFile.isEmpty ? nil : toTypeFile
                ),
                source: source,
                fromContainer: fromContainer,
                mask: bits.names,
                file: file,
                line: line,
                column: column
            )
        }
    }

    /// The row for `edge` at `ordinal` in snapshot `snapshotId`; it throws
    /// a damaged report when the mask names a bit that isn't one, or the
    /// referrer isn't exactly one of an owner and a container, which no
    /// scan gives.
    init(_ edge: IndexTypeEdge, ordinal: Int, snapshotId: Int64) throws {
        guard let bits = TypeEdgeMask(names: edge.mask) else {
            throw StoreError.corruptReport("the type edge \(edge.ordinal) names the mask \(edge.mask)")
        }
        guard (edge.source == nil) != (edge.fromContainer == nil) else {
            throw StoreError.corruptReport("the type edge \(edge.ordinal) names its referrer both ways or neither")
        }
        self.snapshotId = snapshotId
        self.ordinal = ordinal
        toUsr = edge.target.usr
        toModule = edge.target.module
        toTypePath = edge.target.typePath
        toTypeFile = edge.target.typeFile ?? ""
        fromUsr = edge.source?.usr
        fromModule = edge.source?.module
        fromTypePath = edge.source?.typePath
        fromTypeFile = edge.source.map { $0.typeFile ?? "" }
        fromContainer = edge.fromContainer
        mask = bits.rawValue
        file = edge.file
        line = edge.line
        column = edge.column
    }
}
