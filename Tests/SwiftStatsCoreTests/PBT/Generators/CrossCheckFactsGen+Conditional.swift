//
//  CrossCheckFactsGen+Conditional.swift
//  SwiftStatsCoreTests
//
//  How many of a drawn syntax edge's references are inside an `#if`
//  (design erratum E15): not counted, none, all, or all but one. It is
//  worked out from what is drawn already, so it needs no draw of its own.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of a syntax-only edge between two types the index has,
    /// which only its references inside an `#if` explain.
    static let conditionalEdge = "an edge only its references inside an `#if` explain"
    /// The label of one with some references inside an `#if`, which stays
    /// unclassified.
    static let partlyConditionalEdge = "an unclassified edge partly inside an `#if`"
    /// The label of one whose references weren't counted.
    static let uncountedEdge = "an unclassified edge whose references inside an `#if` weren't counted"
    /// Every label of this file.
    static let conditionalLabels = [conditionalEdge, partlyConditionalEdge, uncountedEdge]

    /// The references of `draw`'s edge inside an `#if`; nil when they
    /// weren't counted.
    static func conditionalReferences(of draw: EdgeDraw) -> Int? {
        let references = draw.detail.references
        let choices = [nil, 0, references, references - 1]
        return choices[(draw.source + draw.target + references) % choices.count]
    }

    /// The labels of this file that `facts` reach, given the reference's
    /// `items`.
    static func conditionalLabels(of facts: CrossCheckFacts, items: [CrossCheckReference.Item]) -> Set<String> {
        let listed = Dictionary(grouping: items.filter { $0.family == .edges && $0.side == .syntax }, by: \.key)
        let indexed = Set(facts.indexTypes.map { CrossCheckKey($0) })
        var labels: Set<String> = []
        for edge in facts.syntaxEdges {
            let ends = [CrossCheckKey(edge.source), CrossCheckKey(edge.target)]
            guard let item = listed[ends.flatMap { referenceKey($0).parts }]?.first else {
                continue
            }
            if item.kind == .buildConfiguration, ends.allSatisfy(indexed.contains) {
                labels.insert(conditionalEdge)
            }
            if item.kind == .unclassified {
                switch edge.conditionalReferences {
                case nil:
                    labels.insert(uncountedEdge)

                case let count? where count > 0 && count < edge.references:
                    labels.insert(partlyConditionalEdge)

                default:
                    break
                }
            }
        }
        return labels
    }
}
