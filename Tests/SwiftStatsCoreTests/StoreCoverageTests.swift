import Foundation
@testable import SwiftStatsCore
import Testing

/// The store's v4 rows (M5, design §5): a snapshot's coverage reads back
/// from its rows exactly as the scan JSON holds it, with when it was
/// collected, and goes with the snapshot when a rescan replaces it;
/// function rows keep their access level and owning type; null stays null;
/// and a store written before v4 migrates with nulls and no coverage.
@Suite("Store v4 rows")
struct StoreCoverageTests {
    /// The sample's line data as `columns` queries it.
    private static let storedLines = """
        Sources/Lib/Empty.swift||||1
        Sources/Lib/Lib.swift|1-3:5*,4-4:0,5-6:9223372036854775807|9-9,11-12|\
        forceTry:2:0:0:1:1,forceUnwrap:2:1:2:0:3|0

        """

    /// A small library to scan when the coverage is made by hand, with a
    /// file-scoped type.
    private static let files = [
        "Sources/Lib/Lib.swift": """
        public func one() -> Int {
            1
        }

        private struct Hidden {
            func peek() -> Int {
                2
            }
        }
        """,
        "Tests/LibTests/LibTests.swift": "func testOne() {\n    _ = 1\n}\n"
    ]

    /// The statement counting the rows of each coverage table.
    private static let rowCounts = """
        SELECT (SELECT count(*) FROM functionCoverage), (SELECT count(*) FROM coverageAttachment),
            (SELECT count(*) FROM coverageLine), (SELECT count(*) FROM coverageUnmapped),
            (SELECT count(*) FROM coverageRun)
        """

    /// The condition picking the library file's line row.
    private static let libFile = "file = 'Sources/Lib/Lib.swift'"

    /// `sqlite3`'s output for `statement` on the database at `url`.
    private static func query(_ url: URL, _ statement: String) throws -> String {
        let output = try ProcessRunner.run(
            executable: "/usr/bin/sqlite3",
            arguments: [url.path, statement],
            in: url.deletingLastPathComponent()
        )
        return String(bytes: output, encoding: .utf8) ?? ""
    }

    /// A snapshot of `files` at `commit` holding `coverage`.
    private static func snapshot(commit: String, coverage: CoverageReport) throws -> ScannedSnapshot {
        let package = try TemporaryPackage(files)
        defer { package.remove() }
        return CoverageSnapshots.replacing(
            try SnapshotHarness.scan(package, commit: commit),
            git: SnapshotHarness.git(commit: commit),
            coverage: coverage,
            run: CoverageSnapshots.ran(options: ["tests: failing"])
        )
    }

