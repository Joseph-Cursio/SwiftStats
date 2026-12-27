//
//  SnapshotStore.swift
//  SwiftStatsCore
//
//  The SQLite snapshot store (PRD §9, D9): one clean and one dirty snapshot
//  per package and commit, each with its collector runs, function rows,
//  finding rows, roll-up numbers, history, M4 rows (`SnapshotStore+Rows`),
//  coverage rows (`CoverageRows`), mutation rows (`MutationRows`), T1 rows
//  (`SnapshotStore+Index`), the syntax side's coupling rows
//  (`SnapshotStore+Coupling`) and the whole scan report.
//

import Foundation
import GRDB

/// Reads and writes snapshots.
public struct SnapshotStore: Sendable {
    /// How long to wait for another process holding the file, in seconds.
    private static let busyTimeout: TimeInterval = 10

    /// The database file.
    public let url: URL
    /// The connection.
    private let queue: DatabaseQueue

    /// Opens the store at `url`, creating it and its directory if needed and
    /// bringing its schema up to date. A store with migrations this build
    /// doesn't know was written by a newer SwiftStats and is refused.
    public init(at url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var configuration = Configuration()
        configuration.busyMode = .timeout(Self.busyTimeout)
        let connection = try DatabaseQueue(path: url.path, configuration: configuration)
        let migrator = StoreMigrations.migrator
        if try connection.read({ try migrator.hasBeenSuperseded($0) }) {
            throw StoreError.newerStore(url.path)
        }
        try migrator.migrate(connection)
        self.url = url
        queue = connection
    }

    /// The compact JSON a report is stored as.
    private static func encodeReport(_ report: ScanReport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(report)
    }

    /// Inserts `snapshot`'s collector runs, functions with their index and
    /// timing columns, findings, roll-up numbers, coverage, collected at
    /// `coverageCollectedAt`, and mutation results as rows of snapshot
    /// `snapshotId`.
    private static func insertRows(
        of snapshot: ScannedSnapshot,
        metrics: [(Rollup, [RollupMetrics.Metric])],
        coverageCollectedAt: String,
        snapshotId: Int64,
        in database: Database
    ) throws {
        for run in snapshot.info.collectors {
            try CollectorRunRow(run, snapshotId: snapshotId).insert(database)
        }
        let generated = Set(snapshot.report.files.filter(\.generated).map(\.path))
        let indexed = snapshot.report.index.map(IndexRows.byKey) ?? [:]
        let timed = snapshot.report.build.map(BuildRows.byKey) ?? [:]
        for record in snapshot.report.records {
            try FunctionRow(record, snapshotId: snapshotId, generated: generated.contains(record.file))
                .insert(database, index: indexed[record.key], timing: timed[record.key])
        }
        for location in snapshot.report.findings.flatMap({ FindingRow.rows(for: $0, snapshotId: snapshotId) }) {
            try location.insert(database)
        }
        if let history = snapshot.report.history {
            try HistoryRunRow(history, snapshotId: snapshotId).insert(database)
            for family in history.families {
                try FamilyHistoryRow(family, snapshotId: snapshotId).insert(database)
            }
        }
        try insertM4Rows(of: snapshot.report, snapshotId: snapshotId, in: database)
        if let coverage = snapshot.report.coverage {
            try CoverageRows(coverage, collectedAt: coverageCollectedAt, snapshotId: snapshotId).insert(database)
        }
        if let mutation = snapshot.report.mutation {
            try MutationRows(mutation, snapshotId: snapshotId).insert(database)
        }
        for (rollup, numbers) in metrics {
            for number in numbers {
                try RollupMetricRow(
                    snapshotId: snapshotId,
                    scope: rollup.scope,
                    name: rollup.name,
                    metric: number.path,
                    collector: number.collector,
                    value: number.value
                ).insert(database)
            }
        }
    }

    /// Deletes, in `database`, the snapshot `snapshot` replaces: the one of
    /// the same package, commit and dirtiness, its rows going with it.
    private static func deleteReplaced(by snapshot: ScannedSnapshot, in database: Database) throws {
        let git = snapshot.info.git
        try database.execute(
            sql: """
                DELETE FROM snapshot
                WHERE package = ? AND packagePath = ? AND ifnull(commitHash, '') = ? AND isDirty = ?
                """,
            arguments: [snapshot.info.package, git.packagePath, git.commit ?? "", git.isDirty]
        )
    }

    /// The metadata of snapshot `id`, read in `database`.
    static func info(id: Int64, in database: Database) throws -> SnapshotInfo {
        guard let row = try SnapshotRow.fetchOne(database, key: id) else {
            throw StoreError.noSnapshot("id \(id)")
        }
        let runs = try CollectorRunRow
            .filter(Column("snapshotId") == id)
            .order(Column("name"))
            .fetchAll(database)
        return row.info(collectors: runs.map(\.info))
    }

