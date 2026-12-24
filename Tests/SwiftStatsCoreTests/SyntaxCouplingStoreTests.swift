//
//  SyntaxCouplingStoreTests.swift
//  SwiftStatsCoreTests
//
//  Store v7 (M7b, design §7, §9.2; step 5): a scan's `syntaxCoupling`
//  block and its records' coupling read back from their rows exactly as
//  its JSON holds them, and the stored report equals the fresh one; the
//  rows go with the snapshot when a rescan replaces it; a scan builds its
//  block through the rows, which put it in identity order and rebuild the
//  cycles; whether a snapshot holds the block is its report's coupling
//  definition, never its row count; and a v6 store migrates with null
//  coupling and no block for what it held. Damaged rows are
//  `SyntaxCouplingStoreTests+Damage`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The store's v7 rows.
@Suite("Store v7 rows")
struct SyntaxCouplingStoreTests {
    /// A library of three types, two edges, an import and a global the
    /// one method reads.
    static let shapes = [
        "Sources/Lib/Lib.swift": """
            import Foundation

            public let limit = 3

            public protocol Shape {
                func area() -> Int
            }

            public struct Box: Shape {
                let side: Int

                public func area() -> Int { side * side * limit }
            }

            public struct Holder {
                let box: Box
            }

            """
    ]

    /// A library with no type and no import.
    private static let bare = [
        "Sources/Lib/Lib.swift": "public func double(_ value: Int) -> Int { value * 2 }\n"
    ]

    /// The v7 tables' row counts for snapshot `id`, in
    /// `StoreDowngrade.couplingTables`' order, `|`-separated.
    static func rowCounts(id: Int64) -> String {
        "SELECT " + StoreDowngrade.couplingTables.map { table in
            "(SELECT count(*) FROM \(table) WHERE snapshotId = \(id))"
        }
        .joined(separator: " || '|' || ")
    }

