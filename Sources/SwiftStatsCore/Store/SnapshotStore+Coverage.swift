//
//  SnapshotStore+Coverage.swift
//  SwiftStatsCore
//
//  Reading the coverage a snapshot holds for a rescan that may carry it
//  (M5, design §6). Whether there is any is checked first without reading
//  it, so coverage too damaged to read can still be dropped. Then only the
//  snapshot's metadata, its coverage rows and its production records' keys
//  and lines are read, and the report blob only for the warnings mapping
//  the coverage gave, so a plain scan stays fast. `diff` reads those of an
//  export here too.
//

import Foundation
import GRDB

extension SnapshotStore {
    /// The part of a stored report a carry reads: its warnings.
    private struct StoredWarnings: Decodable {
        /// The report's warnings.
        let warnings: [ScanWarning]
    }

    /// Snapshot `id`'s report's warnings, read in `database`, in the
    /// report's order: a carry keeps those its mapping gave. A report that
    /// doesn't inflate, or isn't a report's JSON, throws
    /// `StoreError.corruptReport`, so a carry reads it as damaged.
    static func storedWarnings(id: Int64, in database: Database) throws -> [ScanWarning] {
        let json = try storedJSON(id: id, in: database)
        do {
            return try JSONDecoder().decode(StoredWarnings.self, from: json).warnings
        } catch {
            throw StoreError.corruptReport("the report of snapshot \(id)")
        }
    }

    /// What snapshot `id`'s export left out, as its report's warnings say
    /// (`RefusedNames`), read in `database`; empty for nearly every
    /// snapshot, whose warnings aren't decoded, since that is slow for a
    /// large package's report.
    static func exportNotes(id: Int64, in database: Database) throws -> [String] {
        let lead = try storedJSON(id: id, in: database).range(of: Data(RefusedNames.warningLead.utf8))
        guard lead != nil else {
            return []
        }
        return try storedWarnings(id: id, in: database).compactMap(RefusedNames.note(in:))
    }

    /// The JSON of snapshot `id`'s report, read in `database`.
    private static func storedJSON(id: Int64, in database: Database) throws -> Data {
        guard let row = try ReportRow.filter(Column("snapshotId") == id).fetchOne(database) else {
            throw StoreError.noSnapshot("id \(id)")
        }
        guard row.encoding == ReportCompression.encoding else {
            throw StoreError.corruptReport("unknown encoding \(row.encoding)")
        }
        return try ReportCompression.inflate(row.data, length: row.uncompressedLength)
    }

    /// The span of each of snapshot `id`'s production records, by key,
    /// read in `database`.
    static func productionSpans(id: Int64, in database: Database) throws -> [String: HeldCoverage.Span] {
        let spans = try Row.fetchAll(
            database,
            sql: "SELECT key, file, startLine, endLine FROM function WHERE snapshotId = ? AND role = ?",
            arguments: [id, CodeRole.production.rawValue]
        )
        .map { row in
            (
                row["key"] as String,
                HeldCoverage.Span(file: row["file"], startLine: row["startLine"], endLine: row["endLine"])
            )
        }
        return Dictionary(spans) { first, _ in first }
    }

    /// Whether snapshot `id` holds coverage, read in `database`: a
    /// coverage run row beside a coverage collector run that ran, the
    /// condition `heldCoverage(id:in:)` reads the coverage under. Nothing
    /// of the coverage itself is read, so damaged coverage can still be
    /// dropped.
    static func holdsCoverage(id: Int64, in database: Database) throws -> Bool {
        try Bool.fetchOne(
            database,
            sql: """
                SELECT EXISTS (SELECT 1 FROM coverageRun WHERE snapshotId = ?)
                    AND EXISTS (SELECT 1 FROM collectorRun WHERE snapshotId = ? AND name = ? AND state = ?)
                """,
            arguments: [id, id, CoverageAdapter.name, CollectorState.ran.rawValue]
        ) ?? false
    }

    /// The coverage snapshot `id` holds, with its git state, coverage run
    /// and production records' spans, read in `database`; nil when it
    /// holds none: no coverage rows, or a coverage run that didn't run.
    static func heldCoverage(id: Int64, in database: Database) throws -> HeldCoverage? {
        guard let rows = try CoverageRows(id: id, in: database) else {
            return nil
        }
        let snapshot = try info(id: id, in: database)
        guard let run = snapshot.collectors.first(where: { $0.name == CoverageAdapter.name }), run.state == .ran else {
            return nil
        }
        return HeldCoverage(
            git: snapshot.git,
            run: run,
            coverage: try rows.stored,
            warnings: try storedWarnings(id: id, in: database).filter(PackageScanner.coverageMappingWarnings.contains),
            spans: try productionSpans(id: id, in: database)
        )
    }
}
