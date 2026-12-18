//
//  CrossCheck+Spelling.swift
//  SwiftStatsCore
//
//  How the cross-check spells a key that its facts hold in two spellings
//  (M7b, design §6.2, erratum E14, decided 2026-12-18). Swift compiles
//  `Écho` with one scalar for `É` and `Écho` with an `E` and a combining
//  accent as two types, while `String` takes the two texts as equal, so
//  both types have one key, as two USRs of one spelling have. The block
//  writes such a key in one spelling, the first of its holders' in code
//  point order: the target, the type path and the file compared in turn,
//  the three taken together from one holder. Every fact of either side
//  that names a type by its key is a holder: a syntax type, an end of a
//  stored syntax edge, a member of a syntax cycle, a `typeIndex` row and
//  an end of a `typeEdge` row, whatever the row's mask. A type record and
//  a function record aren't: the cross-check only looks types up by them.
//

extension CrossCheckFacts {
    /// The key of every fact that names a type, on both sides, as that
    /// fact spells it.
    var heldKeys: [CrossCheckKey] {
        syntaxTypes.map(\.key)
            + syntaxEdges.flatMap { [CrossCheckKey($0.source), CrossCheckKey($0.target)] }
            + syntaxCycles.joined().map(CrossCheckKey.init)
            + indexTypes.map(CrossCheckKey.init)
            + typeEdges.flatMap { [$0.source, $0.target].compactMap(\.self) }
    }
}

extension CrossCheck {
    /// Each key `facts` hold, in the spelling the block writes it in.
    static func spellings(_ facts: CrossCheckFacts) -> [CrossCheckKey: CrossCheckKey] {
        var found: [CrossCheckKey: CrossCheckKey] = [:]
        for key in facts.heldKeys {
            if let first = found[key], key.isSpelled(before: first) == false {
                continue
            }
            found[key] = key
        }
        return found
    }
}