    /// Stores `snapshot`, replacing any snapshot of the same package, commit
    /// and dirtiness (PRD §6.2), and returns its id. Its coverage, if any,
    /// is dated `coverageCollectedAt` when given (coverage carried from an
    /// earlier scan), else the snapshot's own date, and its T1 results, if
    /// any, `indexCollectedAt` likewise. Its mutation results, if any,
    /// keep the date they record.
    @discardableResult
    public func save(
        _ snapshot: ScannedSnapshot,
        coverageCollectedAt: String? = nil,
        indexCollectedAt: String? = nil
    ) throws -> Int64 {
        let json = try Self.encodeReport(snapshot.report)
        let compressed = try ReportCompression.deflate(json)
        let metrics = try snapshot.report.rollups.map { rollup in
            (rollup, try RollupMetrics.metrics(of: rollup))
        }
        return try queue.write { database in
            try Self.deleteReplaced(by: snapshot, in: database)
            var row = SnapshotRow(snapshot.info, reportSchemaVersion: snapshot.report.schemaVersion)
            try row.insert(database)
            guard let id = row.id else {
                throw StoreError.corruptReport("the snapshot row got no id")
            }
            try Self.insertRows(
                of: snapshot,
                metrics: metrics,
                coverageCollectedAt: coverageCollectedAt ?? snapshot.info.date,
                snapshotId: id,
                in: database
            )
            try Self.insertIndexRows(
                of: snapshot.report,
                collectedAt: indexCollectedAt ?? snapshot.info.date,
                snapshotId: id,
                in: database
            )
            try Self.insertCouplingRows(of: snapshot.report, snapshotId: id, in: database)
            try ReportRow(
                snapshotId: id,
                schemaVersion: snapshot.report.schemaVersion,
                encoding: ReportCompression.encoding,
                uncompressedLength: json.count,
                data: compressed
            ).insert(database)
            return id
        }
    }

    /// The snapshot of `package` at `packagePath` for `commit` (nil outside
    /// git) with the given dirtiness, if stored.
    public func snapshotID(package: String, packagePath: String, commit: String?, isDirty: Bool) throws -> Int64? {
        try queue.read { database in
            try Int64.fetchOne(
                database,
                sql: """
                    SELECT id FROM snapshot
                    WHERE package = ? AND packagePath = ? AND ifnull(commitHash, '') = ? AND isDirty = ?
                    """,
                arguments: [package, packagePath, commit ?? "", isDirty]
            )
        }
    }

    /// The newest snapshot at `packagePath` of `commit` with dirtiness
    /// `isDirty`, whatever the package was called then. A full commit hash
    /// and the package path name one package tree, whose name can change
    /// from commit to commit.
    public func snapshotID(packagePath: String, commit: String, isDirty: Bool) throws -> Int64? {
        try queue.read { database in
            try Int64.fetchOne(
                database,
                sql: """
                    SELECT max(id) FROM snapshot
                    WHERE packagePath = ? AND commitHash = ? AND isDirty = ?
                    """,
                arguments: [packagePath, commit, isDirty]
            )
        }
    }

    /// The most recently taken snapshot of `package` at `packagePath`.
    public func latestSnapshotID(package: String, packagePath: String) throws -> Int64? {
        try queue.read { database in
            try Int64.fetchOne(
                database,
                sql: """
                    SELECT id FROM snapshot WHERE package = ? AND packagePath = ?
                    ORDER BY date DESC, id DESC LIMIT 1
                    """,
                arguments: [package, packagePath]
            )
        }
    }

    /// The clean snapshots of `package` at `packagePath`, with their commits.
    public func cleanSnapshots(package: String, packagePath: String) throws -> [(id: Int64, commit: String)] {
        try queue.read { database in
            let rows = try Row.fetchAll(
                database,
                sql: """
                    SELECT id, commitHash FROM snapshot
                    WHERE package = ? AND packagePath = ? AND isDirty = 0 AND commitHash IS NOT NULL
                    ORDER BY id
                    """,
                arguments: [package, packagePath]
            )
            return rows.map { row in (id: row["id"], commit: row["commitHash"]) }
        }
    }

    /// The value of roll-up number `metric` in the roll-up `name` of `scope`
    /// in snapshot `id`; nil when that snapshot has no such number.
    public func rollupValue(id: Int64, scope: RollupScope, name: String, metric: String) throws -> Double? {
        try queue.read { database in
            try Double.fetchOne(
                database,
                sql: "SELECT value FROM rollupMetric WHERE snapshotId = ? AND scope = ? AND name = ? AND metric = ?",
                arguments: [id, scope.rawValue, name, metric]
            )
        }
    }

