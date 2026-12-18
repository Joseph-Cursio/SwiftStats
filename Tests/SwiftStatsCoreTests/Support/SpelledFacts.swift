//
//  SpelledFacts.swift
//  SwiftStatsCoreTests
//
//  Hand-built cross-check facts that hold one key in two canonically equal
//  spellings (M7b, design §6.2, erratum E14), each with the keys its items
//  must name, written as E14 says. Where a sample says nothing else, the
//  key is `Core.Écho`, spelled with one scalar for `É` (NFC) or with an `E`
//  and a combining accent (NFD), which comes first in code point order.
//

@testable import SwiftStatsCore
import Testing

/// Facts with a key in two spellings, and what their items must name.
struct SpelledFacts: Sendable, CustomTestStringConvertible {
    /// `É` in one scalar, then `cho`.
    static let composed = "\u{C9}cho"
    /// `E` and a combining accent, then `cho`.
    static let decomposed = "E\u{301}cho"

    /// `Core.Alpha`, `Core.Beta` and `Core.Gamma`, on both sides of every
    /// sample.
    static let others = (
        alpha: CrossCheckSamples.nominal("Core", "Alpha"),
        beta: CrossCheckSamples.nominal("Core", "Beta"),
        gamma: CrossCheckSamples.nominal("Core", "Gamma")
    )

    /// `decomposed`'s key, as `written(_:)` gives it.
    static let decomposedKey = "Core|E\\u{301}cho|"

    /// Every sample.
    static let all = [
        twoHolders(index: true), twoHolders(index: false), twoLocals,
        sides("NFC in the source, NFD in the index", syntax: composed, index: decomposed),
        sides("NFD in the source, NFC in the index", syntax: decomposed, index: composed),
        escaped, syntaxEdgeEnd, rowEnd, outerComponent, typeFile, module, wholeKey, kelvin, angstrom,
        matchedCycle, overlappingCycles, chainedCycles, mergedCycles
    ]

    /// Two functions' local types of the two spellings, each naming `Alpha`
    /// on the syntax side alone: two syntax types a scan can give.
    private static var twoLocals: Self {
        var held = base()
        for (name, function) in [(composed, "Core.first()"), (decomposed, "Core.second()")] {
            let local = CrossCheckSamples.local("Core", name, in: function)
            held.addSyntax(local)
            held.syntaxEdges.append(CrossCheckSamples.edge(local, others.alpha))
        }
        return Self(testDescription: "two local types", facts: held, keys: [decomposedKey], agreed: (0, 0))
    }

    /// An escaped name, whose backticks are part of its key (erratum E12).
    private static var escaped: Self {
        Self(
            testDescription: "an escaped name",
            facts: between(
                CrossCheckSamples.nominal("Core", "`\(composed)`"),
                CrossCheckSamples.nominal("Core", "`\(decomposed)`"),
                in: base()
            ),
            keys: ["Core|`E\\u{301}cho`|"],
            agreed: (1, 0)
        )
    }

    /// Types spelled in NFC on both sides, and a syntax edge whose end alone
    /// is in NFD: the other items write the key as that end does.
    private static var syntaxEdgeEnd: Self {
        let written = CrossCheckSamples.nominal("Core", composed)
        var held = between(written, written, in: base())
        let end = CrossCheckSamples.nominal("Core", decomposed)
        held.syntaxEdges.append(CrossCheckSamples.edge(end, others.gamma))
        return Self(testDescription: "a syntax edge's end", facts: held, keys: [decomposedKey], agreed: (1, 0))
    }

    /// Types spelled in NFC on both sides, and a row whose end alone is in
    /// NFD: it is no edge and no referrer, and it holds the key as any row
    /// does.
    private static var rowEnd: Self {
        let written = CrossCheckSamples.nominal("Core", composed)
        var held = between(written, written, in: base())
        let end = CrossCheckSamples.nominal("Core", decomposed)
        held.typeEdges.append(CrossCheckSamples.row(others.gamma, end, mask: [.otherTarget, .typeMention]))
        return Self(testDescription: "a row's end", facts: held, keys: [decomposedKey], agreed: (1, 0))
    }

    /// `Core.Écho.Inner`, spelled in two ways in its outer component, beside
    /// a `Core.Écho` that both sides spell in NFC: each key has its own
    /// holders.
    private static var outerComponent: Self {
        var held = between(
            CrossCheckSamples.nominal("Core", composed + ".Inner"),
            CrossCheckSamples.nominal("Core", decomposed + ".Inner"),
            in: base()
        )
        let outer = CrossCheckSamples.nominal("Core", composed)
        held.addBoth(outer)
        held.syntaxEdges.append(CrossCheckSamples.edge(outer, others.gamma))
        return Self(
            testDescription: "an outer component",
            facts: held,
            keys: ["Core|E\\u{301}cho.Inner|", "Core|\\u{C9}cho|"],
            agreed: (1, 0)
        )
    }

