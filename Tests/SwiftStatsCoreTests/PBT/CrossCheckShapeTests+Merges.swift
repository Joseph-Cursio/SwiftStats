//
//  CrossCheckShapeTests+Merges.swift
//  SwiftStatsCoreTests
//
//  What both sides hold under a key that several types share, on
//  hand-built facts (M7b PBT round 2, R2.14): §6.2 counts after the merge,
//  so an edge, a referrer or a cycle stored twice agrees once, in the model
//  and in the cross-check's own block.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckShapeTests {
    /// The functions whose local types share their keys.
    private static let functions = ["Core.first()", "Core.second()"]

    /// The agreements of `facts` by family, in the block's order, after
    /// expecting the model to give the same.
    private static func agreed(_ facts: CrossCheckFacts) -> [String] {
        let block = CrossCheck.make(facts).agreements.map { entry in
            CrossCheckShape.Agreement(family: entry.family.rawValue, count: entry.count)
        }
        #expect(block == CrossCheckShape.agreements(CrossCheckFactsGen.reference(facts)))
        return block.map { "\($0.family) \($0.count)" }
    }

    @Test("two local types under one key with an edge each to one type, and one index row, are one edge and referrer")
    func mergedEdgeAgrees() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let collectors = Self.functions.map { CrossCheckSamples.local("Core", "Collector", in: $0) }
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(collectors[0])
        facts.addSyntax(collectors[1])
        facts.syntaxEdges = collectors.map { CrossCheckSamples.edge($0, ledger) }
        facts.typeEdges = [CrossCheckSamples.row(collectors[0], ledger, mask: CrossCheckSamples.plainMention)]

        #expect(CrossCheck.make(facts).items.isEmpty)
        #expect(Self.agreed(facts) == ["modulePairs 0", "moduleValues 20", "edges 1", "referrers 1", "cycles 0"])
    }

    @Test("two stored cycles with the same keys, and the index cycle of those keys, are one cycle both sides hold")
    func mergedCycleAgrees() {
        var facts = CrossCheckSamples.facts()
        for (number, function) in Self.functions.enumerated() {
            let pair = ["Bolt", "Zed"].map { CrossCheckSamples.local("Core", $0, in: function) }
            pair.forEach { facts.addSyntax($0) }
            facts.syntaxEdges += [CrossCheckSamples.edge(pair[0], pair[1]), CrossCheckSamples.edge(pair[1], pair[0])]
            facts.syntaxCycles.append(pair)
            guard number == 0 else {
                continue
            }
            facts.indexTypes += pair.map { CrossCheckSamples.indexType($0, usr: "s:\($0.typePath)", cycle: 1) }
            facts.typeEdges = [
                CrossCheckSamples.row(pair[0], pair[1], mask: CrossCheckSamples.plainMention),
                CrossCheckSamples.row(pair[1], pair[0], mask: CrossCheckSamples.plainMention)
            ]
        }

        #expect(CrossCheck.make(facts).items.isEmpty)
        #expect(Self.agreed(facts) == ["modulePairs 0", "moduleValues 20", "edges 2", "referrers 2", "cycles 1"])
    }
}
