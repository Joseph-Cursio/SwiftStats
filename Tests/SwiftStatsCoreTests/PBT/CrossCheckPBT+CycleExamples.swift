//
//  CrossCheckPBT+CycleExamples.swift
//  SwiftStatsCoreTests
//
//  Hand-built examples of the reference comparison for a cycle's kind (M7b,
//  design §6.3, §6.3.1) that drawn facts hold too seldom, or never: a cycle
//  explained only by a member of another cycle of its overlap group; a
//  syntax cycle across modules, which rule 6 leaves to the index's; and a
//  cycle through an extension group, which has no counterpart and no rule.
//  The last two are no scan's facts: SwiftCodeMetrics keeps a type edge in
//  one module and never gives it a group as its target.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// A plain mention of a type of another target.
    private static let crossingMention: TypeEdgeMask = [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain]

    /// Facts where `Ant` and `Bee` name each other and `Bee` names `Pine`,
    /// which names `Ant`, all on both sides. Two functions each have a local
    /// `Pine`, one key, and one names `Ant` where `Bee` names the other: the
    /// index closes a cycle through the key, the syntax side only
    /// `Ant ↔ Bee`.
    static func sharedOutsideFacts() -> CrossCheckFacts {
        let (ant, bee) = (CrossCheckSamples.nominal("Core", "Ant"), CrossCheckSamples.nominal("Core", "Bee"))
        let pines = ["Core.first()", "Core.second()"].map { CrossCheckSamples.local("Core", "Pine", in: $0) }
        var facts = CrossCheckSamples.facts()
        for type in [ant, bee] + pines {
            facts.addSyntax(type)
        }
        for type in [ant, bee, pines[0]] {
            facts.addIndex(type, cycle: 1)
        }
        for (source, target) in [(ant, bee), (bee, ant), (bee, pines[0]), (pines[1], ant)] {
            facts.addBothEdge(source, target)
        }
        facts.syntaxCycles = [[ant, bee]]
        return facts
    }

    /// Facts where `Core.Ant` and `Ext.Cat` name each other on both sides,
    /// and `Cat` and `Core.Dog` only in the index, whose cycle has all
    /// three.
    static func crossingSyntaxFacts() -> CrossCheckFacts {
        let (ant, dog) = (CrossCheckSamples.nominal("Core", "Ant"), CrossCheckSamples.nominal("Core", "Dog"))
        let cat = CrossCheckSamples.nominal("Ext", "Cat")
        var facts = CrossCheckSamples.facts()
        for type in [ant, cat, dog] {
            facts.addSyntax(type)
            facts.addIndex(type, cycle: 1)
        }
        facts.addBothEdge(ant, cat)
        facts.addBothEdge(cat, ant)
        facts.typeEdges += [(cat, dog), (dog, cat)].map { CrossCheckSamples.row($0, $1, mask: crossingMention) }
        facts.syntaxCycles = [[ant, cat]]
        return facts
    }

    /// Facts whose only cycle is the syntax side's, of `Bee` and the
    /// extension group `Array`, its edges each of a listed kind.
    static func groupCycleFacts() -> CrossCheckFacts {
        let (bee, group) = (CrossCheckSamples.nominal("Core", "Bee"), CrossCheckSamples.group("Core", "Array"))
        var facts = CrossCheckSamples.facts()
        facts.addBoth(bee)
        facts.addSyntax(group)
        facts.syntaxEdges = [
            CrossCheckSamples.edge(group, bee),
            CrossCheckSamples.edge(bee, group, kinds: ["typealias"], aliasOnly: false)
        ]
        facts.syntaxCycles = [[bee, group]]
        return facts
    }

    /// Expects the block of `facts` to have the cycle items `cycles`, the
    /// reference's items and kinds, and no change when the facts are
    /// shuffled.
    private static func expectReference(
        _ facts: CrossCheckFacts,
        cycles: [String],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
        let keys = Array(0..<CrossCheckFactsGen.shuffleKeys).reversed().map(\.self)
        let block = CrossCheck.make(facts)
        let shuffled = CrossCheck.make(CrossCheckFactsGen.shuffled(facts, keys: keys))

        #expect(CrossCheckTests.cycles(facts) == cycles, sourceLocation: sourceLocation)
        #expect(checkReference(items, block), sourceLocation: sourceLocation)
        #expect(checkShuffle(block, shuffled), sourceLocation: sourceLocation)
    }

    @Test("a cycle whose own members and edges agree is identityShared by a member of the larger cycle it lies in")
    func cycleClassedByAnothersMember() {
        Self.expectReference(Self.sharedOutsideFacts(), cycles: [
            #"index identityShared Ant,Bee,Pine overlapping ["Ant,Bee"]"#,
            #"syntax identityShared Ant,Bee overlapping ["Ant,Bee,Pine"]"#
        ])
    }

    @Test("of two cycles across modules the index's is crossModuleCycle, and the syntax side's takes its edges' kind")
    func syntaxCycleAcrossModules() {
        Self.expectReference(Self.crossingSyntaxFacts(), cycles: [
            #"index crossModuleCycle Ant,Dog,Cat overlapping ["Ant,Cat"]"#,
            #"syntax crossModule Ant,Cat overlapping ["Ant,Dog,Cat"]"#
        ])
    }

    @Test("a cycle through an extension group, which no rule explains, is unclassified though its edges are classed")
    func groupCycleUnclassified() {
        let facts = Self.groupCycleFacts()
        let edges = CrossCheck.make(facts).items.filter { $0.family == .edges }.map(\.kind)

        #expect(edges == [.extensionPlacement, .typealiasExpansion])
        Self.expectReference(facts, cycles: ["syntax unclassified Array,Bee overlapping []"])
    }
}
