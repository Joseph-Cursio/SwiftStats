//
//  CrossCheckReference+Spelling.swift
//  SwiftStatsCoreTests
//
//  How a key, or a container's description, that the facts hold in several
//  canonically equal spellings is written, from the words of design erratum
//  E14 and none of the product's code. The three models that write them
//  share it: the reference
//  (`CrossCheckReferenceRun`), the set model (`CrossCheckPBT+Model`) and the
//  fields model (`CrossCheckFieldsModelRun`). So a misreading of E14 here
//  passes all three, and the examples in `CrossCheckTests+Spellings` state
//  the spellings by hand.
//

/// The spelling of keys.
extension CrossCheckReference {
    /// Every spelling of every key in `facts`: the syntax types', the stored
    /// syntax edges' ends', the syntax cycles' members', the `typeIndex`
    /// rows' and the `typeEdge` rows' ends' (E14's holders).
    static func holders(_ facts: Facts) -> [Key] {
        let identities = facts.syntaxTypes.map(\.identity) + facts.syntaxEdges.map(\.source)
            + facts.syntaxEdges.map(\.target) + facts.syntaxCycles.flatMap(\.self)
        return identities.map(\.key) + facts.indexTypes.map(\.key) + facts.typeEdges.map(\.target)
            + facts.typeEdges.compactMap(\.source)
    }

    /// Each key of `facts`, by any of its spellings, in the one E14 gives
    /// it: its holders' first, their parts compared in turn by code points.
    static func spellings(_ facts: Facts) -> [Key: Key] {
        Dictionary(holders(facts).map { ($0, $0) }) { first, second in
            let isEarlier = second.parts.lexicographicallyPrecedes(first.parts) { lhs, rhs in
                lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
            }
            return isEarlier ? second : first
        }
    }

    /// The description of the container that `rows`, the ones merged into one
    /// referrer, come from: the first of theirs by code points.
    static func container(of rows: [TypeEdgeRow]) -> String {
        let spelled = rows.compactMap(\.container)
        return spelled.min { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) } ?? ""
    }
}