    /// A file-scoped type whose file has the two spellings.
    private static var typeFile: Self {
        Self(
            testDescription: "the file",
            facts: between(
                CrossCheckSamples.fileScoped("Core", "Tone", file: composed + ".swift"),
                CrossCheckSamples.fileScoped("Core", "Tone", file: decomposed + ".swift"),
                in: base()
            ),
            keys: ["Core|Tone|E\\u{301}cho.swift"],
            agreed: (1, 0)
        )
    }

    /// A type whose target has the two spellings.
    private static var module: Self {
        Self(
            testDescription: "the target",
            facts: between(
                CrossCheckSamples.nominal(composed, "Tone"),
                CrossCheckSamples.nominal(decomposed, "Tone"),
                in: withTarget()
            ),
            keys: ["E\\u{301}cho|Tone|"],
            agreed: (1, 0)
        )
    }

    /// A key each of whose holders has another part in NFD: the first one's
    /// parts are written together, so the type path is in NFC.
    private static var wholeKey: Self {
        Self(
            testDescription: "the target one way and the path the other",
            facts: between(
                CrossCheckSamples.nominal(composed, decomposed),
                CrossCheckSamples.nominal(decomposed, composed),
                in: withTarget()
            ),
            keys: ["E\\u{301}cho|\\u{C9}cho|"],
            agreed: (1, 0)
        )
    }

    /// `K` and the Kelvin sign, which is `K` in both NFC and NFD.
    private static var kelvin: Self {
        Self(
            testDescription: "an ASCII spelling",
            facts: between(
                CrossCheckSamples.nominal("Core", "\u{212A}elvin"),
                CrossCheckSamples.nominal("Core", "Kelvin"),
                in: base()
            ),
            keys: ["Core|Kelvin|"],
            agreed: (1, 0)
        )
    }

    /// `Å` in NFC and the Angstrom sign, with no holder in NFD: no spelling
    /// is written that no fact holds.
    private static var angstrom: Self {
        Self(
            testDescription: "no holder in NFD",
            facts: between(
                CrossCheckSamples.nominal("Core", "\u{212B}ngstrom"),
                CrossCheckSamples.nominal("Core", "\u{C5}ngstrom"),
                in: base()
            ),
            keys: ["Core|\\u{C5}ngstrom|"],
            agreed: (1, 0)
        )
    }

    /// One cycle, in one spelling on each side, and a row into it spelled as
    /// the source's.
    private static var matchedCycle: Self {
        var held = cycled(syntax: [(composed, [others.alpha])], index: [(decomposed, [others.alpha])])
        held.addIndex(others.beta, cycle: nil)
        held.typeEdges.append(CrossCheckSamples.row(
            others.beta,
            CrossCheckSamples.nominal("Core", composed),
            mask: CrossCheckSamples.plainMention
        ))
        return Self(testDescription: "a cycle both sides hold", facts: held, keys: [decomposedKey], agreed: (0, 1))
    }

    /// A cycle on each side that overlaps the other's by `Écho` alone.
    private static var overlappingCycles: Self {
        Self(
            testDescription: "overlapping cycles",
            facts: cycled(
                syntax: [(composed, [others.alpha])],
                index: [(decomposed, [others.beta])]
            ),
            keys: [decomposedKey],
            agreed: (0, 0)
        )
    }

    /// Two cycles of the index, each of another USR of `Écho`, and one of
    /// the syntax side: one overlap group.
    private static var chainedCycles: Self {
        Self(
            testDescription: "one cycle over two",
            facts: cycled(
                syntax: [(composed, [others.alpha])],
                index: [(composed, [others.beta]), (decomposed, [others.gamma])]
            ),
            keys: [decomposedKey],
            agreed: (0, 0)
        )
    }

    /// Two cycles of the syntax side that differ in `Écho`'s spelling alone.
    private static var mergedCycles: Self {
        Self(
            testDescription: "two cycles that are one",
            facts: cycled(
                syntax: [(composed, [others.alpha]), (decomposed, [others.alpha])],
                index: []
            ),
            keys: [decomposedKey],
            agreed: (0, 0)
        )
    }

    /// What the facts are.
    let testDescription: String
    /// The facts.
    let facts: CrossCheckFacts
    /// The keys the items name, `Alpha`, `Beta` and `Gamma` left out, each as
    /// `written(_:)` gives it.
    let keys: Set<String>
    /// How many edges and how many cycles both sides hold.
    let agreed: (edges: Int, cycles: Int)

    /// `endpoint`'s target, type path and file, its other scalars than ASCII
    /// as escapes.
    static func written(_ endpoint: CrossCheckEndpoint) -> String {
        PBTTrace.ascii([endpoint.module, endpoint.typePath, endpoint.typeFile].joined(separator: "|"))
    }
}
