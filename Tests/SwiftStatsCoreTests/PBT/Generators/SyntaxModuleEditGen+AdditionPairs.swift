//
//  SyntaxModuleEditGen+AdditionPairs.swift
//  SwiftStatsCoreTests
//
//  Where a growing addition may go (`SyntaxModuleEditGen+Additions`): the
//  (source, target) pairs an added import or an added reference may join,
//  each sub-branch's own, and the pair a draw picks among them. Edges are
//  `SyntaxModuleDraft.edgeReferences`'s; the kinds a reference gives its
//  edge are modelled on SwiftCodeMetrics' (Spec §9.4) by
//  `kinds(of:from:)`.
//

@testable import SwiftStatsCore

extension SyntaxModuleEditGen {
    /// The pair of `pairs` that `draw` picks: its source among their
    /// sources, then its target among that source's targets, each in
    /// order; nil when `pairs` is empty.
    static func picked(_ pairs: [(source: Int, target: Int)], _ draw: GrowthDraw) -> (Int, Int)? {
        let sources = Array(Set(pairs.map(\.source))).sorted()
        guard sources.isEmpty == false else {
            return nil
        }
        let source = sources[draw.source % sources.count]
        let targets = pairs.filter { $0.source == source }.map(\.target).sorted()
        return (source, targets[draw.target % targets.count])
    }

    /// The other targets each target of `draft` imports in every file, by
    /// target: those its kept references, local types and groups name.
    static func importedTargets(_ draft: SyntaxModuleDraft) -> [Int: Set<Int>] {
        var rendering = SyntaxModuleRendering(draft)
        rendering.place()
        return rendering.named
    }

    /// The (importing, imported) target pairs of `draft` an import may
    /// add: two targets it has, a test target imported only by a test
    /// target.
    static func importPairs(_ draft: SyntaxModuleDraft) -> [(source: Int, target: Int)] {
        let targets = 0..<draft.targetCount
        return targets.flatMap { module in
            targets.compactMap { named in
                named != module && (draft.isTest(named) == false || draft.isTest(module)) ? (module, named) : nil
            }
        }
    }

    /// The (source, target) slot pairs of `draft`, among its held slots
    /// `held`, a reference may be added between: two held slots, the
    /// target one the source's target may name.
    static func namingPairs(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> [(source: Int, target: Int)] {
        held.keys.flatMap { source in
            held.keys.compactMap { target in
                source != target && draft.named(target, from: SyntaxModuleDraft.target(of: source), held: held) != nil
                    ? (source, target) : nil
            }
        }
    }

    /// The (source, target) slot pairs of `draft`, among `held`, joined
    /// by an edge (`SyntaxModuleDraft.edgeReferences`) whose kinds a
    /// reference of `form` from the source, after the draft's own, adds
    /// to (`kinds(of:from:)`), giving an edge itself.
    static func besidePairs(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        form: SyntaxModuleDraft.Form
    ) -> [(source: Int, target: Int)] {
        let edges = draft.edgeReferences.map(\.reference)
        let pairs = Set(edges.map { [$0.source, $0.target] })
        return pairs.compactMap { pair in
            let added = SyntaxModuleDraft.Reference(source: pair[0], target: pair[1], form: form)
            guard let kind = held[pair[0]]?.kind,
                  draft.givesEdge(added, index: draft.references.count, held: held) else {
                return nil
            }
            let old = edges.filter { [$0.source, $0.target] == pair }.flatMap { kinds(of: $0.form, from: kind) }
            return kinds(of: form, from: kind).isSubset(of: old) ? nil : (pair[0], pair[1])
        }
    }

    /// The edge kinds a reference of `form` from a slot of `kind` gives,
    /// as SwiftCodeMetrics' Spec §9.4 names them (an inheritance clause
    /// entry's three kinds as one, `clause`, since which one turns on the
    /// target): a stored property's type is `storedProperty`, an enum's
    /// case payload `casePayload`, a protocol's property requirement a
    /// member's signature, `signature`, as is a method's parameter and an
    /// extension's computed property; a body's local `body`; a member
    /// typealias `typealias` beside the member naming it, but a protocol's
    /// typealias is at file scope, so its requirement's `signature` alone.
    static func kinds(of form: SyntaxModuleDraft.Form, from kind: SyntaxModuleDraft.Kind) -> Set<String> {
        let held = kind == .protocolType ? "signature" : kind == .enumType ? "casePayload" : "storedProperty"
        switch form {
        case .inherit, .conformance:
            return ["clause"]
        case .signature, .extensionMember:
            return ["signature"]
        case .body:
            return ["body"]
        case .stored:
            return [held]
        case .alias:
            return kind == .protocolType ? [held] : [held, "typealias"]
        }
    }

    /// The (B, A) slot pairs of `draft`, among `held`, a reference of
    /// `form` from B to A closes a cycle with: the draft's edges
    /// (`SyntaxModuleDraft.edgeReferences`) lead from A to B; no path
    /// leads from B to A even over every kept reference between two
    /// families of one target, `private` or not; and the reference, after
    /// the draft's own, gives an edge itself.
    static func closingPairs(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        form: SyntaxModuleDraft.Form
    ) -> [(source: Int, target: Int)] {
        let edges = draft.edgeReferences.map(\.reference)
        let anyEdges = draft.keptReferences.map(\.reference).filter { reference in
            guard let source = held[reference.source], let target = held[reference.target] else {
                return false
            }
            return source.target == target.target && source.root != target.root
        }
        let index = draft.references.count
        return held.keys.flatMap { source in
            held.keys.compactMap { target in
                let added = SyntaxModuleDraft.Reference(source: source, target: target, form: form)
                let closes = draft.givesEdge(added, index: index, held: held)
                    && reaches(from: target, to: source, over: edges)
                    && reaches(from: source, to: target, over: anyEdges) == false
                return closes ? (source, target) : nil
            }
        }
    }

    /// Whether `edges` lead from the slot at `start` to the one at `end`.
    static func reaches(from start: Int, to end: Int, over edges: [SyntaxModuleDraft.Reference]) -> Bool {
        var seen: Set<Int> = [start]
        var frontier = [start]
        while let node = frontier.popLast() {
            for edge in edges where edge.source == node && seen.insert(edge.target).inserted {
                frontier.append(edge.target)
            }
        }
        return seen.contains(end)
    }
}
