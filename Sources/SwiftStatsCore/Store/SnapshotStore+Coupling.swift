//
//  SnapshotStore+Coupling.swift
//  SwiftStatsCore
//
//  The syntax side's coupling rows (store v7, M7b, design §7.1, §7.2):
//  every scan writes its `syntaxCoupling` block as rows
//  (`SyntaxCouplingRows`) beside the records' coupling columns, and reads
//  it back from them. A snapshot holds the block exactly when its stored
//  report's `metrics.couplingDefinition` is set, even with no rows (a
//  package with no types and no imports), and never otherwise, whatever
//  its rows; reports written before scan schema 10 have no such field, so
//  only a current report is read for it.
//

import Foundation
import GRDB

extension SnapshotStore {
    /// A stored report's metrics, read for their coupling definition
    /// alone.
    private struct CouplingMetrics: Decodable {
        /// SwiftCodeMetrics' coupling definition; nil before M7b.
        let couplingDefinition: String?
    }

    /// The part of a stored report that says whether it has the block.
    private struct CouplingPresence: Decodable {
        /// The report's metrics.
        let metrics: CouplingMetrics
    }

    /// The first scan report schema with a coupling definition (M7b).
    private static let firstCouplingSchema = 10

    /// Snapshot `id`'s syntax-side coupling, read in `database`; nil when
    /// its report has no coupling definition. A report that doesn't read
    /// throws a damaged store, and rows that don't read
    /// `StoreError.damagedCoupling`.
    static func syntaxCoupling(id: Int64, in database: Database) throws -> StoredSyntaxCoupling? {
        guard try hasCouplingDefinition(id: id, in: database) else {
            return nil
        }
        return try SyntaxCouplingRows(id: id, in: database).stored()
    }

    /// Inserts `report`'s `syntaxCoupling` block, if any, as rows of
    /// snapshot `snapshotId` in `database`.
    static func insertCouplingRows(of report: ScanReport, snapshotId: Int64, in database: Database) throws {
        if let block = report.syntaxCoupling {
            try SyntaxCouplingRows(block, snapshotId: snapshotId).insert(database)
        }
    }

    /// Whether snapshot `id`'s stored report, read in `database`, has a
    /// coupling definition: never for a report written before schema 10.
    private static func hasCouplingDefinition(id: Int64, in database: Database) throws -> Bool {
        guard let row = try ReportRow.filter(Column("snapshotId") == id).fetchOne(database) else {
            throw StoreError.noSnapshot("id \(id)")
        }
        guard row.schemaVersion >= firstCouplingSchema else {
            return false
        }
        guard row.encoding == ReportCompression.encoding else {
            throw StoreError.corruptReport("unknown encoding \(row.encoding)")
        }
        do {
            let json = try ReportCompression.inflate(row.data, length: row.uncompressedLength)
            return try JSONDecoder().decode(CouplingPresence.self, from: json).metrics.couplingDefinition != nil
        } catch {
            throw StoreError.corruptReport("the metrics of snapshot \(id)")
        }
    }
}
