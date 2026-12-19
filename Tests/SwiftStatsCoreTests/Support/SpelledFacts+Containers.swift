//
//  SpelledFacts+Containers.swift
//  SwiftStatsCoreTests
//
//  Hand-built cross-check facts whose rows spell one container's
//  description in two canonically equal ways (M7b, design §6.2.4, erratum
//  E14): `Core`'s extensions of two types of another package, both named
//  `Écho`, one in NFC and one in NFD. No type of the package owns what such
//  an extension refers to. Free functions are no such case: where two keys
//  are canonically equal, each gets its place added (`KeyCollisions`).
//

@testable import SwiftStatsCore

extension SpelledFacts {
    /// What a row from a container says, but its place.
    private struct ContainerRow {
        /// The container's description.
        let from: String
        /// The referenced type.
        let target: SyntaxTypeIdentity
        /// The row's bits.
        let bits: TypeEdgeMask
    }

    /// The description of `Core`'s extension of an outside `Écho`, in NFC and
    /// in NFD.
    static let echoes = (composed: "type:Core|\(composed)|", decomposed: "type:Core|\(decomposed)|")

    /// Facts with a container's description in two spellings. Their items
    /// name no type but `Alpha` and `Beta`.
    static let containers = [
        Self(testDescription: "a container", facts: twoContainers, keys: [], agreed: (0, 0)),
        Self(testDescription: "a container of two types", facts: containersApart, keys: [], agreed: (0, 0))
    ]

    /// Both extensions refer to `Alpha`: a plain mention by the one in NFC,
    /// read first, and a member use by the other, at an earlier place.
    static var twoContainers: CrossCheckFacts {
        var held = base()
        held.typeEdges = rows([
            ContainerRow(from: echoes.composed, target: others.alpha, bits: [.sameTarget, .typeMention, .sitePlain]),
            ContainerRow(from: echoes.decomposed, target: others.alpha, bits: [.sameTarget, .member])
        ])
        return held
    }

    /// A name whose one scalar, the Angstrom sign, has two more spellings.
    /// Two rows with bit `sameTarget` into `Alpha` spell it with that sign
    /// and with `Å` in NFC. The NFD one, the first of the three, is in a row
    /// into `Alpha` without the bit, and in one into `Beta`.
    static var containersApart: CrossCheckFacts {
        let spelled = { (letter: String) in "type:Core|\(letter)ngstrom|" }
        var held = base()
        held.typeEdges = rows([
            ContainerRow(from: spelled("\u{212B}"), target: others.alpha, bits: [.sameTarget, .member]),
            ContainerRow(from: spelled("\u{C5}"), target: others.alpha, bits: [.sameTarget, .member]),
            ContainerRow(from: spelled("A\u{30A}"), target: others.alpha, bits: [.otherTarget, .member]),
            ContainerRow(from: spelled("A\u{30A}"), target: others.beta, bits: [.sameTarget, .member])
        ])
        return held
    }

    /// A row for each of `given`, on a line of its own in `Free.swift`, the
    /// last one's the first.
    private static func rows(_ given: [ContainerRow]) -> [CrossCheckFacts.TypeEdge] {
        given.enumerated().map { place, row in
            CrossCheckFacts.TypeEdge(
                target: CrossCheckSamples.key(row.target),
                source: nil,
                container: row.from,
                mask: row.bits,
                file: "Free.swift",
                line: given.count - place,
                column: 1
            )
        }
    }
}
