//
//  CrossCheckFactsGen+LocalLabels.swift
//  SwiftStatsCoreTests
//
//  The labels rule 13's cases give (M7b, design §9.4; step 11, its review
//  and the audit): rule 13's syntax-side twin; each of the local types
//  that reach rule 13's owner steps with an item rule 13 classes, through
//  its owner's index edge or its own twin, counted only when the step the
//  label names is the one that gave the owner (the audit's finding 3); a
//  local placement that rule 11 takes first; and `Scratch`'s free function
//  pair, where `Alpha`'s index-only edge takes a kind after rule 13's, so
//  rule 13 could have taken it and must not.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of each local type that reaches one of rule 13's owner
    /// steps, by its place in the pool.
    static let ownerLabels = [
        nestPlace: "a nested function's local placement",
        leafPlace: "a local method's local placement",
        tuckedPlace: "a file-scoped owner's local placement",
        seedPlace: "an initial value's local placement",
        sparkPlace: "an extension's initial value's local placement"
    ]

    /// The owner step (`CrossCheckReferenceRun.ownerStep(ofLocal:)`) each
    /// label of `ownerLabels` stands for: the label counts only when that
    /// step gave the owner.
    static let ownerSteps: [Int: CrossCheckReferenceRun.OwnerStep] = [
        nestPlace: .parentChain,
        leafPlace: .enclosingType,
        tuckedPlace: .record,
        seedPlace: .enclosingType,
        sparkPlace: .extendedType
    ]

    /// The local labels `drawn` reaches, given the reference's `items`.
    static func localLabels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        var labels: Set<String> = []
        let edgeItems = Dictionary(items.filter { $0.family == .edges }.map { item in
            ([item.side?.rawValue ?? ""] + item.key, item.kind)
        }) { first, _ in first }
        if items.contains(where: { $0.kind == .localTypePlacement && $0.family == .edges && $0.side == .syntax }) {
            labels.insert("a local twin")
        }
        let run = CrossCheckReferenceRun(facts: drawn.reference)
        let owners = run.localOwners()
        let placements = run.edgeSets().localPairs
        let underRuleEleven = placements.contains { pair in
            edgeItems[["index"] + pair.source.parts + pair.target.parts] == .extensionPlacement
        }
        if underRuleEleven {
            labels.insert("a local placement under extensionPlacement")
        }
        for (place, label) in ownerLabels {
            let local = referenceIdentity(pool[place], in: CrossCheckFacts())
            let steps = drawn.reference.syntaxTypes.filter { $0.identity == local }.map { holder in
                run.ownerStep(ofLocal: holder)?.step
            }
            guard let owner = owners[local].flatMap(\.self), steps.allSatisfy({ $0 == ownerSteps[place] }) else {
                continue
            }
            let reached = drawn.reference.syntaxEdges.filter { $0.source == local }.contains { edge in
                edgeItems[["index"] + owner.parts + edge.target.key.parts] == .localTypePlacement
                    || edgeItems[["syntax"] + local.key.parts + edge.target.key.parts] == .localTypePlacement
            }
            if reached {
                labels.insert(label)
            }
        }
        if hasFreeLocalPair(drawn.reference, edgeItems: edgeItems) {
            labels.insert("a free function's local pair")
        }
        return labels
    }

    /// Whether `Scratch`, local to a free function, has a syntax edge to a
    /// type T while `Alpha` → T is an index-only edge whose kind, in
    /// `edgeItems`, comes after `localTypePlacement` in list order: rule 13
    /// could have explained it, and must not, since a free function
    /// belongs to no type.
    static func hasFreeLocalPair(
        _ facts: CrossCheckReference.Facts,
        edgeItems: [[String]: CrossCheckReference.Kind]
    ) -> Bool {
        let scratch = referenceIdentity(pool[scratchPair.local], in: CrossCheckFacts())
        let alpha = referenceKey(CrossCheckKey(pool[scratchPair.owner]))
        return facts.syntaxEdges.filter { $0.source == scratch }.contains { edge in
            guard let kind = edgeItems[["index"] + alpha.parts + edge.target.key.parts] else {
                return false
            }
            return kind.rank > CrossCheckReference.Kind.localTypePlacement.rank
        }
    }
}