    /// Rewrites snapshot `id`'s stored report in `made` without
    /// `metrics.couplingDefinition`, keeping its schema.
    static func removeCouplingDefinition(id: Int64, in made: TemporaryStore) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = try encoder.encode(try made.store.report(id: id))
        var object = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
        var metrics = try #require(object["metrics"] as? [String: Any])
        metrics["couplingDefinition"] = nil
        object["metrics"] = metrics
        let edited = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let hex = try ReportCompression.deflate(edited).map { String(format: "%02x", $0) }.joined()
        try SnapshotHarness.sqlite(
            made.url,
            "UPDATE report SET data = x'\(hex)', uncompressedLength = \(edited.count) WHERE snapshotId = \(id)"
        )
    }

    @Test("the Coupling fixture's block, records and report read back from the store as the fresh scan holds them")
    func freshEqualsStored() async throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let snapshot = outcome.snapshot
            let block = try #require(snapshot.report.syntaxCoupling)
            let id = try made.store.save(snapshot)
            let stored = try made.store.load(id: id)

            #expect(stored.syntaxCoupling?.report(crossCheck: block.crossCheck) == block)
            #expect(try made.store.syntaxCoupling(id: id) == stored.syntaxCoupling)
            #expect(try made.store.report(id: id) == snapshot.report)
            let rows = Dictionary(stored.functions.map { ($0.key, $0) }) { first, _ in first }
            #expect(stored.functions.count == snapshot.report.records.count)
            for record in snapshot.report.records {
                #expect(rows[record.key]?.coupling == record.coupling, "\(record.key)")
            }
            let statuses = stored.functions.map { $0.coupling?.status }
            #expect(statuses.contains(.computed) && statuses.contains(.placed))
            #expect(try made.query(Self.rowCounts(id: id)) == "92|52|11|1|0|0\n")
            #expect(try made.query("SELECT min(ordinal) || '|' || max(ordinal) FROM syntaxType") == "0|91\n")
            #expect(block.typeCycles.count == 4 && stored.syntaxCoupling?.cycles == block.typeCycles)

            let replacing = try made.store.save(snapshot)

            #expect(try made.query(Self.rowCounts(id: replacing)) == "92|52|11|1|0|0\n")
            #expect(try made.query("SELECT count(*) FROM syntaxType") == "92\n")
            #expect(try made.store.load(id: replacing).syntaxCoupling == stored.syntaxCoupling)
        }
    }

    @Test("v7 adds the 25 function columns, null and typed as the design says, and the six tables with their indexes")
    func schema() throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        let names = StoreDowngrade.couplingFunctionColumns
        let quoted = names.map { "'\($0)'" }.joined(separator: ", ")

        let columns = try made.query("""
            SELECT name || ' ' || type || ' ' || "notnull" FROM pragma_table_info('function')
            WHERE name IN (\(quoted)) ORDER BY cid
            """)

        let expected = names.map { name in
            "\(name) \(["couplingStatus", "commonCouplingNames"].contains(name) ? "TEXT" : "INTEGER") 0\n"
        }
        #expect(columns == expected.joined())
        #expect(StoreMigrations.couplingFunctionColumns.map(\.name) == names)
        #expect(Set(FunctionRow.CouplingColumns.allCases.map(\.rawValue)) == Set(names))
        let tables = StoreDowngrade.couplingTables.map { "'\($0)'" }.joined(separator: ", ")
        #expect(try made.query("SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN (\(tables))")
            == "6\n")
        #expect(try made.query("""
            SELECT name FROM sqlite_master WHERE name IN ('syntaxTypeEdgeTarget', 'typeEdgeTarget') ORDER BY name
            """) == "syntaxTypeEdgeTarget\ntypeEdgeTarget\n")
        let unique = "SELECT count(*) FROM pragma_index_list('%@') WHERE \"unique\" = 1 AND origin = 'u'"
        #expect(try made.query(unique.replacingOccurrences(of: "%@", with: "syntaxType")) == "1\n")
        #expect(try made.query(unique.replacingOccurrences(of: "%@", with: "typeEdge")) == "1\n")
    }

    @Test("a scan's block goes through the rows: types in identity order, edges by ordinal, cycles rebuilt")
    func normalized() throws {
        let block = try SyntaxTypeJoinTests.fixture().report
        let shuffled = SyntaxCouplingReport(
            types: block.types.reversed(),
            typeEdges: block.typeEdges.reversed(),
            typeCycles: [],
            moduleEdges: block.moduleEdges.reversed(),
            unresolvedExtensions: block.unresolvedExtensions.reversed(),
            crossCheck: block.crossCheck
        )

        #expect(try SyntaxCouplingRows.normalized(shuffled) == block)
        #expect(try SyntaxCouplingRows.normalized(block) == block)
        #expect(block.typeCycles.count == 4 && block.moduleEdges.count == 11)
    }

    @Test("a package with no type and no import holds the block with every list empty, and no row")
    func emptyBlock() throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }

        let stored = try SnapshotHarness.stored(Self.bare, commit: "c1", in: made.store)

        let empty = StoredSyntaxCoupling(types: [], edges: [], moduleEdges: [], unresolvedExtensions: [])
        #expect(stored.syntaxCoupling == empty)
        #expect(try made.query(Self.rowCounts(id: stored.id)) == "0|0|0|0|0|0\n")
        #expect(stored.functions.first?.coupling?.status == .computed)
    }

    @Test("a report without a coupling definition holds no block, whatever rows its snapshot has")
    func presenceByDefinition() throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        let stored = try SnapshotHarness.stored(Self.shapes, commit: "c1", in: made.store)
        #expect(stored.syntaxCoupling?.types.count == 3)
        #expect(stored.syntaxCoupling?.edges.count == 2)

        try Self.removeCouplingDefinition(id: stored.id, in: made)

        #expect(try made.store.report(id: stored.id).metrics.couplingDefinition == nil)
        #expect(try made.store.load(id: stored.id).syntaxCoupling == nil)
        #expect(try made.store.syntaxCoupling(id: stored.id) == nil)
        #expect(try made.query(Self.rowCounts(id: stored.id)) == "3|2|1|0|0|0\n")
    }

    @Test("a v9 store migrates to v10: its edges' references inside an #if are unknown, not zero")
    func conditionalReferencesMigration() throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        let old = try SnapshotHarness.stored(Self.shapes, commit: "c1", in: made.store)
        // A v9 store's reports were schema 12.
        let downgrade = StoreDowngrade.undoingVersion10 + [
            "UPDATE report SET schemaVersion = 12", "UPDATE snapshot SET reportSchemaVersion = 12",
            "PRAGMA user_version = 9"
        ]
        try SnapshotHarness.sqlite(made.url, downgrade.joined(separator: "; "))

        let migrated = try SnapshotStore(at: made.url).load(id: old.id)
        let edges = try #require(migrated.syntaxCoupling).edges

        #expect(try made.query("PRAGMA user_version") == "10\n")
        #expect(try #require(old.syntaxCoupling).edges.map(\.conditionalReferences) == [0, 0])
        #expect(edges.map(\.references) == [1, 1])
        #expect(edges.map(\.conditionalReferences) == [nil, nil])
    }

    @Test("a v6 store migrates to v10: old rows read back with no coupling and no block, and new scans store theirs")
    func migration() throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        let old = try SnapshotHarness.stored(Self.shapes, commit: "c1", in: made.store)
        // A v6 store was written by M7, whose reports were schema 9.
        let downgrade = StoreDowngrade.undoingVersion7 + [
            "UPDATE report SET schemaVersion = 9", "UPDATE snapshot SET reportSchemaVersion = 9",
            "PRAGMA user_version = 6"
        ]
        try SnapshotHarness.sqlite(made.url, downgrade.joined(separator: "; "))
        let tables = StoreDowngrade.couplingTables.map { "'\($0)'" }.joined(separator: ", ")
        let count = "SELECT count(*) FROM sqlite_master WHERE name IN (\(tables))"
        #expect(try made.query("PRAGMA user_version") == "6\n")
        #expect(try made.query(count) == "0\n")
        #expect(try made.query("SELECT count(*) FROM pragma_table_info('function') WHERE name = 'fanOut'") == "0\n")

        let store = try SnapshotStore(at: made.url)
        let migrated = try store.load(id: old.id)

        #expect(try made.query("PRAGMA user_version") == "10\n")
        #expect(try made.query(count) == "6\n")
        let nulls = StoreDowngrade.couplingFunctionColumns.map { "\($0) IS NULL" }.joined(separator: " AND ")
        #expect(try made.query("SELECT count(*) = (SELECT count(*) FROM function) FROM function WHERE \(nulls)")
            == "1\n")
        #expect(old.functions.allSatisfy { $0.coupling != nil })
        #expect(migrated.functions == StoreDowngrade.withoutCoupling(old.functions))
        #expect(migrated.syntaxCoupling == nil)
        let package = try TemporaryPackage(Self.shapes)
        defer { package.remove() }
        let snapshot = try SnapshotHarness.scan(package, commit: "c2")
        let fresh = try store.load(id: try store.save(snapshot))
        let block = try #require(snapshot.report.syntaxCoupling)
        #expect(fresh.syntaxCoupling?.report(crossCheck: block.crossCheck) == block)
        #expect(Dictionary(uniqueKeysWithValues: fresh.functions.map { ($0.key, $0.coupling) })
            == Dictionary(uniqueKeysWithValues: snapshot.report.records.map { ($0.key, $0.coupling) }))
        #expect(try store.load(id: old.id).syntaxCoupling == nil)
    }
}
