//
//  CrossCheckShapeTests+Fixture.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckShape` against the Coupling fixture's T1 block (M7b PBT round
//  2, design §4.1): the facts of the fixture scanned with `--index`, read
//  by the model, and the block the scan holds, read from its JSON.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapeTests {
    /// The fixture's facts as the references read them, and its block as a
    /// JSON object.
    private struct Scanned {
        /// The facts.
        let facts: CrossCheckReference.Facts
        /// The block's JSON.
        let block: [String: Any]
        /// The block's items, listed.
        let listings: [CrossCheckListing]

        /// What `report` holds.
        init(_ report: ScanReport) throws {
            let check = try #require(report.syntaxCoupling).crossCheck
            facts = CrossCheckFactsGen.reference(CrossCheckFacts(report: report))
            let data = try JSONEncoder().encode(check)
            block = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            listings = CrossCheckListing.listings(check)
        }

        /// The objects of the block's array `name`.
        func objects(_ name: String) throws -> [[String: Any]] {
            try #require(block[name] as? [[String: Any]])
        }
    }

    /// The endpoints of an item: its ends, its members and the cycles it
    /// overlaps.
    private static func endpoints(of item: [String: Any]) -> [[String: Any]] {
        let ends = ["from", "to"].compactMap { item[$0] as? [String: Any] }
        let members = item["members"] as? [[String: Any]] ?? []
        let overlapping = item["overlapping"] as? [[[String: Any]]] ?? []
        return ends + members + overlapping.flatMap(\.self)
    }

    /// The key an encoded endpoint names.
    private static func key(of endpoint: [String: Any]) throws -> CrossCheckReference.Key {
        CrossCheckReference.Key(
            module: try #require(endpoint["module"] as? String),
            typePath: try #require(endpoint["typePath"] as? String),
            typeFile: try #require(endpoint["typeFile"] as? String),
            isGroup: endpoint["kindClass"] as? String != "nominal"
        )
    }

    @Test("the fixture's T1 agreements, excluded pairs and fixed lists are the model's, with agreements of each family")
    func fixtureAgreements() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let scanned = try Scanned(outcome.report)
            let agreements = try scanned.objects("agreements").map { entry in
                CrossCheckShape.Agreement(
                    family: try #require(entry["family"] as? String),
                    count: try #require(entry["count"] as? Int)
                )
            }
            #expect(agreements == CrossCheckShape.agreements(scanned.facts))
            #expect(agreements.map(\.count).min() != 0)

            let excluded = try #require(scanned.block["excluded"] as? [String: Int])
            let expected = CrossCheckShape.excluded(scanned.facts)
            #expect(excluded == [
                "selfPairs": expected.selfPairs, "implicitModulePairs": expected.implicitModulePairs
            ])
            #expect(scanned.block["notProducedInM7b"] as? [String] == CrossCheckShape.notProducedInM7b)
            #expect(scanned.block["noIndexCounterpart"] as? [String] == CrossCheckShape.noIndexCounterpart)
        }
    }

    @Test("the fixture's T1 counts and countsBySide are the model's over its items")
    func fixtureCounts() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let scanned = try Scanned(outcome.report)
            let counts = try scanned.objects("counts").map { entry in
                CrossCheckShape.KindCount(
                    kind: try #require(entry["kind"] as? String),
                    count: try #require(entry["count"] as? Int)
                )
            }
            #expect(counts == CrossCheckShape.counts(of: scanned.listings))
            let bySide = try scanned.objects("countsBySide").map { entry in
                CrossCheckShape.SideCount(
                    kind: try #require(entry["kind"] as? String),
                    family: try #require(entry["family"] as? String),
                    side: entry["side"] as? String,
                    count: try #require(entry["count"] as? Int)
                )
            }
            #expect(bySide == CrossCheckShape.countsBySide(of: scanned.listings))
        }
    }

    @Test("the fixture's T1 module value items are the model's, each with its numbers and what explains it")
    func fixtureValues() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let scanned = try Scanned(outcome.report)
            let differing = CrossCheckShape.moduleValues(scanned.facts).filter { $0.agrees == false }
            let items = try scanned.objects("items").filter { $0["family"] as? String == "moduleValues" }
            #expect(items.count == differing.count)
            #expect(items.isEmpty == false)
            for value in differing {
                let item = try #require(items.first { item in
                    item["module"] as? String == value.module && item["value"] as? String == value.name
                })
                let place = "\(value.module).\(value.name)"
                #expect((item["syntax"] as? Double)?.bitPattern == value.syntax?.bitPattern, "\(place)")
                #expect((item["index"] as? Double)?.bitPattern == value.index?.bitPattern, "\(place)")
                let expected = value.explainedBy(open: [])
                let listed = try #require(item["explainedBy"] as? [[String: String]])
                let feeds = listed.map { entry in
                    Self.feed(entry["fromModule"] ?? "", entry["toModule"] ?? "", entry["side"] ?? "")
                }
                #expect(Set(feeds) == expected && feeds.count == expected.count, "\(place)")
                // Every pair item of the fixture has a kind, so only the arithmetic could leave one unclassified.
                #expect((item["kind"] as? String != "unclassified") == value.explained, "\(place)")
                #expect(listed.allSatisfy { Set($0.keys) == CrossCheckShape.explanationKeys }, "\(place)")
            }
        }
    }

    @Test("the keys of the fixture's T1 block, of its summaries, its items and their endpoints are the model's")
    func fixtureKeys() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let scanned = try Scanned(outcome.report)
            #expect(Set(scanned.block.keys) == CrossCheckShape.blockKeys)
            let excluded = try #require(scanned.block["excluded"] as? [String: Any])
            #expect(Set(excluded.keys) == CrossCheckShape.excludedKeys)
            for (name, keys) in [
                ("agreements", CrossCheckShape.agreementKeys), ("counts", CrossCheckShape.countKeys),
                ("countsBySide", CrossCheckShape.sideCountKeys)
            ] {
                #expect(try scanned.objects(name).allSatisfy { Set($0.keys) == keys }, "\(name)")
            }
            let holders = CrossCheckShape.Holders(scanned.facts)
            var extras: Set<String> = []
            for item in try scanned.objects("items") {
                let family = try #require(item["family"] as? String)
                let forms = CrossCheckShape.itemForms(family: family, side: item["side"] as? String)
                #expect(forms.contains(Set(item.keys)), "\(family): \(item.keys.sorted())")
                for endpoint in Self.endpoints(of: item) {
                    let expected = holders.keys(of: try Self.key(of: endpoint), localTo: endpoint["localTo"] as? String)
                    #expect(Set(endpoint.keys) == expected, "\(endpoint)")
                    extras.formUnion(expected.subtracting(CrossCheckShape.endpointKeys))
                }
            }
            #expect(extras == ["localTo", "sharedBy"])
        }
    }

    @Test("a T0 scan's block, not compared, has the same keys, its reason's, and both fixed lists")
    func notComparedKeys() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let scanned = try Scanned(outcome.report)
            #expect(Set(scanned.block.keys) == CrossCheckShape.blockKeys)
            let reason = try #require(scanned.block["notCompared"] as? [String: Any])
            #expect(Set(reason.keys) == CrossCheckShape.notComparedKeys)
            #expect(scanned.block["notProducedInM7b"] as? [String] == CrossCheckShape.notProducedInM7b)
            #expect(scanned.block["noIndexCounterpart"] as? [String] == CrossCheckShape.noIndexCounterpart)
        }
    }
}
