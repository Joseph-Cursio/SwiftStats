//
//  CrossCheckTests+Containers.swift
//  SwiftStatsCoreTests
//
//  A container's description in two canonically equal spellings (M7b,
//  design §6.2.4, erratum E14): the rows that spell it are one referrer, and
//  its item writes it in the one that comes first in code point order among
//  those rows, whatever their order.
//

@testable import SwiftStatsCore
import Testing

/// Two extensions of another package's types, both named `Écho`, one
/// spelled in NFC and one in NFD. `String`'s `==` takes their descriptions
/// as equal. Before erratum E14 covered them, the item wrote the one read
/// first.
extension CrossCheckTests {
    /// The index-only referrers of `facts`' block.
    private static func referrers(_ facts: CrossCheckFacts) -> [CrossCheckIndexReferrer] {
        CrossCheck.make(facts).items.compactMap { item in
            guard case .indexReferrer(let referrer) = item.detail else {
                return nil
            }
            return referrer
        }
    }

    /// `facts` as they are, and with their rows the other way round.
    private static func bothOrders(_ facts: CrossCheckFacts) -> [CrossCheckFacts] {
        var turned = facts
        turned.typeEdges.reverse()
        return [facts, turned]
    }

    @Test("two rows that spell one container in two ways are one referrer, in the first spelling by code points")
    func twoSpellingsOfOneContainer() throws {
        for facts in Self.bothOrders(SpelledFacts.twoContainers) {
            let referrers = Self.referrers(facts)
            let referrer = try #require(referrers.first)
            let written = try #require(referrer.fromContainer)

            #expect(referrers.count == 1 && referrer.target.typePath == "Alpha" && referrer.source == nil)
            #expect(Array(written.unicodeScalars) == Array(SpelledFacts.echoes.decomposed.unicodeScalars))
            #expect(Set(referrer.mask) == ["sameTarget", "typeMention", "member", "sitePlain"])
            #expect(referrer.file == "Free.swift" && referrer.line == 1 && referrer.column == 1)
        }
    }

    @Test("only the rows merged into a referrer spell its container: not another type's, nor one in no referrer")
    func spellingsOfTheMergedRows() {
        for facts in Self.bothOrders(SpelledFacts.containersApart) {
            let written = Self.referrers(facts).map { referrer in
                PBTTrace.ascii("\(referrer.target.typePath) \(referrer.fromContainer ?? "")")
            }

            #expect(written == [
                #"Alpha type:Core|\u{C5}ngstrom|"#, #"Beta type:Core|A\u{30A}ngstrom|"#
            ])
        }
    }
}
