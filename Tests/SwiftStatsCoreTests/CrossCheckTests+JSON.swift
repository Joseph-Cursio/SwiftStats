//
//  CrossCheckTests+JSON.swift
//  SwiftStatsCoreTests
//
//  The cross-check's JSON (M7b, design §6.6, §6.7, §9.2 "JSON").
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The `crossCheck` block's JSON (M7b design §6.6, §6.7): exactly its
/// eight keys, `notCompared` and `excluded` written even when null;
/// `counts` an array of every kind M7b can produce, in list order with
/// zeros; `countsBySide` the non-zero tallies in kind, family and side
/// order; the fan-out kinds named in `notProducedInM7b`; the items in
/// family, kind, side and key order, each with its (family, side)'s
/// fields, a missing value written as null (a syntax edge's position, an
/// index edge's or referrer's, a module value's side, an index-only
/// pair's references) and only an endpoint's `localTo` and `sharedBy` and
/// a referrer's other end left out; and the block reading back equal.
extension CrossCheckTests {
    /// Each (family, side)'s item fields on the fixture, where every value
    /// is present.
    static let itemFields: [String: Set<String>] = [
        "modulePairs index": ["edgeKind", "files", "fromModule", "references", "toModule"],
        "modulePairs syntax": [
            "conditionalFacts", "conditions", "exportedFacts", "facts", "files", "fromModule", "toModule"
        ],
        "moduleValues -": ["explainedBy", "index", "module", "syntax", "value"],
        "edges index": ["column", "file", "from", "line", "mask", "rows", "to"],
        "edges syntax": ["aliasOnly", "file", "from", "kinds", "line", "references", "targetClass", "to"],
        "referrers index": ["column", "file", "line", "mask", "to"],
        "referrers syntax": ["from", "to"],
        "cycles index": ["members", "overlapping"],
        "testModules syntax": ["module", "syntaxEdges"]
    ]

