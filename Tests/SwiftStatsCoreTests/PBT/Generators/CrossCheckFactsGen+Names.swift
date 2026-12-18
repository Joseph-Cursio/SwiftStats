//
//  CrossCheckFactsGen+Names.swift
//  SwiftStatsCoreTests
//
//  The types `CrossCheckFactsGen` draws for their names (M7b, design §6.3
//  row 25, §6.7, §9.4), and the edges two of them need: `Ext.Outer`, whose
//  name is `Core.Outer`'s; `Core.Array.Element`, nested in the extension
//  group `Core.Array`; two `Core.Quill`s, one file-scoped and one not, so
//  two keys; and `Core.Écho`, spelled in NFD, with `Core.Fable`: its `E`
//  comes before `F` by code points, and NFC's `É` after it, so the two
//  orders of design §6.7 disagree. The group sometimes names a type through
//  a `typealias` edge while `Element` names it too, and so do `Ext.Outer`
//  and `Core.Outer.Inner`. Neither explains the second edge by rule 25: a
//  group encloses no type, and neither does a type of another target.
//
//  The second pair is synthetic. SwiftCodeMetrics' type edges stay in one
//  module, so no scan gives two such edges into one type; rule 25's test of
//  the target changes a kind only on facts like these. So are two `Quill`s
//  with USRs: Swift takes two such types in one target as a redeclaration,
//  and only a `#if` around one lets a scan read both, of which the index
//  then holds one.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The pool's types drawn for their names. `Core.Écho` comes in NFD
    /// only, so no draw holds one key in two spellings: the examples of
    /// design erratum E14 (`CrossCheckTests.twoSpellingsOfOneKey`) do.
    static let namedTypes = [
        CrossCheckSamples.nominal("Ext", "Outer"),
        CrossCheckSamples.nominal("Core", "Array.Element"),
        CrossCheckSamples.fileScoped("Core", "Quill", file: "Quill.swift"),
        CrossCheckSamples.nominal("Core", "E\u{301}cho"),
        CrossCheckSamples.nominal("Core", "Fable"),
        CrossCheckSamples.nominal("Core", "Quill")
    ]

    /// The extension group `Core.Array`'s place in the pool.
    static let groupPlace = 11
    /// `Ext.Outer`'s place in the pool.
    static let foreignOuterPlace = 18
    /// `Core.Array.Element`'s place in the pool.
    static let elementPlace = 19
    /// The place in the pool of the file-scoped `Core.Quill`.
    static let scopedQuillPlace = 20
    /// The place in the pool of the `Core.Quill` that isn't file-scoped.
    static let plainQuillPlace = 23

    /// Where `Element`'s record is, inside the extension of `Array`.
    static let elementLines = 2...2
    /// Where the records of `namedTypes` are that the file named after the
    /// type's path can't hold, by place in the pool: that file is another
    /// type's, or for `Element` its group's.
    static let namedRecords = [
        foreignOuterPlace: (file: "Outer+Ext.swift", lines: Drawn.typeRecord),
        elementPlace: (file: "Array.swift", lines: elementLines),
        plainQuillPlace: (file: "Quill+Plain.swift", lines: Drawn.typeRecord)
    ]

    /// The group and the type nested in it.
    static let groupAliasSources = (outer: groupPlace, inner: elementPlace)
    /// The type of another target with an enclosing type's name, and the
    /// type that one encloses.
    static let foreignAliasSources = (outer: foreignOuterPlace, inner: aliasSources.inner)
    /// How often the group has a `typealias` edge to a drawn type and
    /// `Element` an edge to the same type.
    static let groupAliasRate: Float = 0.15
    /// How often `Ext.Outer` has a `typealias` edge to a drawn type and
    /// `Core.Outer.Inner` an edge to the same type.
    static let foreignAliasRate: Float = 0.1

    /// The label of an unclassified edge of a type nested in a group into a
    /// type the group's `typealias` edge reaches.
    static let groupAlias = "a nested type in a group under its alias"
    /// The label of an unclassified edge into a type that a `typealias` edge
    /// reaches from another target's type, whose path encloses the source's.
    static let foreignAlias = "an enclosing alias across modules"
    /// The label of an index-only edge between two targets' types of one
    /// outermost name, which rule 7 takes before rule 12.
    static let sharedOutermost = "one outermost name in two modules"
    /// The label of two items of one family, kind and side whose keys first
    /// differ at a part that NFC and code points order differently.
    static let orderedByNFC = "a key decided at a non-ASCII part where NFC and code-point order disagree"
    /// Every label of this file.
    static let nameLabels = [groupAlias, foreignAlias, sharedOutermost, orderedByNFC]

    /// The two pairs' drawn edges.
    static let nameEdges = zip(
        Gen.bool(groupAliasRate),
        Gen<Int>.value(in: drawnTypes.indices),
        Gen.bool(foreignAliasRate),
        Gen<Int>.value(in: drawnTypes.indices)
    )
    .map { grouped, groupTarget, foreign, foreignTarget in
        (grouped ? aliasPair(groupAliasSources, into: groupTarget) : [])
            + (foreign ? aliasPair(foreignAliasSources, into: foreignTarget) : [])
    }

    /// The name labels `facts` reach, given the reference's `items`.
    static func nameLabels(of facts: CrossCheckReference.Facts, items: [CrossCheckReference.Item]) -> Set<String> {
        let unexplained = Set(items.filter { item in
            item.family == .edges && item.side == .syntax && item.kind == .unclassified
        }
        .map(\.key))
        let aliases = facts.syntaxEdges.filter { $0.kinds.contains("typealias") }
        var labels: Set<String> = []
        for edge in facts.syntaxEdges {
            let source = edge.source.key
            let enclosing = aliases.map { ($0.source.key, $0.target.key) }.filter { outer, target in
                target == edge.target.key && source.typePath.hasPrefix(outer.typePath + ".")
            }
            guard enclosing.isEmpty == false, unexplained.contains(source.parts + edge.target.key.parts) else {
                continue
            }
            if enclosing.contains(where: { $0.0.isGroup && $0.0.module == source.module }) {
                labels.insert(groupAlias)
            }
            if enclosing.contains(where: { $0.0.isGroup == false && $0.0.module != source.module }) {
                labels.insert(foreignAlias)
            }
        }
        let listed = Set(items.filter { $0.family == .edges && $0.side == .index }.map(\.key))
        let namesakes = facts.typeEdges.contains { row in
            guard let source = row.source, source.module != row.target.module else {
                return false
            }
            return source.outermost == row.target.outermost && listed.contains(source.parts + row.target.parts)
        }
        if namesakes {
            labels.insert(sharedOutermost)
        }
        if zip(items, items.dropFirst()).contains(where: disagree) {
            labels.insert(orderedByNFC)
        }
        return labels
    }

    /// Whether `first` and `second`, neighbours in code-point order, are
    /// edges or referrers of one kind and side whose keys NFC orders the
    /// other way round, at the first part they differ in.
    private static func disagree(_ first: CrossCheckReference.Item, _ second: CrossCheckReference.Item) -> Bool {
        guard first.family == second.family, first.kind == second.kind, first.side == second.side,
              first.family == .edges || first.family == .referrers,
              let (left, right) = zip(first.key, second.key).first(where: { $0.0 != $0.1 }) else {
            return false
        }
        return NFC.precedes(right, left)
    }
}
