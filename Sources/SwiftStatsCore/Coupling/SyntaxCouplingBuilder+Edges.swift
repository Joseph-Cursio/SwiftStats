//
//  SyntaxCouplingBuilder+Edges.swift
//  SwiftStatsCore
//
//  The syntax edges and cycles (M7b, design §2.4). An edge is stored when
//  both its endpoints are stored types, with its kinds sorted by raw value
//  and its target's class; the others are counted per module in one
//  warning. A cycle is SwiftCodeMetrics' strongly connected component, its
//  members mapped to identities (one that isn't stored is left out, and a
//  cycle left with fewer than two members isn't kept) and listed in
//  identity order; cycles are numbered from 1, largest first, then by
//  first member, as `TypeCycles` numbers M7's USR cycles. Raw values no
//  case here names warn (design §1.5): an unknown kind is left out of
//  `kinds`, an unknown class stored as null.
//

import SwiftCodeMetrics

extension SyntaxCouplingBuilder {
    /// What SwiftCodeMetrics says of one stored edge.
    struct EdgeFacts: Hashable, Sendable {
        /// Why the source depends on the target, sorted by raw value.
        let kinds: [SyntaxTypeEdge.Kind]
        /// The target's class, if SwiftCodeMetrics gives a known one.
        let targetClass: SyntaxTypeEdge.TargetClass?
        /// Whether the dependency is held `weak` or `unowned`.
        let weakOrUnowned: Bool
    }

    /// The stored edges and the warnings about the others.
    struct Edges: Sendable {
        /// Each stored edge's facts, by its endpoints.
        let values: [Pair: EdgeFacts]
        /// One warning per module with edges not stored, and one per
        /// unknown raw value.
        let problems: [FunctionCouplingMapper.Problem]
    }

    /// The edge kind SwiftCodeMetrics' raw edge kind `raw` names; nil for a
    /// value no case here names.
    static func edgeKind(_ raw: String) -> SyntaxTypeEdge.Kind? {
        SyntaxTypeEdge.Kind(rawValue: raw)
    }

    /// The class SwiftCodeMetrics' raw target class `raw` names; nil for a
    /// value no case here names.
    static func targetClass(_ raw: String) -> SyntaxTypeEdge.TargetClass? {
        SyntaxTypeEdge.TargetClass(rawValue: raw)
    }

    /// `syntax`'s edges between types `identities` stores, module by
    /// module, named by `names`.
    static func edges(of syntax: PackageSyntax, identities: SyntaxTypeIdentities) -> Edges {
        var values: [Pair: EdgeFacts] = [:]
        var problems: [FunctionCouplingMapper.Problem] = []
        for (index, module) in syntax.modules.enumerated() {
            var dropped = 0
            for edge in module.analysis.typeEdges {
                let keys = identities.byKey[index]
                guard let source = keys[edge.source], let target = keys[edge.target] else {
                    dropped += 1
                    continue
                }
                let raws = edge.kinds.map(\.rawValue).sorted()
                let kinds = raws.compactMap(edgeKind)
                problems += raws.filter { edgeKind($0) == nil }.map { unknown("edge kind", $0) }
                let rawClass = edge.targetClass?.rawValue
                let mappedClass = rawClass.flatMap(targetClass)
                if let rawClass, mappedClass == nil {
                    problems.append(unknown("target class", rawClass))
                }
                let pair = Pair(source: source, target: target)
                if values[pair] == nil {
                    let facts = EdgeFacts(kinds: kinds, targetClass: mappedClass, weakOrUnowned: edge.isWeakOrUnowned)
                    values[pair] = facts
                }
            }
            if dropped > 0 {
                let message = "\(dropped) SwiftCodeMetrics type edges in \(module.module) "
                    + "name a type that joins no type record; they aren't stored"
                problems.append(FunctionCouplingMapper.Problem(file: "", line: 0, message: message))
            }
        }
        return Edges(values: values, problems: problems)
    }

    /// `syntax`'s cycles over the types `identities` stores, each in
    /// identity order, those with fewer than two stored members left out.
    static func cycles(of syntax: PackageSyntax, identities: SyntaxTypeIdentities) -> [[SyntaxTypeIdentity]] {
        var cycles: [[SyntaxTypeIdentity]] = []
        for (index, module) in syntax.modules.enumerated() {
            for cycle in module.analysis.typeCycles {
                let members = Array(Set(cycle.compactMap { identities.byKey[index][$0] }))
                    .sorted(by: SyntaxTypeIdentity.precedes)
                if members.count > 1 {
                    cycles.append(members)
                }
            }
        }
        return cycles
    }

    /// `cycles`, each in identity order, numbered from 1: largest first,
    /// then by first member.
    static func numbered(_ cycles: [[SyntaxTypeIdentity]]) -> [SyntaxCouplingReport.TypeCycle] {
        let ordered = cycles.sorted { lhs, rhs in
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            return SyntaxTypeIdentity.precedes(lhs[0], rhs[0])
        }
        return ordered.enumerated().map { offset, members in
            SyntaxCouplingReport.TypeCycle(number: offset + 1, members: members)
        }
    }
}