    /// Facts with one pair, the index's, to another package's module.
    static func uncountedFacts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Ext", toModule: "Kit", kind: .dependency, references: nil, files: 1)
        ]
        return facts
    }

    /// The JSON object `value` encodes to.
    static func object(_ value: some Encodable) throws -> [String: Any] {
        let data = try ScanReportEncoder.encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("the block holds exactly design §6.6's keys, counts every producible kind and names the fan-out kinds")
    func blockShape() async throws {
        let block = try await Self.fixtureBlock()
        let object = try Self.object(block)
        let counts = try #require(object["counts"] as? [[String: Any]])
        let tallied = Dictionary(grouping: block.items, by: \.kind).mapValues(\.count)

        #expect(Set(object.keys) == [
            "agreements", "counts", "countsBySide", "excluded", "items", "noIndexCounterpart", "notCompared",
            "notProducedInM7b"
        ])
        #expect(object["notCompared"] is NSNull)
        #expect(counts.compactMap { $0["kind"] as? String } == CrossCheckKind.produced.map(\.rawValue))
        #expect(counts.count == 22 && counts.last?["kind"] as? String == "unclassified")
        #expect(counts.allSatisfy { Set($0.keys) == ["count", "kind"] })
        for count in block.counts {
            #expect(count.count == tallied[count.kind] ?? 0)
        }
        #expect(block.counts.contains(CrossCheckCount(kind: .noIndexValue, family: nil, side: nil, count: 0)))
        #expect(object["notProducedInM7b"] as? [String] == [
            "nestedFunctionCall", "localTypeConstructor", "labels", "overloadMerge", "receiverSplit", "callableValue",
            "unindexedSymbol"
        ])
        let counterpart = try #require(object["noIndexCounterpart"] as? [String])
        #expect(counterpart.first == "fanOut" && counterpart.count == 43 && Set(counterpart).count == 43)
        #expect(counterpart.last == "conditions")
    }

    @Test("a block not compared writes excluded as null and its arrays empty, the fixed lists still present")
    func notComparedShape() throws {
        let object = try Self.object(CrossCheckReport.notCompared(.indexAbsent))
        let reason = try #require(object["notCompared"] as? [String: String])

        #expect(reason == ["reason": "needsIndex", "text": "needs index: absent"])
        #expect(object["excluded"] is NSNull)
        for key in ["agreements", "counts", "countsBySide", "items"] {
            #expect((object[key] as? [Any])?.isEmpty == true)
        }
        #expect((object["notProducedInM7b"] as? [String])?.count == 7)
        #expect((object["noIndexCounterpart"] as? [String])?.count == 43)
    }

    @Test("items are in family, kind, side and key order, each with its family and side's fields")
    func itemOrderAndFields() async throws {
        let block = try await Self.fixtureBlock()
        let items = try #require(try Self.object(block)["items"] as? [[String: Any]])
        let ranks = block.items.map { [$0.family.rank, $0.kind.rank, CrossCheckSide.rank($0.side)] }

        #expect(zip(ranks, ranks.dropFirst()).allSatisfy { $0.lexicographicallyPrecedes($1) || $0 == $1 })
        #expect(Set(block.items.map(\.family)) == Set(CrossCheckFamily.listed))
        for item in items {
            let family = try #require(item["family"] as? String)
            let side = item["side"] as? String ?? "-"
            let fields = Set(item.keys).subtracting(["family", "kind", "side"])
            if family == "referrers", side == "index" {
                #expect(fields.subtracting(Self.itemFields["referrers index"] ?? []).count == 1)
                #expect(fields.contains("from") != fields.contains("fromContainer"))
            } else {
                #expect(fields == Self.itemFields["\(family) \(side)"], "\(family) \(side)")
            }
            #expect(item.keys.contains("side"))
        }
        let edges = block.items.filter { $0.family == .edges && $0.kind == .qualifierReference }
        #expect(edges.map { CrossCheckListing($0).key[1] } == ["Archive", "BOMType", "Checkout", "CheckoutTwo"])
    }

    @Test("countsBySide lists only non-zero tallies, in kind, family and side order")
    func countsBySideOrder() async throws {
        let block = try await Self.fixtureBlock()
        let bySide = block.countsBySide
        let ranks = bySide.map { [$0.kind.rank, $0.family?.rank ?? -1, CrossCheckSide.rank($0.side)] }
        let object = try Self.object(block)
        let written = try #require(object["countsBySide"] as? [[String: Any]])

        #expect(bySide.allSatisfy { $0.count >= 1 && $0.family != nil })
        #expect(zip(ranks, ranks.dropFirst()).allSatisfy { $0.lexicographicallyPrecedes($1) })
        #expect(bySide.map(\.count).reduce(0, +) == block.items.count)
        #expect(written.allSatisfy { Set($0.keys) == ["count", "family", "kind", "side"] })
        #expect(written.contains { $0["family"] as? String == "moduleValues" && $0["side"] is NSNull })
    }

    @Test("a syntax edge with no positioned reference writes its file and line as null (§6.6)")
    func positionlessEdge() throws {
        let block = CrossCheck.make(Self.flaggedFacts())
        let items = try #require(try Self.object(block)["items"] as? [[String: Any]])
        let edge = try #require(items.first)

        #expect(edge["family"] as? String == "edges")
        #expect(edge["file"] is NSNull && edge["line"] is NSNull)
        #expect(Set(edge.keys) == [
            "aliasOnly", "family", "file", "from", "kind", "kinds", "line", "references", "side", "targetClass", "to"
        ])
        #expect(edge["targetClass"] as? String == "concrete")
    }

    @Test("an index edge and referrer with no position, and a module value with no side's value, write null")
    func missingValuesAreNull() throws {
        var facts = Self.pairFacts([.edge, .sameTarget, .ownerTarget, .implicit])
        facts.typeEdges = facts.typeEdges.map { row in
            CrossCheckFacts.TypeEdge(
                target: row.target,
                source: row.source,
                container: nil,
                mask: row.mask,
                file: nil,
                line: nil,
                column: nil
            )
        }
        facts.moduleValues["Ext"] = nil
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 1, files: 0)
        ]
        let items = try #require(try Self.object(CrossCheck.make(facts))["items"] as? [[String: Any]])
        let edge = try #require(items.first { $0["family"] as? String == "edges" })
        let referrer = try #require(items.first { $0["family"] as? String == "referrers" })
        let value = try #require(items.first { item in
            item["module"] as? String == "Ext" && item["value"] as? String == "caDirect"
        })

        for item in [edge, referrer] {
            #expect(item["file"] is NSNull && item["line"] is NSNull && item["column"] is NSNull)
        }
        #expect(referrer.keys.contains("from") && referrer.keys.contains("fromContainer") == false)
        #expect(value["syntax"] is NSNull && value["index"] as? Double == 1)
    }

    @Test("an index-only pair to another package's module, whose references M7 doesn't count, writes them as null")
    func uncountedReferences() throws {
        let items = try #require(try Self.object(CrossCheck.make(Self.uncountedFacts()))["items"] as? [[String: Any]])
        let pair = try #require(items.first { $0["family"] as? String == "modulePairs" })

        #expect(Set(pair.keys) == Self.itemFields["modulePairs index"]?.union(["family", "kind", "side"]))
        #expect(pair["references"] is NSNull && pair["files"] as? Int == 1)
    }

    @Test("the block reads back equal from its JSON, compared or not")
    func roundTrip() async throws {
        let blocks = [
            try await Self.fixtureBlock(),
            CrossCheckReport.notCompared(.indexAbsent),
            CrossCheck.make(Self.nestedCycleFacts([.edge, .sameTarget, .ownerTarget, .implicit])),
            CrossCheck.make(Self.importFacts(ceAll: 3)),
            CrossCheck.make(Self.uncountedFacts())
        ]
        for block in blocks {
            let data = try ScanReportEncoder.encode(block)

            #expect(try JSONDecoder().decode(CrossCheckReport.self, from: data) == block)
        }
    }
}
