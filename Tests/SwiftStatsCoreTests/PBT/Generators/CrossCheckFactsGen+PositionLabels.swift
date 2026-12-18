//
//  CrossCheckFactsGen+PositionLabels.swift
//  SwiftStatsCoreTests
//
//  The labels `CrossCheckFactsGen+Positions`' merges give (M7b, design
//  §6.2.3, §6.2.4, §6.6). Each counts a merge only when an item shows it:
//  an index-only edge, or an index-only referrer, whose rows lie in two
//  files, at two columns of one line, or partly nowhere; and a syntax-only
//  edge merged from two stored ones, whose types share a key, from two
//  places, the first of which is the later one, or from an edge spelled only
//  through a typealias and one that isn't. A merged edge that both sides
//  hold shows in no item, only in the agreements.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The labels of one family's merged rows.
    struct RowLabels {
        /// Rows in two files.
        let files: String
        /// Rows at two columns of one line.
        let line: String
        /// A row with no place beside one that has one.
        let unplaced: String
    }

    /// Who a row's referrer is, by its owner's key or its container.
    private struct Referrer: Hashable {
        /// The referenced type.
        let target: CrossCheckKey
        /// The owner, nil for a container.
        let owner: CrossCheckKey?
        /// The container, nil for an owner.
        let container: String?
    }

    /// The labels of an index-only edge's merged rows.
    static let edgeRowLabels = RowLabels(
        files: "rows of two files merged",
        line: "rows of one line merged",
        unplaced: "an unplaced row merged with a placed one"
    )
    /// The labels of an index-only referrer's merged rows.
    static let referrerRowLabels = RowLabels(
        files: "a referrer's rows of two files merged",
        line: "a referrer's rows of one line merged",
        unplaced: "a referrer's unplaced row merged with a placed one"
    )
    /// The label of a syntax-only edge merged from two stored ones, whose
    /// types differ and share their keys: one item stands for both.
    static let sharedMerge = "a merge under a shared key"
    /// The label of a syntax-only edge merged from two places.
    static let twoPositions = "a merged syntax edge with two positions"
    /// The label of a syntax-only edge whose first stored edge, by its ends,
    /// is on a later line of the file that its earliest place is in.
    static let laterLineFirst = "a merged syntax edge whose first edge is on a later line of one file"
    /// The label of one whose first stored edge is in a later file.
    static let laterFileFirst = "a merged syntax edge whose first edge is in a later file"
    /// The label of an edge merged from two stored ones and from two rows,
    /// which both sides hold.
    static let agreedMerge = "a merged edge both sides hold"
    /// The label of a syntax-only edge merged from one spelled only through
    /// a typealias and one that isn't.
    static let mixedAliases = "a merged syntax edge with mixed `aliasOnly`"
    /// Every label of this file.
    static let positionLabels = [edgeRowLabels, referrerRowLabels].flatMap { [$0.files, $0.line, $0.unplaced] }
        + [sharedMerge, twoPositions, laterLineFirst, laterFileFirst, agreedMerge, mixedAliases]

    /// The position labels `facts` reach, given the reference's `items`.
    static func positionLabels(of facts: CrossCheckFacts, items: [CrossCheckReference.Item]) -> Set<String> {
        let listed = Set(items.map { [$0.family.rawValue, $0.side?.rawValue ?? ""] + $0.key })
        var labels: Set<String> = []
        let edges = Dictionary(grouping: facts.typeEdges.filter { $0.mask.contains(.edge) }, by: referrer)
        for (pair, rows) in edges where rows.count > 1 {
            if let owner = pair.owner, listed.contains(["edges", "index"] + parts(owner) + parts(pair.target)) {
                labels.formUnion(rowLabels(rows.map(Place.init), named: edgeRowLabels))
            }
        }
        let referrers = Dictionary(grouping: facts.typeEdges.filter { $0.mask.contains(.sameTarget) }, by: referrer)
        for (pair, rows) in referrers where rows.count > 1 {
            let source = pair.owner.map(parts) ?? [pair.container ?? ""]
            if listed.contains(["referrers", "index"] + parts(pair.target) + source) {
                labels.formUnion(rowLabels(rows.map(Place.init), named: referrerRowLabels))
            }
        }
        let merges = Dictionary(grouping: facts.syntaxEdges) { edge in
            CrossCheck.EdgeKey(source: CrossCheckKey(edge.source), target: CrossCheckKey(edge.target))
        }
        for (pair, merged) in merges where merged.count > 1 {
            guard listed.contains(["edges", "syntax"] + parts(pair.source) + parts(pair.target)) else {
                let rows = edges[Referrer(target: pair.target, owner: pair.source, container: nil), default: []]
                labels.formUnion(rows.count > 1 ? [agreedMerge] : [])
                continue
            }
            labels.insert(sharedMerge)
            labels.formUnion(firstPlaceLabels(merged))
            if Set(merged.map(Place.init).filter { $0.file != nil }).count > 1 {
                labels.insert(twoPositions)
            }
            if Set(merged.map(\.aliasOnly)).count > 1 {
                labels.insert(mixedAliases)
            }
        }
        return labels
    }

    /// Which place decides where the edge merged from `merged` is, when it
    /// isn't the one of the first of them: an earlier line of its file, or an
    /// earlier file.
    private static func firstPlaceLabels(_ merged: [CrossCheckFacts.SyntaxEdge]) -> Set<String> {
        let ordered = merged.sorted { first, second in
            let ends = [first, second].map { [$0.source.localTo, $0.target.localTo] }
            return ends[0].lexicographicallyPrecedes(ends[1], by: CodePointOrder.precedes)
        }
        guard let file = ordered[0].file, let line = ordered[0].line else {
            return []
        }
        let others = ordered.dropFirst().map(Place.init)
        let files = others.compactMap(\.file)
        if files.contains(where: { CodePointOrder.precedes($0, file) }) {
            return [laterFileFirst]
        }
        return others.contains { $0.file == file && ($0.line ?? line) < line } ? [laterLineFirst] : []
    }

    /// `key`'s parts, as the reference's items spell them.
    private static func parts(_ key: CrossCheckKey) -> [String] {
        referenceKey(key).parts
    }

    /// `row`'s referrer.
    private static func referrer(_ row: CrossCheckFacts.TypeEdge) -> Referrer {
        Referrer(target: row.target, owner: row.source, container: row.container)
    }

    /// Which of `labels` the rows at `places` reach.
    private static func rowLabels(_ places: [Place], named labels: RowLabels) -> Set<String> {
        let placed = Set(places.filter { $0.file != nil })
        var found: Set<String> = []
        if Set(placed.map(\.file)).count > 1 {
            found.insert(labels.files)
        }
        let lines = Set(placed.map { Place(file: $0.file, line: $0.line, column: nil) })
        if lines.count < placed.count {
            found.insert(labels.line)
        }
        if placed.isEmpty == false, places.contains(where: { $0.file == nil }) {
            found.insert(labels.unplaced)
        }
        return found
    }
}
