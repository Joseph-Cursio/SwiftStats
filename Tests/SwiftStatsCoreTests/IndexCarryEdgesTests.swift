//
//  IndexCarryEdgesTests.swift
//  SwiftStatsCoreTests
//
//  M7b's type edges and system modules through the store and the T1 carry
//  (M7b, design §5.4, §5.5, §9.2 step 6b).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// M7b's type edges and system modules through the store and the T1 carry
/// (M7b design §5.4, §5.5, §9.2), on the hand-made snapshots of a small
/// package: a held run whose options have no `edges:` rule, as every M7
/// run has none, refuses a plain rescan in §5.5's words, writing nothing,
/// and `--drop-index` replaces it; one with this build's rule carries, its
/// `typeEdge` and `indexSystemModule` rows the same; and whether a report
/// holds the two lists follows the run's options, never the rows there
/// are. Damaged rows, the rows' order and the JSON are
/// `IndexCarryEdgesTests+Rows`, the fixture scan's block and the
/// not-found warning `IndexCarryEdgesTests+Scan`.
@Suite("Index carry of type edges")
struct IndexCarryEdgesTests {
    /// The `typeEdge` columns, in order, as `sqlite3` prints them.
    static let edgeColumns = """
        ordinal, toUsr, toModule, toTypePath, toTypeFile, quote(fromUsr), quote(fromModule), quote(fromTypePath), \
        quote(fromTypeFile), quote(fromContainer), mask, file, line, "column"
        """

    /// `sqlite3`'s output for `statement` on the store at `url`.
    static func query(_ url: URL, _ statement: String) throws -> String {
        let output = try ProcessRunner.run(
            executable: "/usr/bin/sqlite3",
            arguments: [url.path, statement],
            in: url.deletingLastPathComponent()
        )
        return String(bytes: output, encoding: .utf8) ?? ""
    }

    /// Snapshot `id`'s `typeEdge` rows by ordinal, then its
    /// `indexSystemModule` rows by target and module, one line each, in the
    /// store at `url`.
    static func rows(id: Int64, in url: URL) throws -> String {
        try query(url, """
            SELECT \(edgeColumns) FROM typeEdge WHERE snapshotId = \(id) ORDER BY ordinal;
            SELECT module, systemModule FROM indexSystemModule WHERE snapshotId = \(id) ORDER BY module, systemModule;
            """)
    }