    /// Whether snapshot `id` holds any number in the roll-up `name` of
    /// `scope`: false when that module or part wasn't there.
    func hasRollup(id: Int64, scope: RollupScope, name: String) throws -> Bool {
        try queue.read { database in
            try Bool.fetchOne(
                database,
                sql: "SELECT EXISTS (SELECT 1 FROM rollupMetric WHERE snapshotId = ? AND scope = ? AND name = ?)",
                arguments: [id, scope.rawValue, name]
            ) ?? false
        }
    }

    /// The metadata of snapshot `id`.
    public func info(id: Int64) throws -> SnapshotInfo {
        try queue.read { database in try Self.info(id: id, in: database) }
    }

    /// Snapshot `id` with its rows.
    public func load(id: Int64) throws -> StoredSnapshot {
        try queue.read { database in try Self.snapshot(id: id, in: database) }
    }

    /// What the export snapshot `id` was scanned from left out, for a diff
    /// to say (`SnapshotStore+Coverage`).
    func exportNotes(id: Int64) throws -> [String] {
        try queue.read { database in try Self.exportNotes(id: id, in: database) }
    }

    /// Whether snapshot `id` holds coverage a rescan would have to carry
    /// or drop, read without reading the coverage itself
    /// (`SnapshotStore+Coverage`).
    func holdsCoverage(id: Int64) throws -> Bool {
        try queue.read { database in try Self.holdsCoverage(id: id, in: database) }
    }

    /// The coverage snapshot `id` holds, for a rescan that may carry it
    /// (`SnapshotStore+Coverage`); nil when it holds none.
    func heldCoverage(id: Int64) throws -> HeldCoverage? {
        try queue.read { database in try Self.heldCoverage(id: id, in: database) }
    }

    /// Whether snapshot `id` holds mutation results a rescan would have to
    /// carry or drop, read without reading them (`SnapshotStore+Mutation`).
    func holdsMutation(id: Int64) throws -> Bool {
        try queue.read { database in try Self.holdsMutation(id: id, in: database) }
    }

    /// The mutation results snapshot `id` holds, for a rescan that may
    /// carry them (`SnapshotStore+Mutation`); nil when it holds none.
    func heldMutation(id: Int64) throws -> HeldMutation? {
        try queue.read { database in try Self.heldMutation(id: id, in: database) }
    }

    /// Whether snapshot `id` holds T1 results a rescan would have to carry
    /// or drop, read without reading them (`SnapshotStore+Index`).
    func holdsIndex(id: Int64) throws -> Bool {
        try queue.read { database in try Self.holdsIndex(id: id, in: database) }
    }

    /// The T1 results snapshot `id` holds, for a rescan that may carry
    /// them (`SnapshotStore+Index`); nil when it holds none.
    func heldIndex(id: Int64) throws -> HeldIndex? {
        try queue.read { database in try Self.heldIndex(id: id, in: database) }
    }

    /// The mutation results snapshot `id` holds, with its swiftmutator run,
    /// for a scan that merges with them (`SnapshotStore+Mutation`); nil
    /// when it holds none.
    func mutationResults(id: Int64) throws -> (results: StoredMutation, run: CollectorRunInfo)? {
        try queue.read { database in try Self.mutationResults(id: id, in: database) }
    }

    /// What the mutation results snapshot `id` holds leave out, read
    /// without reading them (`SnapshotStore+Mutation`); nil when it holds
    /// none, or they leave nothing out.
    func mutationGaps(id: Int64) throws -> MutationGaps? {
        try queue.read { database in try Self.mutationGaps(id: id, in: database) }
    }

    /// The commits of the clean snapshots of `package` at `packagePath`
    /// that hold complete mutation results (`SnapshotStore+Mutation`).
    func commitsHoldingMutation(package: String, packagePath: String) throws -> Set<String> {
        try queue.read { database in
            try Self.commitsHoldingMutation(package: package, packagePath: packagePath, in: database)
        }
    }

    /// Snapshot `id`'s syntax-side coupling, read from its rows
    /// (`SnapshotStore+Coupling`); nil when its report has no coupling
    /// definition (a snapshot from before M7b). Rows that don't read throw
    /// `StoreError.damagedCoupling`.
    public func syntaxCoupling(id: Int64) throws -> StoredSyntaxCoupling? {
        try queue.read { database in try Self.syntaxCoupling(id: id, in: database) }
    }

    /// Snapshot `id`'s scan report, its history's change-coupling pairs
    /// those of the `couplingPair` table (`SnapshotStore+Report`). One
    /// written with another report schema can't be read by this build, and
    /// the error says to rescan.
    public func report(id: Int64) throws -> ScanReport {
        try queue.read { database in try Self.report(id: id, in: database) }
    }
}
