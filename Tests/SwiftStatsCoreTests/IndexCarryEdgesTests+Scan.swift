//
//  IndexCarryEdgesTests+Scan.swift
//  SwiftStatsCoreTests
//
//  The Coupling fixture's index block and the not-found warning (M7b,
//  design §5.1, §5.4, §5.5).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// M7b's index block on a scan (M7b design §5.1, §5.4, §5.5): the Coupling
/// fixture's T1 scan holds every type-edge row and system module the
/// recording gives, under the `edges:` option last among the index's,
/// through the rows and back from the store unchanged; and a type mention
/// whose token isn't found in SwiftStats' parse is counted in a warning on
/// no file, led by `index: ` so a carry keeps it.
extension IndexCarryEdgesTests {
    @Test("""
        the Coupling fixture's T1 scan holds the recording's 64 type edges and 16 system modules under the \
        edges: option, as the rows give them and the store reads them back
        """)
    func fixtureBlock() async throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        let edges = harness.coupling.typeEdges
        try await CouplingFixtureScan.indexed().run { _, outcome in
            let index = try #require(outcome.report.index)
            let made = try TemporaryStore("IndexCarryEdges")
            defer { made.remove() }

            let id = try made.store.save(outcome.snapshot)

            let lists = try #require(index.edgeLists)
            #expect(lists == edges.lists)
            #expect(lists.typeEdges == edges.report && lists.systemModules == edges.systemModuleReport)
            #expect(lists.typeEdges.count == 64 && lists.systemModules.count == 16)
            #expect(lists.typeEdges.map(\.ordinal) == Array(0..<64))
            #expect(lists.typeEdges.map(\.mask) == edges.rows.map(\.mask.names))
            #expect(IndexRows.normalized(index) == index)
            #expect(outcome.statuses[IndexAdapter.name]?.options.last == "edges: " + TypeEdges.rule)
            #expect(outcome.report.warnings.isEmpty)
            #expect(try made.store.load(id: id).index?.report == index)
            let counts = "SELECT count(*) FROM typeEdge; SELECT count(*) FROM indexSystemModule"
            #expect(try made.query(counts) == "64\n16\n")
        }
    }

    @Test("""
        a type edge's JSON names its referrer as the rows do: an owner by USR and identity, a container by its \
        description, the file-scoped file only when there is one
        """)
    func fixtureReferrers() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        let edges = harness.coupling.typeEdges

        let pairs = zip(edges.rows, edges.report)

        for (row, edge) in pairs {
            #expect(edge.target.usr == row.toUsr && edge.target.typePath == row.toType.typePath)
            #expect(edge.target.typeFile == row.toType.writtenFile)
            #expect(edge.file == row.file && edge.line == row.line && edge.column == row.column)
            switch row.from {
            case let .owner(usr, identity):
                #expect(edge.source?.usr == usr && edge.source?.module == identity.module && edge.fromContainer == nil)
                #expect(edge.source?.typeFile == identity.writtenFile)

            case .container(let description):
                #expect(edge.fromContainer == description && edge.source == nil)
            }
        }
        #expect(edges.report.contains { $0.source == nil } && edges.report.contains { $0.source != nil })
        #expect(edges.report.contains { $0.target.typeFile != nil })
    }

    @Test("""
        type mentions whose token isn't found give one warning on no file counting them, in design §5.1's words, \
        which a carry keeps; with the parse there is none
        """)
    func notFoundWarning() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        var unparsed = harness.scan
        unparsed.parsed = [:]
        let coupling = { (scan: IndexAdapter.Scan) in
            IndexCoupling(
                snapshot: harness.snapshot,
                join: harness.input.join,
                scan: scan,
                joinable: harness.joinable,
                packageTargets: harness.packageTargets
            )
        }

        let without = coupling(unparsed)
        let with = coupling(harness.scan)

        let count = without.typeEdges.siteNotFound
        let warning = ScanWarning(
            file: nil,
            message: "index: \(count) type mentions had no token at their position in SwiftStats' parse; their site "
                + "class is plain"
        )
        #expect(count > 0)
        #expect(without.warnings == [warning])
        #expect(IndexCarry.describesResults(warning))
        #expect(with.typeEdges.siteNotFound == 0 && with.warnings.isEmpty)
        #expect(with.typeEdges.siteNotFoundWarning == nil)
        #expect(without.typeEdges.rows.map(\.from) == with.typeEdges.rows.map(\.from))
    }
}
