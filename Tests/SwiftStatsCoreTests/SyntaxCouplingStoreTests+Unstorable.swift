//
//  SyntaxCouplingStoreTests+Unstorable.swift
//  SwiftStatsCoreTests
//
//  A block the v7 rows can't hold (M7b, design §7.2): an edge naming a
//  type the block doesn't list, or two types sharing an identity. Saving
//  it throws a damaged report, and a fresh scan, which builds its block
//  through the rows, stops with `ScanError.couplingUnstorable` instead of
//  keeping the block as built. Identities are equal as strings, so two
//  spellings of one path in different normal forms share one; a package
//  declaring both still scans, since SwiftCodeMetrics merges them first.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingStoreTests {
    /// The composed spelling of the path the normal-form tests use.
    private static let composed = "Caf\u{E9}"
    /// Its decomposed spelling.
    private static let decomposed = "Cafe\u{301}"

    /// `type` with its path `path`, through its JSON.
    private static func renamed(_ type: SyntaxTypeValues, to path: String) throws -> SyntaxTypeValues {
        let json = try JSONEncoder().encode(type)
        var object = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
        object["typePath"] = path
        return try JSONDecoder().decode(SyntaxTypeValues.self, from: JSONSerialization.data(withJSONObject: object))
    }

    /// `block` with `types` and no edge, cycle, import or extension.
    private static func only(_ types: [SyntaxTypeValues], of block: SyntaxCouplingReport) -> SyntaxCouplingReport {
        SyntaxCouplingReport(
            types: types,
            typeEdges: [],
            typeCycles: [],
            moduleEdges: [],
            unresolvedExtensions: [],
            crossCheck: block.crossCheck
        )
    }

    @Test("an edge to a type the block lacks can't be saved, and stops a fresh scan instead of being kept")
    func danglingEdge() throws {
        let block = try SyntaxTypeJoinTests.fixture().report
        let edge = try #require(block.typeEdges.first)
        let dangling = SyntaxCouplingReport(
            types: block.types.filter { $0.identity != edge.target },
            typeEdges: block.typeEdges,
            typeCycles: [],
            moduleEdges: block.moduleEdges,
            unresolvedExtensions: block.unresolvedExtensions,
            crossCheck: block.crossCheck
        )
        let reason = "the syntax type edge \(edge.source.parts) → \(edge.target.parts) names a type the block lacks"

        #expect(throws: StoreError.corruptReport(reason)) { try SyntaxCouplingRows(dangling, snapshotId: 1) }
        #expect(throws: ScanError.couplingUnstorable(reason)) { try SyntaxCouplingRows.normalized(dangling) }
        #expect(ScanError.couplingUnstorable(reason).description
            == "the scan's syntax coupling doesn't fit the store's rows: \(reason)")
    }

    @Test("two types whose identities differ only in normal form share one identity, which the rows refuse")
    func sharedIdentity() throws {
        let block = try SyntaxTypeJoinTests.fixture().report
        let type = try #require(block.types.first { $0.kindClass == .nominal && $0.localTo.isEmpty })
        let nfc = try Self.renamed(type, to: Self.composed)
        let nfd = try Self.renamed(type, to: Self.decomposed)
        #expect(nfc.identity == nfd.identity)
        #expect(Array(nfc.typePath.utf8) != Array(nfd.typePath.utf8))
        #expect(SyntaxTypeIdentity.precedes(nfd.identity, nfc.identity))
        let reason = "two syntax types share the identity \(nfc.identity.parts)"

        let shared = Self.only([nfc, nfd], of: block)

        #expect(throws: StoreError.corruptReport(reason)) { try SyntaxCouplingRows(shared, snapshotId: 1) }
        #expect(throws: ScanError.couplingUnstorable(reason)) { try SyntaxCouplingRows.normalized(shared) }
        #expect(try SyntaxCouplingRows.normalized(Self.only([nfd], of: block)).types == [nfd])
    }

    @Test("a package declaring a type in both normal forms scans, with one syntax type for the two")
    func normalFormScan() throws {
        let package = try TemporaryPackage([
            "Sources/Lib/Composed.swift": "public struct \(Self.composed) {}\n",
            "Sources/Lib/Decomposed.swift": "public struct \(Self.decomposed) {}\n"
        ])
        defer { package.remove() }

        let snapshot = try SnapshotHarness.scan(package, commit: nil)

        let block = try #require(snapshot.report.syntaxCoupling)
        #expect(block.types.filter { $0.typePath == Self.composed }.count == 1)
    }
}
