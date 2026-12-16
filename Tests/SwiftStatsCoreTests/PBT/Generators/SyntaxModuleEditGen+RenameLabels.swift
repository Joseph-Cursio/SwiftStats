//
//  SyntaxModuleEditGen+RenameLabels.swift
//  SwiftStatsCoreTests
//
//  The classes a rename falls in (design-v2 §4.2, the R2.6 card): those
//  its branches count as they decide (a slot, a nested slot or a target
//  renamed, the two sub-branches, each refusal and its reason), and those
//  read from the draft and the rename's tables alone, so a thousand draws
//  cost no scan: a path renamed through its parent, a shared name on a
//  type with an extension (and on one whose extension the block shows),
//  nothing renamed, and the cycle classes R2.6's
//  cycle law needs. Identities compare as Swift's `String` does, by
//  canonical equivalence, so a name re-spelled in NFD keeps its type's
//  identity (M7b design §3.6). Cycles are those of the draft's edges
//  (`SyntaxModuleDraft.edgeCycles`, the stored ones; `draftCycles` misses
//  one through a `private` family in its own file), numbered largest
//  first, then by their first member, each member's identity compared as
//  its target's name, then its path, in code point order (M7b design
//  §2.4's numbering), under the old names and under the new: a rename
//  reorders two cycles of one size when the two orders differ.
//

extension SyntaxModuleEditGen {
    /// When a top-level slot is renamed from the pool.
    static let slotRenamed = "a top-level slot renamed"
    /// When a nested slot is renamed from the pool.
    static let nestedRenamed = "a nested slot renamed"
    /// When a target is renamed.
    static let targetRenamed = "a target renamed"
    /// When a renamed target's C99 name differs from its name.
    static let c99Differs = "a renamed target's C99 name differs from its name"
    /// When two nested slots of one target, under different parents, take
    /// one name.
    static let sharedName = "a simple name under two parents"
    /// When a held slot takes a name spelled in NFD.
    static let nfdName = "a name re-spelled in NFD"
    /// When a held slot keeps its name but its path changes, through a
    /// renamed parent.
    static let pathThroughParent = "a path renamed through its parent"
    /// When a type sharing a name with another is extended: it holds a
    /// type declared in an extension of it, or a conformance or member
    /// added by one, or, as a protocol, a body placed in one.
    static let sharedExtended = "a shared name on an extended type"
    /// When a type sharing a name with another holds an extension the
    /// measured block shows (`showsExtension(_:held:edges:)`): the class
    /// where R2.6's planted join of extension facts by last path component
    /// changes the block, so a subset of `sharedExtended`.
    static let sharedShown = "a shared name on a type whose extension the block shows"
    /// When nothing is renamed.
    static let nothingRenamed = "nothing renamed"
    /// When a cycle's member takes another identity.
    static let cycleRenamed = "a renamed type in a cycle"
    /// When the rename reorders two cycles of one size.
    static let cyclesReordered = "two cycles of one size reordered by the rename"
    /// A refused slot rename's prefix, before the reason.
    static let slotRefused = "a slot rename refused: "
    /// A refused target rename's prefix.
    static let targetRefused = "a target rename refused: "
    /// A refused "simple name under two parents" sub-branch's prefix.
    static let sharedRefused = "two parents refused: "
    /// A refused "name re-spelled in NFD" sub-branch's prefix.
    static let nfdRefused = "an NFD name refused: "
    /// Why the two-parents sub-branch can't fire.
    static let noPair = "no two nested types of one target under different parents"
    /// Why the NFD sub-branch can't fire.
    static let noType = "no held type"
    /// Why a target can't take a name: it has it.
    static let ownName = "the name it has"
    /// Why a target can't take a name: another target's, ignoring case.
    static let otherTarget = "another target's name"
    /// Why a slot keeps its name: it is a platform type's (`keepsName(_:)`).
    static let platformNamed = "a slot named like a platform type"
    /// Why a target can't take a name: a held type's.
    static let typeName = "a type's name"

