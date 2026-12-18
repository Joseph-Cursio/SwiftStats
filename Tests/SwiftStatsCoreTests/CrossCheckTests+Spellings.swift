//
//  CrossCheckTests+Spellings.swift
//  SwiftStatsCoreTests
//
//  One key in two spellings (M7b, design §6.2): a known issue.
//

@testable import SwiftStatsCore
import Testing

/// Two types named `Core.Écho`, one spelled in NFC and one in NFD. Swift
/// compiles them as two types, so a scan can hold two USRs, or two syntax
/// types, for them. Swift's `==` takes the two texts as equal, so the
/// cross-check merges them under one key, as design §6.2 merges the facts of
/// types that share one, and writes the key as the first fact it reads spells
/// it. Read in the other order, the same facts give a block equal by `==` but
/// written in other scalars. The design names no spelling for such a key, and
/// which it takes awaits the owner's ruling. Nothing here expects a spelling.
extension CrossCheckTests {
    /// Facts where `Core.Écho`, in NFC and in NFD, names `Core.Alpha`: two
    /// USRs and their rows when `index`, else two syntax types and their
    /// edges.
    static func twinSpellings(index: Bool) -> CrossCheckFacts {
        let alpha = CrossCheckSamples.nominal("Core", "Alpha")
        let twins = ["\u{C9}cho", "E\u{301}cho"].map { CrossCheckSamples.nominal("Core", $0) }
        var facts = CrossCheckSamples.facts()
        facts.addBoth(alpha)
        for (twin, usr) in zip(twins, ["s:nfc", "s:nfd"]) {
            if index {
                facts.indexTypes.append(CrossCheckSamples.indexType(twin, usr: usr, cycle: nil))
                facts.typeEdges.append(CrossCheckSamples.row(twin, alpha, mask: CrossCheckSamples.plainMention))
            } else {
                facts.addSyntax(twin)
                facts.syntaxEdges.append(CrossCheckSamples.edge(twin, alpha))
            }
        }
        return facts
    }

    /// `facts` with its types and edges read backwards.
    static func backwards(_ facts: CrossCheckFacts) -> CrossCheckFacts {
        var moved = facts
        moved.syntaxTypes.reverse()
        moved.syntaxEdges.reverse()
        moved.indexTypes.reverse()
        moved.typeEdges.reverse()
        return moved
    }

    @Test(
        "one key in two spellings is written alike whatever the facts' order (a known issue)",
        arguments: [true, false]
    )
    func twoSpellingsOfOneKey(index: Bool) {
        let facts = Self.twinSpellings(index: index)
        let first = CrossCheck.make(facts)
        let second = CrossCheck.make(Self.backwards(facts))

        #expect(first == second)
        #expect(first.items.isEmpty == false)
        withKnownIssue("the key is spelled as the first fact read spells it") {
            #expect(Array("\(first)".unicodeScalars) == Array("\(second)".unicodeScalars))
        }
    }
}
