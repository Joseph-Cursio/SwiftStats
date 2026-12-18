//
//  CrossCheckShape+Sides.swift
//  SwiftStatsCoreTests
//
//  What each side of the cross-check has, family by family (M7b PBT round
//  2, R2.14), as sets of merged keys: design §6.2.1's pairs, §6.2.3's
//  edges, §6.2.4's referrers and §6.2.5's cycles. Written from those
//  sections alone (see `CrossCheckShape.swift`). What both sides have is
//  the family's agreements.
//

/// What each side has, per family (§6.2).
extension CrossCheckShape {
    /// The targets that are test targets.
    static func testTargets(_ facts: CrossCheckReference.Facts) -> Set<String> {
        Set(facts.targets.filter(\.isTest).map(\.name))
    }

    /// Every stored syntax pair.
    static func storedPairs(_ facts: CrossCheckReference.Facts) -> Set<Pair> {
        Set(facts.syntaxPairs.map { Pair(source: $0.sourceModule, target: $0.targetModule) })
    }

    /// The syntax pairs compared: the stored ones less self pairs and pairs
    /// to the implicit modules (§6.2.1).
    static func syntaxPairs(_ facts: CrossCheckReference.Facts) -> Set<Pair> {
        storedPairs(facts).filter { $0.source != $0.target && implicitModules.contains($0.target) == false }
    }

    /// The index pairs: the module edges, both kinds (§6.2.1).
    static func indexPairs(_ facts: CrossCheckReference.Facts) -> Set<Pair> {
        Set(facts.moduleEdges.map { Pair(source: $0.sourceModule, target: $0.targetModule) })
    }

    /// The syntax edges whose endpoints are production types, by key
    /// (§6.2.3).
    static func syntaxEdges(_ facts: CrossCheckReference.Facts) -> Set<KeyPair> {
        let tests = testTargets(facts)
        let edges = facts.syntaxEdges.map { KeyPair(source: $0.source.key, target: $0.target.key) }
        return Set(edges.filter { tests.isDisjoint(with: [$0.source.module, $0.target.module]) })
    }

    /// The index edges: the owner rows with bit `edge`, by key (§6.2.3).
    static func indexEdges(_ facts: CrossCheckReference.Facts) -> Set<KeyPair> {
        owners(facts, with: CrossCheckReference.Mask.edge)
    }

    /// The syntax referrers of every production nominal type: the sources
    /// of the edges into it, groups included, by key (§6.2.4). They are
    /// "module-local", so no source is a test type: a test target's edges are
    /// its `testModules` item (§6.2.3), though drawn facts have some
    /// into production types, which no scan gives.
    static func syntaxReferrers(_ facts: CrossCheckReference.Facts) -> Set<KeyPair> {
        syntaxEdges(facts).filter { $0.target.isGroup == false }
    }

    /// The index referrers that are types: the owner rows with bit
    /// `sameTarget`, by key (§6.2.4). A container row names no type, so no
    /// syntax referrer equals it.
    static func indexOwners(_ facts: CrossCheckReference.Facts) -> Set<KeyPair> {
        owners(facts, with: CrossCheckReference.Mask.sameTarget)
    }

    /// The owner rows with `bit` set, by key.
    private static func owners(_ facts: CrossCheckReference.Facts, with bit: Int) -> Set<KeyPair> {
        Set(facts.typeEdges.filter { $0.mask & bit != 0 }.compactMap { row in
            row.source.map { KeyPair(source: $0, target: row.target) }
        })
    }

    /// The syntax cycles' member sets, by key (§6.2.5). A cycle matches
    /// "a cycle with an equal member set on the other side" of its overlap
    /// group. Two equal member sets share a member, so their cycles always
    /// overlap, and the matches are the member sets both sides have, one
    /// agreement each. A cycle with a test type isn't compared: §6.2.5
    /// doesn't say it, but §6.2.3 leaves out every edge such a cycle has,
    /// and §9.1 lists the fixture's as a `testModules` item alone.
    static func syntaxCycles(_ facts: CrossCheckReference.Facts) -> Set<Set<CrossCheckReference.Key>> {
        let tests = testTargets(facts)
        let cycles = facts.syntaxCycles.map { Set($0.map(\.key)) }
        return Set(cycles.filter { $0.contains { tests.contains($0.module) } == false })
    }

    /// The index cycles' member sets: the types of each cycle number, by
    /// key (§6.2.5).
    static func indexCycles(_ facts: CrossCheckReference.Facts) -> Set<Set<CrossCheckReference.Key>> {
        let members = Dictionary(grouping: facts.indexTypes.filter { $0.cycle != nil }, by: \.cycle)
        return Set(members.values.map { Set($0.map(\.key)) })
    }
}
