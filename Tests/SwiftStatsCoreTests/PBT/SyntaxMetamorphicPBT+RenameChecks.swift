//
//  SyntaxMetamorphicPBT+RenameChecks.swift
//  SwiftStatsCoreTests
//
//  The shared check of R2.6, `renamingMapsTheBlock` (M7b PBT round 2,
//  PR 2): the block measured after a rename against the block measured
//  before it, every text mapped by `SyntaxRenameMap` and compared in NFC,
//  positions left out (K15: a type's and an edge's `file` and `line`, an
//  unresolved extension's, a warning's); cycles compared by member sets,
//  each type's `cycle` mapped through their correspondence; and the
//  renamed block's own order: its stored lists and cycle numbers follow
//  M7b design §2.3–§2.5 and §3.6's stated orders under the new names,
//  compared here by this file's own comparators, not the product's.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// The separator of a row's fields: a scalar no name holds.
    static let field = "\u{1F}"

    /// `identity`'s five stored fields after `map`, in NFC, read field by
    /// field on both sides, not through the product's `parts`.
    static func row(_ identity: SyntaxTypeIdentity, map: SyntaxRenameMap?) -> String {
        let parts = map.map { map in
            [
                map.module(identity.module), map.path(identity.typePath), map.file(identity.typeFile),
                identity.kindClass.rawValue, map.localTo(identity.localTo)
            ]
        } ?? fields(identity)
        return parts.map(SyntaxRenameMap.nfc).joined(separator: field)
    }

    /// `names` after `map` (paths), in NFC, sorted by their scalars, so a
    /// list compares as a set of names whatever order each side lists it.
    static func names(_ names: [String], map: SyntaxRenameMap?) -> String {
        names.map { SyntaxRenameMap.nfc(map?.path($0) ?? $0) }.sorted(by: scalarsPrecede).joined(separator: ",")
    }

    /// A type's identity and values after `map`, in NFC: every stored
    /// field but its position (`file`, `line`) and its cycle number.
    static func row(_ type: SyntaxTypeValues, map: SyntaxRenameMap?) -> String {
        let values: [Any?] = [
            type.kind.rawValue, type.isTest, type.nom, type.instanceMembers, type.staticMembers, type.initialisers,
            type.computedProperties, type.subscripts, type.noa, type.caseCount, type.wmcCognitive, type.wmcDecisions,
            type.wmcIsDefaults, type.lcom4, type.lcom4NullReason?.rawValue, type.ceTotal, type.ceConcrete,
            type.ceProtocol, type.ceView, type.ceNamespace, type.ceFamily, type.internalRefs, type.externalNameCount,
            type.platformNameCount, type.caWithinModule, type.hasKnownAttachedMacro
        ]
        let lists = [names(type.unresolvedTypeRefs, map: map), names(type.ambiguousTypeRefs, map: map)]
        return ([row(type.identity, map: map)] + values.map { String(describing: $0) } + lists)
            .joined(separator: field)
    }

    /// An edge's endpoints and values after `map`, in NFC, its first
    /// reference's position left out.
    static func row(_ edge: SyntaxTypeEdge, map: SyntaxRenameMap?) -> String {
        let values: [Any?] = [
            edge.kinds.map(\.rawValue), edge.targetClass?.rawValue, edge.weakOrUnowned, edge.references, edge.aliasOnly
        ]
        return ([row(edge.source, map: map), row(edge.target, map: map)] + values.map { String(describing: $0) })
            .joined(separator: field)
    }

    /// The rows of the module-level lists after `map`, in NFC: import
    /// pairs, unresolved extensions without their positions, and the
    /// builder's warnings' messages, each list in its stored order; and
    /// module values by target, stored in no order (a dictionary), sorted
    /// by their rows' scalars.
    static func moduleLists(_ built: SyntaxCouplingBuilder.Built, map: SyntaxRenameMap?) -> [String: [String]] {
        let module = { (name: String) in SyntaxRenameMap.nfc(map?.module(name) ?? name) }
        let pairs = built.report.moduleEdges.map { edge in
            let counts = [edge.facts, edge.conditionalFacts, edge.exportedFacts, edge.files].map(String.init)
            return ([module(edge.fromModule), module(edge.toModule), "\(edge.conditions)"] + counts)
                .joined(separator: field)
        }
        let values = built.moduleValues.map { name, values in module(name) + field + String(describing: values) }
        let extensions = built.report.unresolvedExtensions.map { unresolved in
            module(unresolved.module) + field + SyntaxRenameMap.nfc(map?.path(unresolved.extendedType)
                ?? unresolved.extendedType)
        }
        let warnings = built.warnings.map { SyntaxRenameMap.nfc(map?.words($0.message) ?? $0.message) }
        return [
            "import pairs": pairs, "module values": values.sorted(by: scalarsPrecede),
            "unresolved extensions": extensions, "warnings": warnings
        ]
    }

    /// The rows of `moduleLists`, each list sorted by its rows' scalars,
    /// so lists compare whatever order each side stores them in.
    static func moduleRows(_ built: SyntaxCouplingBuilder.Built, map: SyntaxRenameMap?) -> [String: [String]] {
        moduleLists(built, map: map).mapValues { $0.sorted(by: scalarsPrecede) }
    }

    /// Whether `lhs`'s scalars come before `rhs`'s.
    static func scalarsPrecede(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
    }

    /// Whether `renamed`, measured after the rename `map` reads, is
    /// `original`, measured before it, with every text mapped, positions
    /// left out and cycles compared by member sets, and follows the stated
    /// orders under its new names; records an issue for each clause that
    /// fails (`renameFailures`).
    static func checkRename(
        _ renamed: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        map: SyntaxRenameMap
    ) -> Bool {
        let failures = renameFailures(renamed, original: original, map: map)
        failures.forEach { Issue.record(Comment(rawValue: $0)) }
        return failures.isEmpty
    }

    /// The clauses of `checkRename`'s law that `renamed` fails against
    /// `original`, each as its issue says it; empty when the law holds.
    static func renameFailures(
        _ renamed: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        map: SyntaxRenameMap
    ) -> [String] {
        let old = original.report
        let new = renamed.report
        var failures: [String] = []
        let compare = { (what: String, mapped: [String], found: [String]) in
            let expected = mapped.sorted(by: scalarsPrecede)
            let actual = found.sorted(by: scalarsPrecede)
            if expected != actual {
                let gone = expected.filter { actual.contains($0) == false }
                let came = actual.filter { expected.contains($0) == false }
                failures.append("renamed: \(what) differ: expected but missing \(gone); found but not expected \(came)")
            }
        }
        compare("the types", old.types.map { row($0, map: map) }, new.types.map { row($0, map: nil) })
        compare("the edges", old.typeEdges.map { row($0, map: map) }, new.typeEdges.map { row($0, map: nil) })
        let (oldLists, newLists) = (moduleRows(original, map: map), moduleRows(renamed, map: nil))
        for (what, mapped) in oldLists.sorted(by: { $0.key < $1.key }) {
            compare("the \(what)", mapped, newLists[what] ?? [])
        }
        return failures + cycleFailures(new, original: old, map: map) + orderFailures(new)
    }

    /// The clauses `new`'s cycles fail: having `old`'s member sets,
    /// mapped, and each mapped type's `cycle` being the number of the new
    /// cycle whose members are its old cycle's; empty when both hold.
    static func cycleFailures(
        _ new: SyntaxCouplingReport,
        original old: SyntaxCouplingReport,
        map: SyntaxRenameMap
    ) -> [String] {
        let members = { (cycle: SyntaxCouplingReport.TypeCycle, map: SyntaxRenameMap?) in
            Set(cycle.members.map { row($0, map: map) })
        }
        var numberOf: [Set<String>: Int] = [:]
        for cycle in new.typeCycles {
            numberOf[members(cycle, nil)] = cycle.number
        }
        let mappedSets = old.typeCycles.map { members($0, map) }
        guard numberOf.count == new.typeCycles.count, Set(mappedSets) == Set(numberOf.keys),
              mappedSets.count == new.typeCycles.count else {
            return [
                """
                renamed: the cycles' member sets are \(new.typeCycles.map { members($0, nil).sorted() }), \
                not the mapped \(mappedSets.map { $0.sorted() })
                """
            ]
        }
        var correspondence: [Int: Int] = [:]
        for (cycle, mapped) in zip(old.typeCycles, mappedSets) {
            correspondence[cycle.number] = numberOf[mapped]
        }
        var cycleOf: [String: Int?] = [:]
        for type in new.types {
            cycleOf[row(type.identity, map: nil)] = type.cycle
        }
        let wrong = old.types.compactMap { type -> String? in
            let expected = type.cycle.flatMap { correspondence[$0] }
            let found = cycleOf[row(type.identity, map: map)].flatMap(\.self)
            return expected == found ? nil : "\(row(type.identity, map: map)): \(String(describing: found)), "
                + "not \(String(describing: expected))"
        }
        guard wrong.isEmpty else {
            return ["renamed: types' cycle numbers don't map through the cycles' member sets: \(wrong)"]
        }
        return []
    }
}