    /// `index` with `edgeLists` as its two M7b lists.
    static func replacing(_ index: IndexReport, edgeLists: IndexEdgeLists?) -> IndexReport {
        IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: index.records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: index.moduleEdges,
            types: index.types,
            familyReferences: index.familyReferences,
            familyTypeReferences: index.familyTypeReferences,
            files: index.files,
            edgeLists: edgeLists
        )
    }

    /// `snapshot` with its index run's options `options`, and its index
    /// block holding `edgeLists`.
    static func with(
        options: [String],
        edgeLists: IndexEdgeLists?,
        in snapshot: ScannedSnapshot
    ) throws -> ScannedSnapshot {
        let run = IndexCarrySamples.ran(IndexAdapter.name, options: options)
        let index = try #require(snapshot.report.index)
        return ScannedSnapshot(
            info: snapshot.info.with(run: run),
            report: snapshot.report.with(
                index: replacing(index, edgeLists: edgeLists),
                status: run.status
            )
        )
    }

    /// `snapshot` as an M7 build stored it: its index run's options
    /// without an `edges:` rule, and no type edges or system modules.
    static func beforeM7b(_ snapshot: ScannedSnapshot) throws -> ScannedSnapshot {
        try with(
            options: IndexAdapter.options.filter { $0.hasPrefix("edges: ") == false },
            edgeLists: nil,
            in: snapshot
        )
    }

    @Test("""
        a held run without an edges: rule refuses a plain rescan in design §5.5's words, writing nothing; one under \
        another edges: rule is refused as such; --drop-index replaces it without T1 results
        """)
    func refusedWithoutEdges() throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let full = try IndexCarrySamples.held(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date)
        )
        let first = try Self.beforeM7b(full)
        let older = try Self.with(
            options: IndexAdapter.options.map { option in
                option.hasPrefix("edges: ") ? "edges: v0: an older rule" : option
            },
            edgeLists: full.report.index?.edgeLists,
            in: full
        )
        let rescan = try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: IndexCarrySamples.later(1))
        let name = first.info.package
        let date = SnapshotScanner.format(SnapshotHarness.date)
        let held = try workspace.save(first, drop: [])
        let reason = "`index` was collected without an `edges:` rule (before M7b)"
        let refused = IndexCarrySamples.refused(reason, package: name)

        #expect(throws: refused) {
            try workspace.save(rescan, drop: [])
        }
        #expect(refused.description == """
            the snapshot of \(name) at c1 holds index results from \(date) that this scan can't keep (`index` was \
            collected without an `edges:` rule (before M7b)); run scan --index to collect them again, or \
            --drop-index to replace them
            """)
        #expect(try workspace.store.snapshotID(package: name, packagePath: "", commit: "c1", isDirty: false) == held.id)
        #expect(try workspace.store.load(id: held.id).index?.edgeLists == nil)
        #expect(try Self.rows(id: held.id, in: workspace.store.url).isEmpty)

        let dropped = try workspace.save(rescan, drop: .index)

        #expect(dropped.snapshot == rescan)
        #expect(try workspace.store.holdsIndex(id: dropped.id) == false)
        _ = try workspace.save(older, drop: [])
        #expect(throws: IndexCarrySamples.refused("`index` was collected under another `edges:` rule", package: name)) {
            try workspace.save(rescan, drop: [])
        }
    }

    @Test("""
        a held run under this build's edges: rule carries onto a plain rescan, its typeEdge and indexSystemModule \
        rows the same, twice (each save replacing the last), and the carried run keeps the option
        """)
    func carriedRows() throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let first = try IndexCarrySamples.held(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date)
        )
        let index = try #require(first.report.index)
        let held = try workspace.save(first, drop: [])
        let rows = try Self.rows(id: held.id, in: workspace.store.url)

        let second = try workspace.save(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: IndexCarrySamples.later(1)),
            drop: []
        )
        let secondRows = try Self.rows(id: second.id, in: workspace.store.url)
        let third = try workspace.save(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: IndexCarrySamples.later(2)),
            drop: []
        )

        let lists = try #require(index.edgeLists)
        #expect(lists.typeEdges.count == 3 && lists.systemModules.count == 3)
        #expect(rows.split(separator: "\n").count == 6)
        #expect(secondRows == rows)
        #expect(try Self.rows(id: third.id, in: workspace.store.url) == rows)
        for carried in [second.snapshot, third.snapshot] {
            #expect(carried.report.index?.edgeLists == lists)
            let run = try #require(carried.info.collectors.first { $0.name == IndexAdapter.name })
            #expect(run.options.last == "edges: " + TypeEdges.rule)
        }
        #expect(try workspace.store.load(id: third.id).index?.edgeLists == lists)
    }

    @Test("""
        the lists are there exactly when the index run's options hold an edges: rule: empty lists with no row read \
        back empty, and rows under a run without the rule read back as no lists, in the store and the held results
        """)
    func presenceByOption() throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let full = try IndexCarrySamples.held(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date)
        )
        let none = IndexEdgeLists(typeEdges: [], systemModules: [])
        let empty = try Self.with(options: IndexAdapter.options, edgeLists: none, in: full)

        let emptyID = try workspace.save(empty, drop: []).id

        #expect(try Self.rows(id: emptyID, in: workspace.store.url).isEmpty)
        let stored = try workspace.store.load(id: emptyID).index
        #expect(stored?.edgeLists == none)
        #expect(try workspace.store.heldIndex(id: emptyID)?.index?.edgeLists == none)

        let older = try Self.beforeM7b(full)
        let olderID = try workspace.save(older, drop: .index).id
        try SnapshotHarness.sqlite(workspace.store.url, """
            INSERT INTO typeEdge (snapshotId, ordinal, toUsr, toModule, toTypePath, toTypeFile, fromContainer, mask)
                VALUES (\(olderID), 0, 's:3Lib3BoxV', 'Lib', 'Box', '', 'file:Sources/Lib/Lib.swift', 2);
            INSERT INTO indexSystemModule (snapshotId, module, systemModule) VALUES (\(olderID), 'Lib', 'Swift');
            """)

        #expect(try Self.rows(id: olderID, in: workspace.store.url).split(separator: "\n").count == 2)
        let read = try workspace.store.load(id: olderID).index
        #expect(read != nil && read?.edgeLists == nil)
        #expect(try workspace.store.heldIndex(id: olderID)?.index?.edgeLists == nil)
        let report = try #require(read?.report)
        let json = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(report))
        let keys = try #require(json as? [String: Any]).keys
        #expect(keys.contains("types"))
        #expect(keys.contains("typeEdges") == false && keys.contains("systemModules") == false)
    }
}
