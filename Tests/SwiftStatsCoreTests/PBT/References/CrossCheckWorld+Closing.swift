//
//  CrossCheckWorld+Closing.swift
//  SwiftStatsCoreTests
//
//  The edits of a `CrossCheckWorld` that close an agreed path into a cycle.
//  A site names the path's last type and then its first.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// Has M7 lead from the site's first name to its second by a reference
    /// of the bits `evidence`, and states that edge as `kind`.
    mutating func close(_ site: CrossCheckSite, by evidence: TypeEdgeMask, statedAs kind: CrossCheckKind) {
        refer(site.from, site.into, from: Self.module(of: site.from), by: evidence)
        state(kind, .edges, .index, site.key)
    }

    /// Has `side` lead from the site's first name to its second through a
    /// new type `name`, for which `kind` holds. Gives its label.
    mutating func closeThrough(
        _ name: String,
        _ site: CrossCheckSite,
        on side: CrossCheckSide,
        _ kind: CrossCheckKind
    ) -> String {
        let module = Self.module(of: site.from)
        let member = fresh(name, in: module)
        declare(member)
        typeKinds[member] = [kind]
        if side == .syntax {
            addSyntaxEdge(site.from, member)
            addSyntaxEdge(member, site.into)
        } else {
            refer(site.from, member, from: module, by: Self.plain)
            refer(member, site.into, from: module, by: Self.plain)
        }
        return member
    }

    /// Declares the type `name` of `module`, whose key will be shared.
    /// Gives its label.
    mutating func declareShared(_ name: String, in module: String) -> String {
        let label = fresh(name, in: module)
        declare(label)
        typeKinds[label] = [.identityShared]
        return label
    }

    /// Has both sides lead from the site's first name to `member` and from
    /// `member` to its second, by key. On `side`, where two types have the
    /// key, the path leads to the first of them and the last leads back.
    mutating func closeSplit(_ member: String, _ site: CrossCheckSite, on side: CrossCheckSide) {
        let module = Self.module(of: site.from)
        addSyntaxEdge(site.from, member)
        refer(site.from, member, from: module, by: Self.plain)
        let twins = syntaxTypes.map(\.identity).filter { label(of: $0) == member }
        if side == .syntax, let last = twins.last, let first = syntaxIdentity(site.into) {
            addSyntaxEdge(last, first)
            refer(member, site.into, from: module, by: Self.plain)
        } else if let last = indexNodes.last(where: { $0.label == member }), let first = usr(site.into) {
            addSyntaxEdge(member, site.into)
            let mask: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, Self.plain]
            link(
                IndexLink(source: last.usr, container: nil, target: first, mask: mask, file: Self.file(of: member))
            )
        }
    }
}
