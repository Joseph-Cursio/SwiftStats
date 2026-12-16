//
//  SyntaxMetamorphicPBT+RenameOrder.swift
//  SwiftStatsCoreTests
//
//  The order clause of R2.6's check (`checkRename`): a measured block's
//  stored lists and cycle numbers follow the orders M7b design states, as
//  the block spells its names, by this file's own comparators. Types in
//  identity order, their parts (target, path, file, kind class,
//  `localTo`) compared one by one in code point order (§3.6, §2.3); edges
//  by their source's place in that order, then their target's (§2.4);
//  cycles numbered from 1, largest first, then by first member, their
//  members in identity order, each type's `cycle` its cycle's number
//  (§2.4); import pairs by importing target, then imported module, and
//  unresolved extensions by target, file, line and extended type, texts in
//  NFC order with code point order breaking ties (§2.5, the design's "two
//  orders"); and each type's unresolved and ambiguous names in NFC order
//  (§2.3).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `identity`'s five stored fields as M7b design §3.6 lists them
    /// (target, path, file, kind class, `localTo`), read here rather than
    /// through the product's `parts`.
    static func fields(_ identity: SyntaxTypeIdentity) -> [String] {
        [identity.module, identity.typePath, identity.typeFile, identity.kindClass.rawValue, identity.localTo]
    }

    /// Whether `lhs`'s parts come before `rhs`'s, part by part in code
    /// point order, a shorter prefix first.
    static func identityPrecedes(_ lhs: SyntaxTypeIdentity, _ rhs: SyntaxTypeIdentity) -> Bool {
        fields(lhs).lexicographicallyPrecedes(fields(rhs), by: scalarsPrecede)
    }

    /// Whether `lhs` comes before `rhs` in NFC order, code point order
    /// breaking a tie between two spellings of one NFC.
    static func nfcPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        let (left, right) = (SyntaxRenameMap.nfc(lhs), SyntaxRenameMap.nfc(rhs))
        return scalarsPrecede(left, right) || left.unicodeScalars.elementsEqual(right.unicodeScalars)
            && scalarsPrecede(lhs, rhs)
    }

    /// Whether every element of `list` comes before the next by
    /// `precedes`, strictly or, when `strict` is false, not after it.
    static func isOrdered<Element>(
        _ list: [Element],
        strict: Bool,
        by precedes: (Element, Element) -> Bool
    ) -> Bool {
        zip(list, list.dropFirst()).allSatisfy { lhs, rhs in
            strict ? precedes(lhs, rhs) : precedes(rhs, lhs) == false
        }
    }

    /// The clauses of the stated orders `block` fails, one for each list
    /// that doesn't follow its order; empty when all hold.
    static func orderFailures(_ block: SyntaxCouplingReport) -> [String] {
        let types = block.types.map(\.identity)
        let place = Dictionary(types.enumerated().map { (row($0.element, map: nil), $0.offset) }) { first, _ in first }
        let edgePlaces = block.typeEdges.map { edge in
            [place[row(edge.source, map: nil)] ?? -1, place[row(edge.target, map: nil)] ?? -1]
        }
        let pairPrecedes = { (lhs: SyntaxModuleEdge, rhs: SyntaxModuleEdge) in
            [lhs.fromModule, lhs.toModule].lexicographicallyPrecedes([rhs.fromModule, rhs.toModule], by: nfcPrecedes)
        }
        let extensionPrecedes = { (lhs: SyntaxUnresolvedExtension, rhs: SyntaxUnresolvedExtension) in
            if lhs.module != rhs.module || lhs.file != rhs.file {
                return [lhs.module, lhs.file].lexicographicallyPrecedes([rhs.module, rhs.file], by: nfcPrecedes)
            }
            return lhs.line != rhs.line ? lhs.line < rhs.line : nfcPrecedes(lhs.extendedType, rhs.extendedType)
        }
        let namesOrdered = block.types.allSatisfy { type in
            isOrdered(type.unresolvedTypeRefs, strict: false, by: nfcPrecedes)
                && isOrdered(type.ambiguousTypeRefs, strict: false, by: nfcPrecedes)
        }
        let edgesOrdered = edgePlaces.allSatisfy { $0.contains(-1) == false }
            && isOrdered(edgePlaces, strict: true) { $0.lexicographicallyPrecedes($1) }
        let extensionsOrdered = isOrdered(block.unresolvedExtensions, strict: false, by: extensionPrecedes)
        let clauses = [
            (isOrdered(types, strict: true, by: identityPrecedes), "the types aren't in identity order: \(types)"),
            (edgesOrdered, "the edges aren't by their endpoints' places: \(edgePlaces)"),
            (isOrdered(block.moduleEdges, strict: true, by: pairPrecedes), "the import pairs aren't in NFC order"),
            (extensionsOrdered, "the unresolved extensions aren't in order"),
            (namesOrdered, "a type's unresolved or ambiguous names aren't in NFC order")
        ]
        return clauses.filter { $0.0 == false }.map { "renamed: \($0.1)" } + cycleOrderFailures(block)
    }

    /// The clause `block`'s cycles fail, unless they are numbered from 1,
    /// largest first, then by first member, their members in identity
    /// order, and each type's `cycle` is the number of the cycle holding
    /// it; empty when they are.
    static func cycleOrderFailures(_ block: SyntaxCouplingReport) -> [String] {
        let cycles = block.typeCycles
        let cyclePrecedes = { (lhs: SyntaxCouplingReport.TypeCycle, rhs: SyntaxCouplingReport.TypeCycle) in
            guard lhs.members.count == rhs.members.count else {
                return lhs.members.count > rhs.members.count
            }
            guard let left = lhs.members.first, let right = rhs.members.first else {
                return false
            }
            return identityPrecedes(left, right)
        }
        var numberOf: [String: Int] = [:]
        for cycle in cycles {
            for member in cycle.members {
                numberOf[row(member, map: nil)] = cycle.number
            }
        }
        let numbered = cycles.map(\.number) == Array(1..<(cycles.count + 1))
        let membersOrdered = cycles.allSatisfy { isOrdered($0.members, strict: true, by: identityPrecedes) }
        let typesNumbered = block.types.allSatisfy { $0.cycle == numberOf[row($0.identity, map: nil)] }
        guard numbered, membersOrdered, isOrdered(cycles, strict: true, by: cyclePrecedes), typesNumbered else {
            let shown = cycles.map { "\($0.number): \($0.members.map(\.typePath))" }
            return [
                """
                renamed: the cycles \(shown) aren't numbered largest first, then by first member, members in \
                identity order, each type's cycle its number
                """
            ]
        }
        return []
    }
}
