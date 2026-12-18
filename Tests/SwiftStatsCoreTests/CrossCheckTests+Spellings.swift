//
//  CrossCheckTests+Spellings.swift
//  SwiftStatsCoreTests
//
//  One key in two canonically equal spellings (M7b, design §6.2, erratum
//  E14): the block writes it in the one that comes first in code point order
//  among the facts of both sides that hold it, wherever it writes it and
//  whatever the facts' order.
//

@testable import SwiftStatsCore
import Testing

/// Two types named `Core.Écho`, one spelled in NFC and one in NFD. Swift
/// compiles them as two types, so a scan can hold two USRs for them. Swift's
/// `==` takes the two texts as equal, so the cross-check merges them under
/// one key, as design §6.2 merges the facts of types that share one. Before
/// erratum E14 each item wrote the key as some fact it was made from spelled
/// it. `SpelledFacts` has the facts, with the keys their items must name.
extension CrossCheckTests {
    /// How many other orders of the facts are read.
    private static let orders = 8
    /// The samples of a key in two spellings, and of a container's
    /// description.
    private static let everySample = SpelledFacts.all + SpelledFacts.containers

    /// Every type `block`'s items name, an item's ends or its members and
    /// the cycles beside it.
    private static func endpoints(_ block: CrossCheckReport) -> [CrossCheckEndpoint] {
        block.items.flatMap { item -> [CrossCheckEndpoint] in
            switch item.detail {
            case .indexEdge(let edge):
                [edge.source, edge.target]

            case .syntaxEdge(let edge):
                [edge.source, edge.target]

            case .indexReferrer(let referrer):
                [referrer.source, referrer.target].compactMap(\.self)

            case .syntaxReferrer(let referrer):
                [referrer.source, referrer.target]

            case .cycle(let cycle, _):
                cycle.members + cycle.overlapping.joined()

            case .indexPair, .syntaxPair, .moduleValue, .testModule:
                []
            }
        }
    }

    /// How many `family` members both sides of `block` hold.
    private static func agreed(_ family: CrossCheckFamily, _ block: CrossCheckReport) -> Int? {
        block.agreements.first { $0.family == family }?.count
    }

    @Test("a key held in two spellings is written in the first one in code point order", arguments: SpelledFacts.all)
    func twoSpellingsOfOneKey(sample: SpelledFacts) {
        let block = CrossCheck.make(sample.facts)
        let plain = Set([SpelledFacts.others.alpha, SpelledFacts.others.beta, SpelledFacts.others.gamma].map { type in
            "\(type.module)|\(type.typePath)|"
        })

        #expect(Set(Self.endpoints(block).map(SpelledFacts.written)).subtracting(plain) == sample.keys)
        #expect(Self.agreed(.edges, block) == sample.agreed.edges)
        #expect(Self.agreed(.cycles, block) == sample.agreed.cycles)
    }

    @Test("such a key, or a container, is written alike whatever the facts' order", arguments: everySample)
    func spellingsInAnyOrder(sample: SpelledFacts) {
        let written = Array("\(CrossCheck.make(sample.facts))".unicodeScalars)
        for seed in 0..<Self.orders {
            let moved = CrossCheckFactsGen.shuffled(sample.facts, keys: CrossCheckFactsGen.keys(seed: seed))

            #expect(Array("\(CrossCheck.make(moved))".unicodeScalars) == written)
        }
    }

    @Test("the reference, the set model and the fields model write them alike", arguments: everySample)
    func spellingsInTheReferences(sample: SpelledFacts) {
        let reference = CrossCheckFactsGen.reference(sample.facts)
        let block = CrossCheck.make(sample.facts)

        #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: reference), block))
        #expect(CrossCheckPBT.checkModel(reference, block))
        #expect(CrossCheckShapePBT.checkEmpty(CrossCheckShapePBT.fieldFailures(reference, block)))
    }
}