    @Test("""
        a scan's coverage reads back from its rows as the scan JSON holds it, dated by the scan or by the scan it \
        was carried from, beside function rows with their access and owning type and roll-up numbers from coverage, \
        and a replaced snapshot leaves no coverage rows behind
        """)
    func roundTrip() throws {
        let directory = try SnapshotHarness.temporaryDirectory("StoreCoverage")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("stats.sqlite")
        let store = try SnapshotStore(at: url)
        let snapshot = try CoverageFixture.snapshot(commit: "c1")
        let coverage = try #require(snapshot.report.coverage)

        let id = try store.save(snapshot)
        let stored = try store.load(id: id)

        #expect(stored.coverage == StoredCoverage(collectedAt: snapshot.info.date, report: coverage))
        #expect(try store.report(id: id) == snapshot.report)
        #expect(try CoverageRows(coverage, collectedAt: "", snapshotId: 0).report() == coverage)
        for record in snapshot.report.records {
            let row = try #require(stored.functions.first { $0.key == record.key })
            #expect(row.access == record.access && row.typePath == record.typePath && row.typeFile == record.typeFile)
        }
        #expect(stored.functions.contains { $0.typePath == "Counter" })
        #expect(stored.functions.contains { $0.access == .private })
        let numbers = stored.rollups.filter { $0.metric.hasPrefix("coverage.") }
        #expect(numbers.allSatisfy { $0.collector == CoverageAdapter.name })
        #expect(numbers.contains { number in
            number.name == "production" && number.metric == "coverage.lines.percent" && number.value == 79.31
        })
        #expect(numbers.contains { $0.name == "Probe" && $0.metric == "coverage.regions.total" && $0.value == 53 })
        let unmeasured = numbers.filter { $0.name == "Unlinked" }.map(\.metric)
        #expect(unmeasured.contains { $0.hasPrefix("coverage.lines.") || $0.hasPrefix("coverage.regions.") } == false)
        #expect(numbers.contains { $0.name == "Unlinked" && $0.metric == "coverage.functions.noData" && $0.value == 1 })
        let counts = try Self.query(url, Self.rowCounts)
        #expect(counts == "\(coverage.records.count)|\(coverage.attachments.count)|\(coverage.files.count)|"
            + "\(coverage.unmapped.count)|1\n")

        let carried = try store.save(snapshot, coverageCollectedAt: "2026-12-01T09:30:00Z")

        #expect(try store.load(id: carried).coverage?.collectedAt == "2026-12-01T09:30:00Z")
        #expect(try store.load(id: carried).coverage?.report == coverage)
        #expect(carried != id)
        let tables = ["functionCoverage", "coverageAttachment", "coverageLine", "coverageUnmapped", "coverageRun"]
        let leftBehind = tables.map { table in
            "(SELECT count(*) FROM \(table) WHERE snapshotId NOT IN (SELECT id FROM snapshot))"
        }
        #expect(try Self.query(url, "SELECT " + leftBehind.joined(separator: ", ")) == "0|0|0|0|0\n")
        #expect(try Self.query(url, Self.rowCounts) == counts)
    }

    @Test("""
        hand-made coverage reads back exactly, saturated counts and unsorted unmapped entries included, \
        with absent values as null columns and line data as runs and ranges
        """)
    func columns() throws {
        let directory = try SnapshotHarness.temporaryDirectory("StoreCoverage")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("stats.sqlite")
        let store = try SnapshotStore(at: url)
        let sample = try CoverageSamples.stored()
        let snapshot = try Self.snapshot(commit: "c1", coverage: sample)

        let stored = try store.load(id: try store.save(snapshot))

        #expect(stored.coverage?.report == sample)
        #expect(CoverageRows.normalized(sample) == sample)
        let records = """
            SELECT key, ifnull(lineCovered, '-'), ifnull(lineTotal, '-'), ifnull(regionCovered, '-'),
                ifnull(regionTotal, '-'), replace(testTargets, char(10), ','), ifnull(reason, '-'), ifnull(link, '-'),
                ifnull(linkedTests, '-'), ifnull(directTests, '-')
            FROM functionCoverage ORDER BY key
            """
        #expect(try Self.query(url, records) == """
            Lib::Grid::subscript(_: Int) -> Int|-|-|-|-||-|-|-|-
            Lib::Ring::func makeIterator() -> Ring.Iterator|0|1|0|1||-|witness|-|-
            Lib::func one() -> Int|2|3|1|2|ATests,BTests|-|function|4|1
            Lib::func two()|-|-|-|-||no coverage data|-|-|-
            Lib::func é()|1|1|1|1|ATests|-|-|-|-

            """)
        let lines = "SELECT file, lines, skipped, markers, generated FROM coverageLine ORDER BY file"
        #expect(try Self.query(url, lines) == Self.storedLines)
        let attachments = "SELECT attachedTo, useCovered, useTotal, generated FROM coverageAttachment ORDER BY owner"
        #expect(try Self.query(url, attachments) == """
            type|1|2|0
            file|0|0|1

            """)
        let unmapped = "SELECT ordinal, file, count, ifnull(demangled, '-') FROM coverageUnmapped ORDER BY ordinal"
        #expect(try Self.query(url, unmapped) == """
            0|Sources/Lib/Z.swift|9223372036854775807|-
            1|Sources/Lib/A.swift|0|Lib.a() -> ()

            """)
        let run = """
            SELECT collectedAt, replace(bundles, char(10), ','), tests, droppedBuild, droppedOutsideRoot,
                droppedTestFiles, droppedOtherPackage, droppedOtherLanguage, saturated
            FROM coverageRun
            """
        #expect(try Self.query(url, run) == """
            \(snapshot.info.date)|ATests,BTests|failing|10|1|28|2|3|[{"file":"Sources/Lib/Lib.swift","line":5}]

            """)
    }

    @Test("damaged line data is reported as a damaged store, never read as no lines")
    func damagedLines() throws {
        let directory = try SnapshotHarness.temporaryDirectory("StoreCoverage")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("stats.sqlite")
        let store = try SnapshotStore(at: url)
        let id = try store.save(try Self.snapshot(commit: "c1", coverage: try CoverageSamples.stored()))

        for damaged in ["1-3:5*,4-x:0", "1:5", "1-3:", "1-3:5**"] {
            try SnapshotHarness.sqlite(url, "UPDATE coverageLine SET lines = '\(damaged)' WHERE \(Self.libFile)")

            #expect(throws: StoreError.corruptReport("the coverage line data of Sources/Lib/Lib.swift"), "\(damaged)") {
                try store.load(id: id)
            }
        }
        try SnapshotHarness.sqlite(url, "UPDATE coverageLine SET lines = '', skipped = '9' WHERE \(Self.libFile)")

        #expect(throws: StoreError.corruptReport("the coverage line data of Sources/Lib/Lib.swift")) {
            try store.load(id: id)
        }
        for damaged in ["forceTry:2:0:0:1", "forceTry:2:0:0:0:1:4", "forceTry:x:0:0:0:1", "forceTry:2:0:0:0:"] {
            try SnapshotHarness.sqlite(
                url,
                "UPDATE coverageLine SET skipped = '', markers = '\(damaged)' WHERE \(Self.libFile)"
            )

            #expect(throws: StoreError.corruptReport("the coverage line data of Sources/Lib/Lib.swift"), "\(damaged)") {
                try store.load(id: id)
            }
        }
    }

    @Test("""
        held coverage whose report row names an encoding this build doesn't write is a damaged store, even over \
        bytes that still inflate
        """)
    func otherEncoding() throws {
        let made = try TemporaryStore("StoreCoverageEncoding")
        defer { made.remove() }
        let id = try made.store.save(try Self.snapshot(commit: "c1", coverage: try CoverageSamples.stored()))
        #expect(try made.store.heldCoverage(id: id) != nil)

        try SnapshotHarness.sqlite(made.url, "UPDATE report SET encoding = 'zstd'")

        // heldMutation reads the report's warnings through the same guard.
        #expect(throws: StoreError.corruptReport("unknown encoding zstd")) {
            try made.store.heldCoverage(id: id)
        }
    }

    @Test(
        "held coverage whose report doesn't inflate, or doesn't decode, is a damaged store",
        arguments: ReportDamage.allCases
    )
    func damagedReport(damage: ReportDamage) throws {
        let made = try TemporaryStore("StoreCoverageDamage")
        defer { made.remove() }
        let id = try made.store.save(try Self.snapshot(commit: "c1", coverage: try CoverageSamples.stored()))
        #expect(try made.store.heldCoverage(id: id) != nil)

        try damage.apply(id: id, in: made.url)

        #expect(throws: StoreError.corruptReport(damage.reason(id: id))) {
            try made.store.heldCoverage(id: id)
        }
    }

    @Test("a v3 store migrates to v11: old rows get no access, owning type or coverage, and new scans get them")
    func migration() throws {
        let directory = try SnapshotHarness.temporaryDirectory("StoreCoverage")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("stats.sqlite")
        let old = try SnapshotHarness.stored(Self.files, commit: "c1", in: try SnapshotStore(at: url))
        let downgrade = StoreDowngrade.undoingVersion4 + ["PRAGMA user_version = 3"]
        try SnapshotHarness.sqlite(url, downgrade.joined(separator: "; "))
        #expect(try Self.query(url, "PRAGMA user_version") == "3\n")
        #expect(try Self.query(url, "SELECT count(*) FROM sqlite_master WHERE name = 'functionCoverage'") == "0\n")

        let store = try SnapshotStore(at: url)
        let migrated = try store.load(id: old.id)

        #expect(try Self.query(url, "PRAGMA user_version") == "11\n")
        #expect(migrated.functions.map(\.key) == old.functions.map(\.key))
        #expect(migrated.functions.allSatisfy { $0.access == nil && $0.typePath == nil && $0.typeFile == nil })
        #expect(migrated.functions.allSatisfy { $0.facts != nil })
        #expect(migrated.coverage == nil)

        let sample = try CoverageSamples.stored()
        let fresh = try store.load(id: try store.save(try Self.snapshot(commit: "c2", coverage: sample)))
        #expect(fresh.functions.allSatisfy { $0.access != nil })
        let peek = try #require(fresh.functions.first { $0.name == "peek" })
        #expect(peek.access == .fileprivate && peek.typePath == "Hidden" && peek.typeFile == "Sources/Lib/Lib.swift")
        #expect(fresh.coverage?.report == sample)
        #expect(try store.load(id: old.id).coverage == nil)
    }

    @Test("a v10 store migrates to v11: whether a started program ran its functions is unknown, all else is kept")
    func startedProgramsMigration() throws {
        let made = try TemporaryStore("StoreCoverage")
        defer { made.remove() }
        let sample = try CoverageSamples.stored()
        let id = try made.store.save(try Self.snapshot(commit: "c1", coverage: sample))
        #expect(try made.store.load(id: id).coverage?.report.records.compactMap(\.inStartedPrograms) == [.ran])
        // A v10 store's reports were schema 13.
        let downgrade = StoreDowngrade.undoingVersion11 + [
            "UPDATE report SET schemaVersion = 13", "UPDATE snapshot SET reportSchemaVersion = 13",
            "PRAGMA user_version = 10"
        ]
        try SnapshotHarness.sqlite(made.url, downgrade.joined(separator: "; "))

        let migrated = try #require(try SnapshotStore(at: made.url).load(id: id).coverage?.report)

        #expect(try made.query("PRAGMA user_version") == "11\n")
        #expect(migrated.records.map(\.key) == sample.records.map(\.key))
        #expect(migrated.records.map(\.lines) == sample.records.map(\.lines))
        #expect(migrated.records.allSatisfy { $0.inStartedPrograms == nil })
    }
}
