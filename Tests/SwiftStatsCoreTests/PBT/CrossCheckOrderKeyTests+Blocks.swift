//
//  CrossCheckOrderKeyTests+Blocks.swift
//  SwiftStatsCoreTests
//
//  Two blocks of the cross-check whose cycles only one part of their order
//  decides (M7b, design §6.7; PBT round 2, R2.11), which drawn facts seldom
//  give: a larger cycle whose first member comes first, and a cycle whose
//  members NFC and code points order differently.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckOrderKeyTests {
    /// Facts with an index cycle through each of `rings`' types of `Core`,
    /// in order, the syntax side holding the types and no edge.
    private static func ringFacts(_ rings: [[String]]) -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        for (number, ring) in rings.enumerated() {
            let types = ring.map { CrossCheckSamples.nominal("Core", $0) }
            for (type, next) in zip(types, types.dropFirst() + types.prefix(1)) {
                facts.addSyntax(type)
                facts.indexTypes.append(
                    CrossCheckSamples.indexType(type, usr: "s:\(type.typePath)", cycle: number + 1)
                )
                facts.typeEdges.append(CrossCheckSamples.row(type, next, mask: CrossCheckSamples.plainMention))
            }
        }
        return facts
    }

    /// The members' paths of each cycle `facts` give, in the block's order,
    /// after expecting the block's items, and each cycle's members, in the
    /// model's order.
    private static func cyclePaths(_ facts: CrossCheckFacts) -> [[String]] {
        let items = CrossCheck.make(facts).items
        let keys = items.map(CrossCheckOrderKey.init)
        #expect(zip(keys, keys.dropFirst()).allSatisfy { $0 < $1 })
        return items.compactMap { item in
            guard case .cycle(let cycle, _) = item.detail else {
                return nil
            }
            let members = cycle.members.map(CrossCheckOrderKey.init(endpoint:))
            #expect(zip(members, members.dropFirst()).allSatisfy { $0 < $1 })
            return cycle.members.map(\.typePath)
        }
    }

    @Test("a block lists a cycle of three before one of two whose first member comes later")
    func largerCycleFirst() {
        let paths = Self.cyclePaths(Self.ringFacts([["Dog", "Eel"], ["Cat", "Ant", "Bee"]]))

        #expect(paths == [["Ant", "Bee", "Cat"], ["Dog", "Eel"]])
    }

    @Test("a block lists a cycle's members by their NFC, where their scalars have another order")
    func membersInNFC() {
        let echo = "E\u{301}cho"
        let paths = Self.cyclePaths(Self.ringFacts([[echo, "Fable"]]))

        #expect(CodePointOrder.precedes(echo, "Fable"))
        #expect(paths == [["Fable", echo]])
    }
}
