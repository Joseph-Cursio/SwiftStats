//
//  IndexCarryEdgesTests+Rows.swift
//  SwiftStatsCoreTests
//
//  The `typeEdge` and `indexSystemModule` rows: damage, what isn't
//  written, order and the JSON (M7b, design §5.2, §5.4, §7.2).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The `typeEdge` and `indexSystemModule` rows (M7b design §5.2, §5.4,
/// §7.2): damage reads as damaged index results, which stop a rescan
/// naming `--drop-index`, never as an edge; a report the rows can't hold
/// isn't written; the rows keep the edges' order and number them from 0,
/// and put the system modules in order; and the JSON spells an edge as
/// §5.4 lists.
extension IndexCarryEdgesTests {
    /// A way to damage the hand-made snapshot's type-edge rows, as SQL on
    /// snapshot `%@`.
    struct EdgeDamage: CustomTestStringConvertible, Sendable {
        /// What the damage is.
        let testDescription: String
        /// The statements, with `%@` for the snapshot.
        let statements: String
    }

    /// Each damage to the rows, each read as damaged.
    static let damages = [
        EdgeDamage(
            testDescription: "a reserved mask bit (6)",
            statements: "UPDATE typeEdge SET mask = mask | 64 WHERE snapshotId = %@ AND ordinal = 0"
        ),
        EdgeDamage(
            testDescription: "a mask bit past 16",
            statements: "UPDATE typeEdge SET mask = mask | 131072 WHERE snapshotId = %@ AND ordinal = 1"
        ),
        EdgeDamage(
            testDescription: "ordinals that don't run from 0",
            statements: "UPDATE typeEdge SET ordinal = ordinal + 10 WHERE snapshotId = %@"
        ),
        EdgeDamage(
            testDescription: "an owner row naming a container too",
            statements: "UPDATE typeEdge SET fromContainer = 'file:x' WHERE snapshotId = %@ AND ordinal = 0"
        ),
        EdgeDamage(
            testDescription: "an owner row with a part null",
            statements: "UPDATE typeEdge SET fromTypeFile = NULL WHERE snapshotId = %@ AND ordinal = 1"
        ),
        EdgeDamage(
            testDescription: "a row with no referrer",
            statements: "UPDATE typeEdge SET fromContainer = NULL WHERE snapshotId = %@ AND ordinal = 2"
        ),
        EdgeDamage(
            testDescription: "two container rows sharing a pair, which SQLite's UNIQUE lets by",
            statements: """
                INSERT INTO typeEdge (snapshotId, ordinal, toUsr, toModule, toTypePath, toTypeFile, fromContainer, mask)
                    SELECT snapshotId, 3, toUsr, toModule, toTypePath, toTypeFile, fromContainer, mask FROM typeEdge
                    WHERE snapshotId = %@ AND ordinal = 2
                """
        )
    ]