    /// The classes read from `draft` and its rename, from the names
    /// `before` it to the names `after` it.
    static func renameLabels(
        _ draft: SyntaxModuleDraft,
        before: SyntaxModuleNames,
        after: SyntaxModuleNames
    ) -> Set<String> {
        let old = draft.resolved(names: before)
        let new = draft.resolved(names: after)
        let identity = { (held: [Int: SyntaxModuleDraft.Resolved], targets: [String], place: Int) -> [String] in
            held[place].map { [targets[$0.target], $0.path] } ?? []
        }
        let oldIdentity = { identity(old, before.targets, $0) }
        let newIdentity = { identity(new, after.targets, $0) }
        let cycles = draft.edgeCycles
        let sizes = cycles.map(\.count)
        let renamed = { (place: Int) in oldIdentity(place) != newIdentity(place) }
        let throughParent = old.contains { place, type in after.slots[place] == nil && new[place]?.path != type.path }
        let checks: [(Bool, String)] = [
            (throughParent, pathThroughParent),
            (sharedExtended(draft, names: after), sharedExtended),
            (sharedShown(draft, names: after), sharedShown),
            (after.slots.isEmpty && after.targets == SyntaxModuleNames.standard.targets, nothingRenamed),
            (cycles.contains { $0.contains(where: renamed) }, cycleRenamed),
            (Set(sizes).count < sizes.count, SyntaxModuleDraft.sameSizeCycles),
            (reorders(cycles, old: oldIdentity, new: newIdentity), cyclesReordered),
            (ordersApart(new.keys.sorted().map(newIdentity)), orderedApart)
        ]
        return Set(checks.filter(\.0).map(\.1))
    }

    /// Whether two of `cycles` of one size order one way by their first
    /// members' `old` identities and the other way by their `new` ones.
    static func reorders(_ cycles: [Set<Int>], old: (Int) -> [String], new: (Int) -> [String]) -> Bool {
        let first = { (cycle: Set<Int>, identity: (Int) -> [String]) in
            cycle.map(identity).min(by: precedes) ?? []
        }
        return cycles.indices.contains { one in
            cycles.indices.dropFirst(one + 1).contains { other in
                cycles[one].count == cycles[other].count
                    && precedes(first(cycles[one], old), first(cycles[other], old))
                        != precedes(first(cycles[one], new), first(cycles[other], new))
            }
        }
    }

    /// Whether `lhs` comes before `rhs`, part by part in code point order,
    /// a shorter prefix first.
    static func precedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs) { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) }
    }

    /// The renamed slots sharing their new name with another, by place.
    static func sharedPlaces(_ names: SyntaxModuleNames) -> Set<Int> {
        Set(names.slots.filter { entry in names.slots.values.filter { $0 == entry.value }.count > 1 }.keys)
    }

    /// Whether a slot sharing its new name with another is extended
    /// (`isExtended(_:in:held:kept:)`).
    static func sharedExtended(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) -> Bool {
        let held = draft.resolved
        let kept = draft.keptReferences.map(\.reference)
        return sharedPlaces(names).contains { isExtended($0, in: draft, held: held, kept: kept) }
    }

    /// Whether a slot sharing its new name with another holds an
    /// extension the block shows (`showsExtension(_:held:edges:)`).
    static func sharedShown(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) -> Bool {
        let held = draft.resolved
        let edges = draft.edgeReferences.map(\.reference)
        return sharedPlaces(names).contains { showsExtension($0, held: held, edges: edges) }
    }

    /// Whether the slot at `place`, among the held slots `held`, holds an
    /// extension whose contents the measured block shows through the
    /// extension's holder, given the references that give edges, `edges`:
    /// a type declared in an extension of it (its path is read through
    /// the holder's), or an edge-giving extension member or, as a
    /// protocol, an edge-giving body (a function's reference placed in the
    /// extension, credited to the edge from the holder). Round 2's R2.6
    /// calibration found the wider `isExtended` class changes nothing
    /// otherwise: a conformance's or a typealias's reference is the
    /// type's own declaration reference, placed by no extension, and a
    /// body naming its own family or a platform type gives no edge.
    static func showsExtension(
        _ place: Int,
        held: [Int: SyntaxModuleDraft.Resolved],
        edges: [SyntaxModuleDraft.Reference]
    ) -> Bool {
        let isProtocol = held[place]?.kind == .protocolType
        return held.values.contains { $0.parent == place && $0.inExtension }
            || edges.contains { reference in
                reference.source == place
                    && (reference.form == .extensionMember || reference.form == .body && isProtocol)
            }
    }

    /// Whether the slot at `place` of `draft` is extended, among its held
    /// slots `held` and its kept references `kept`: it holds a type
    /// declared in an extension of it, a kept conformance or extension
    /// member, or, as a protocol, a kept body or the `Shadow`'s use as a
    /// body (each placed in an extension of it). A planted join of
    /// extension facts by a type's last path component changes values
    /// only when one of two types sharing a simple name is.
    static func isExtended(
        _ place: Int,
        in draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        kept: [SyntaxModuleDraft.Reference]
    ) -> Bool {
        let isProtocol = held[place]?.kind == .protocolType
        return held.values.contains { $0.parent == place && $0.inExtension }
            || isProtocol && draft.shadowUser == place && draft.shadow.form == .body
            || kept.contains { reference in
                reference.source == place && (reference.form == .conformance || reference.form == .extensionMember
                    || reference.form == .body && isProtocol)
            }
    }
}
