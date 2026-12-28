//
//  SnapshotStore+Targets.swift
//  SwiftStatsCore
//
//  A snapshot's targets, for test-only production code and dead but tested
//  (M7, design §8.2, §8.3): SwiftPM builds `@main` only in an executable target, and code in a
//  target only test targets depend on is left out. The target types and
//  dependencies are in the stored scan report alone, so only its targets
//  are decoded, and only for a snapshot holding index results: the first
//  signal needs them, and without them the second knows no target only
//  test targets depend on.
//

import Foundation
import GRDB

extension SnapshotStore {
    /// The part of a stored report naming its targets.
    private struct StoredTargets: Decodable {
        /// The report's targets.
        let targets: [TargetSummary]
    }

    /// The SwiftPM target type of an executable target.
    static let executableType = "executable"

    /// Snapshot `id`'s targets, from its stored report, read in `database`;
    /// a report that doesn't read throws a damaged store.
    static func targets(id: Int64, in database: Database) throws -> [TargetSummary] {
        guard let row = try ReportRow.filter(Column("snapshotId") == id).fetchOne(database) else {
            throw StoreError.noSnapshot("id \(id)")
        }
        guard row.encoding == ReportCompression.encoding else {
            throw StoreError.corruptReport("unknown encoding \(row.encoding)")
        }
        do {
            let json = try ReportCompression.inflate(row.data, length: row.uncompressedLength)
            return try JSONDecoder().decode(StoredTargets.self, from: json).targets
        } catch {
            throw StoreError.corruptReport("the targets of snapshot \(id)")
        }
    }
}