    @Test(
        """
        damaged type-edge rows read as damaged index results: the snapshot doesn't load, and a rescan is stopped \
        naming --drop-index, which replaces them
        """,
        arguments: damages
    )
    func damagedRows(_ damage: EdgeDamage) throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let first = try IndexCarrySamples.held(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date)
        )
        let held = try workspace.save(first, drop: [])
        let rescan = try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: IndexCarrySamples.later(1))
        let reason = "the index rows of snapshot \(held.id)"
        #expect(try workspace.store.load(id: held.id).index?.edgeLists?.typeEdges.count == 3)

        try SnapshotHarness.sqlite(
            workspace.store.url,
            damage.statements.replacingOccurrences(of: "%@", with: "\(held.id)")
        )

        #expect(throws: StoreError.corruptReport(reason)) {
            try workspace.store.load(id: held.id)
        }
        #expect(throws: StoreError.damagedIndex(snapshot: "\(first.info.package) at c1", reason: reason)) {
            try workspace.save(rescan, drop: [])
        }
        #expect(try workspace.store.holdsIndex(id: try workspace.save(rescan, drop: .index).id) == false)
    }

    @Test("""
        a report whose type edges the rows can't hold, two sharing a pair, a mask naming no bit or a referrer \
        given both ways or neither, isn't written, and the rows don't normalise it
        """)
    func unwritable() throws {
        let index = try IndexStoreSamples.index(records: [])
        let lists = try #require(index.edgeLists)
        let edges = lists.typeEdges
        let owner = edges[0]
        let container = edges[2]
        let renamed = { (mask: [String], source: IndexTypeEdge.Endpoint?, from: String?) in
            IndexTypeEdge(
                ordinal: owner.ordinal,
                target: owner.target,
                source: source,
                fromContainer: from,
                mask: mask,
                file: owner.file,
                line: owner.line,
                column: owner.column
            )
        }
        let cases: [([IndexTypeEdge], String)] = [
            (edges + [container], "two typeEdge rows of snapshot 7 share a pair"),
            ([renamed(owner.mask + ["reserved"], owner.source, nil)], "names the mask"),
            ([renamed(owner.mask, owner.source, "file:x")], "names its referrer both ways or neither"),
            ([renamed(owner.mask, nil, nil)], "names its referrer both ways or neither")
        ]

        for (list, words) in cases {
            let report = Self.replacing(
                index,
                edgeLists: IndexEdgeLists(typeEdges: list, systemModules: lists.systemModules)
            )
            do {
                _ = try IndexRows(report, collectedAt: "", snapshotId: 7)
                Issue.record("\(words) was written")
            } catch StoreError.corruptReport(let reason) {
                #expect(reason.contains(words), "\(reason)")
            }
            #expect(IndexRows.normalized(report) == report)
        }
    }

    @Test("""
        two edges from one container to types whose USRs differ only in Unicode form are two rows, written and \
        read back
        """)
    func spelledPairs() throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let held = try IndexCarrySamples.held(
            try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date)
        )
        let index = try #require(held.report.index)
        let edge = try #require(index.edgeLists?.typeEdges.last)
        let usrs = [SpelledFacts.composed, SpelledFacts.decomposed].map { "c:@M@Lib@objc(cs)" + $0 }
        let edges = usrs.enumerated().map { place, usr in
            IndexTypeEdge(
                ordinal: place,
                target: IndexTypeEdge.Endpoint(usr: usr, module: "Lib", typePath: "Hidden", typeFile: nil),
                source: nil,
                fromContainer: edge.fromContainer,
                mask: edge.mask,
                file: edge.file,
                line: edge.line,
                column: edge.column
            )
        }
        let report = Self.replacing(index, edgeLists: IndexEdgeLists(typeEdges: edges, systemModules: []))
        let status = try #require(held.report.collectors.first { $0.name == IndexAdapter.name })
        let snapshot = ScannedSnapshot(
            info: held.info,
            report: held.report.with(index: IndexRows.normalized(report), status: status)
        )
        let stored = try workspace.store.load(id: try workspace.save(snapshot, drop: []).id)

        #expect(usrs[0] == usrs[1])
        #expect(stored.index?.edgeLists?.typeEdges.map { Array($0.target.usr.utf8) } == usrs.map { Array($0.utf8) })
    }

    @Test("""
        the rows keep the type edges' order, numbering them from 0 by place, and give the system modules by \
        target, then module, in NFC by bytes, code point order breaking a tie
        """)
    func rowOrder() throws {
        let index = try IndexStoreSamples.index(records: [])
        let lists = try #require(index.edgeLists)
        let edges = lists.typeEdges
        let renumbered = edges.enumerated().map { place, edge in
            IndexTypeEdge(
                ordinal: place + 5,
                target: edge.target,
                source: edge.source,
                fromContainer: edge.fromContainer,
                mask: edge.mask,
                file: edge.file,
                line: edge.line,
                column: edge.column
            )
        }
        let decomposed = "Cafe\u{301}"
        let composed = "Caf\u{E9}"
        let modules = [
            IndexSystemModule(module: "Lib", systemModule: "Swift"),
            IndexSystemModule(module: "Lib", systemModule: decomposed),
            IndexSystemModule(module: "Lib", systemModule: composed),
            IndexSystemModule(module: "App", systemModule: "Swift")
        ]

        let normalized = IndexRows.normalized(
            Self.replacing(index, edgeLists: IndexEdgeLists(typeEdges: renumbered, systemModules: modules))
        ).edgeLists

        #expect(normalized?.typeEdges == edges)
        #expect(normalized?.typeEdges.map(\.ordinal) == [0, 1, 2])
        #expect(normalized?.systemModules.map { "\($0.module) \($0.systemModule)" } == [
            "App Swift", "Lib \(decomposed)", "Lib \(composed)", "Lib Swift"
        ])
        #expect(IndexRows.normalized(Self.replacing(index, edgeLists: nil)).edgeLists == nil)
    }

    @Test("""
        an edge is spelled as design §5.4 lists: to and from by USR, module, type path and a file only when \
        file-scoped, a container in fromContainer, the mask as bit names in bit order
        """)
    func spelling() throws {
        let index = try IndexStoreSamples.index(records: [])
        let lists = try #require(index.edgeLists)
        let edges = lists.typeEdges
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let text = { (edge: IndexTypeEdge) in String(bytes: try encoder.encode(edge), encoding: .utf8) ?? "" }

        #expect(try text(edges[0]) == """
            {"column":5,"file":"Sources/Lib/Lib.swift",\
            "from":{"module":"Lib","typeFile":"Sources/Lib/Lib.swift","typePath":"Hidden","usr":"s:3Lib6Hidden"},\
            "line":9,"mask":["edge","sameTarget","ownerTarget","typeMention","sitePlain"],"ordinal":0,\
            "to":{"module":"Lib","typePath":"Finder","usr":"s:3Lib6FinderL_V"}}
            """)
        #expect(try text(edges[2]) == """
            {"column":3,"file":"Sources/Lib/Lib.swift","fromContainer":"record:Lib::func one() -> Int",\
            "line":2,"mask":["otherTarget","memberCase"],"ordinal":2,\
            "to":{"module":"Lib","typeFile":"Sources/Lib/Lib.swift","typePath":"Hidden","usr":"s:3Lib6Hidden"}}
            """)
        let rows = try IndexRows(index, collectedAt: "", snapshotId: 1)
        let masks = [0b10_0010_0000_1011, 0b1000_0111_0000_1011, 0b100_0000_0000_0100]
        #expect(rows.edgeRows?.typeEdges.map(\.mask) == masks)
        #expect(TypeEdgeMask(names: TypeEdgeMask.defined.names) == .defined)
        #expect(TypeEdgeMask(names: ["edge", "reserved"]) == nil)
    }

    @Test("""
        the index block reads its two lists back together, with neither when neither is written, and doesn't read \
        holding only one of them
        """)
    func decodedTogether() throws {
        let index = try IndexStoreSamples.index(records: [])
        let written = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(index))
        let object = try #require(written as? [String: Any])
        let decode = { (keys: [String]) throws -> IndexReport in
            let kept = object.filter { keys.contains($0.key) == false }
            return try JSONDecoder().decode(IndexReport.self, from: try JSONSerialization.data(withJSONObject: kept))
        }

        #expect(try decode([]) == index)
        #expect(try decode(["typeEdges", "systemModules"]) == Self.replacing(index, edgeLists: nil))
        #expect(throws: DecodingError.self) {
            try decode(["typeEdges"])
        }
        #expect(throws: DecodingError.self) {
            try decode(["systemModules"])
        }
    }
}
