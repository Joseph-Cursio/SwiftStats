//
//  SpelledFacts+Builders.swift
//  SwiftStatsCoreTests
//
//  The facts `SpelledFacts`' samples are made of (M7b, design §6.2, erratum
//  E14): one key in a spelling for each side, in edges, rows or cycles.
//

@testable import SwiftStatsCore

/// The facts the samples are made of.
extension SpelledFacts {
    /// Facts with the three others on both sides and nothing else.
    static func base() -> CrossCheckFacts {
        var held = CrossCheckSamples.facts()
        for type in [others.alpha, others.beta, others.gamma] {
            held.addBoth(type)
        }
        return held
    }

    /// Two USRs or two syntax types of the two spellings, each naming
    /// `Alpha` on its side alone. The two syntax types are synthetic:
    /// SwiftCodeMetrics compares names as `String`s, so a scan gives one.
    static func twoHolders(index: Bool) -> Self {
        var held = base()
        for name in [composed, decomposed] {
            let twin = CrossCheckSamples.nominal("Core", name)
            if index {
                held.addIndex(twin, cycle: nil)
                held.typeEdges.append(CrossCheckSamples.row(twin, others.alpha, mask: CrossCheckSamples.plainMention))
            } else {
                held.addSyntax(twin)
                held.syntaxEdges.append(CrossCheckSamples.edge(twin, others.alpha))
            }
        }
        return Self(
            testDescription: index ? "two USRs" : "two syntax types",
            facts: held,
            keys: [decomposedKey],
            agreed: (0, 0)
        )
    }

    /// `syntax` on the syntax side, `index` the same key on the index side:
    /// `Alpha` names it on both sides, it names `Beta` on the syntax side
    /// alone, and `Beta` and a free function name it in the index alone.
    static func between(
        _ syntax: SyntaxTypeIdentity,
        _ index: SyntaxTypeIdentity,
        in facts: CrossCheckFacts
    ) -> CrossCheckFacts {
        var held = facts
        let mention = CrossCheckSamples.plainMention
        held.addSyntax(syntax)
        held.addIndex(index, cycle: nil)
        held.syntaxEdges += [CrossCheckSamples.edge(others.alpha, syntax), CrossCheckSamples.edge(syntax, others.beta)]
        held.typeEdges += [
            CrossCheckSamples.row(others.alpha, index, mask: mention),
            CrossCheckSamples.row(others.beta, index, mask: mention),
            CrossCheckSamples.containerRow("Core.free()", index, mask: mention.subtracting(.edge))
        ]
        return held
    }

    /// One spelling on each side.
    static func sides(_ description: String, syntax: String, index: String) -> Self {
        Self(
            testDescription: description,
            facts: between(
                CrossCheckSamples.nominal("Core", syntax),
                CrossCheckSamples.nominal("Core", index),
                in: base()
            ),
            keys: [decomposedKey],
            agreed: (1, 0)
        )
    }

    /// Facts with a target named `composed` too.
    static func withTarget() -> CrossCheckFacts {
        var held = base()
        held.targets.append(CrossCheckFacts.Target(name: composed, isTest: false, isPlugin: false))
        held.moduleValues[composed] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0)
        return held
    }

    /// Facts whose syntax cycles are `syntax` and whose index cycles are
    /// `index`, each by its members other than `Écho`, which each has in the
    /// spelling beside them. A type has a USR and a syntax type for each
    /// spelling its side's cycles hold it in, and the cycles no edges.
    static func cycled(
        syntax: [(spelling: String, members: [SyntaxTypeIdentity])],
        index: [(spelling: String, members: [SyntaxTypeIdentity])]
    ) -> CrossCheckFacts {
        var held = CrossCheckSamples.facts()
        for spelling in Set(syntax.map(\.spelling)) {
            held.addSyntax(CrossCheckSamples.nominal("Core", spelling))
        }
        for type in [others.alpha, others.beta, others.gamma] {
            held.addSyntax(type)
        }
        held.syntaxCycles = syntax.map { [CrossCheckSamples.nominal("Core", $0.spelling)] + $0.members }
        for (number, cycle) in index.enumerated() {
            for member in [CrossCheckSamples.nominal("Core", cycle.spelling)] + cycle.members {
                held.addIndex(member, cycle: number + 1)
            }
        }
        return held
    }
}
