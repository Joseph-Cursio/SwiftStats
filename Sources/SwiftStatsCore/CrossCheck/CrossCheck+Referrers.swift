//
//  CrossCheck+Referrers.swift
//  SwiftStatsCore
//
//  The `caWithinModule` referrers of the cross-check (M7b, design §6.2.4,
//  §6.3.1), per production nominal type: the syntax side's are the sources
//  of its production edges into the type, extension groups included; the
//  index's are the `typeEdge` rows to its USRs with bit `sameTarget`,
//  owners by key and containers by description, merged per referrer
//  (masks OR-ed, the first reference kept, and a description its rows
//  spell in two canonically equal ways written in the first of them in
//  code point order, erratum E14). A referrer on one side is an
//  item. An index-only referrer takes the first of rules 1–5 on both ends,
//  7 for an owner in another module, 12 for one nesting family or bit
//  `nested`, 17 for a container, and its owner pair's edge item's kind
//  (so `localTypePlacement`, rule 13, through its edge item); a
//  syntax-only one takes rules 1–5 on the type, then 11 for a group
//  source, then its syntax-only edge's kind.
//

extension CrossCheck {
    /// An index referrer: an owning type by key, or a container.
    private enum Referrer: Hashable {
        /// A container no type owns, by its description in any spelling.
        case container(String)
        /// An owning type.
        case owner(CrossCheckKey)
    }

    /// One index referrer's rows, merged.
    private struct MergedReferrer {
        /// The OR of their masks.
        var mask: TypeEdgeMask = []
        /// Their first reference.
        var first: CrossCheckFacts.TypeEdge?
        /// A container's description, in the first of their spellings.
        var container: String?

        /// The merge with `row` added.
        mutating func add(_ row: CrossCheckFacts.TypeEdge) {
            mask.formUnion(row.mask)
            container = [container, row.container].compactMap(\.self).min(by: CodePointOrder.precedes)
            if row.file != nil, first.map({ CrossCheck.isEarlier(row, than: $0) }) ?? true {
                first = row
            }
        }
    }

    /// Compares the referrers (§6.2.4).
    mutating func compareReferrers() {
        var syntax: [CrossCheckKey: Set<CrossCheckKey>] = [:]
        for key in syntaxEdges.keys {
            syntax[key.target, default: []].insert(key.source)
        }
        var index: [CrossCheckKey: [Referrer: MergedReferrer]] = [:]
        for row in facts.typeEdges where row.mask.contains(.sameTarget) {
            let referrer = row.source.map(Referrer.owner) ?? .container(row.container ?? "")
            index[row.target, default: [:]][referrer, default: MergedReferrer()].add(row)
        }
        let nominals = facts.syntaxTypes.filter { $0.identity.kindClass == .nominal && $0.isTest == false }
        let production = nominals.map { facts.key(of: $0.identity) }
        for target in Set(production).union(indexHolders.keys) {
            let sources = syntax[target] ?? []
            let referrers = index[target] ?? [:]
            var owners: Set<CrossCheckKey> = []
            for case .owner(let owner) in referrers.keys {
                owners.insert(owner)
            }
            agreements[.referrers, default: 0] += sources.intersection(owners).count
            for (referrer, merged) in referrers {
                if case .owner(let owner) = referrer, sources.contains(owner) {
                    continue
                }
                listIndexReferrer(target, referrer, merged)
            }
            for source in sources.subtracting(owners) {
                let detail = CrossCheckSyntaxReferrer(target: endpoint(target), source: endpoint(source))
                let kind = syntaxReferrerKind(target, source)
                add(kind, .syntaxReferrer(detail), key: order(of: target) + order(of: source), position: [])
            }
        }
    }

    /// The index-only referrer `referrer` of `target`'s item.
    private mutating func listIndexReferrer(_ target: CrossCheckKey, _ referrer: Referrer, _ merged: MergedReferrer) {
        var found = memberKinds(target)
        let source: CrossCheckEndpoint?
        let container: String?
        let key: [CrossCheckOrder]
        switch referrer {
        case .owner(let owner):
            found += memberKinds(owner)
            if owner.module != target.module {
                found.append(.crossModule)
            }
            if shareFamily(owner, target) {
                found.append(.nestingFamily)
            }
            if let edge = edgeKinds[EdgeKey(source: owner, target: target)] {
                found.append(edge.kind)
            }
            (source, container) = (endpoint(owner), nil)
            key = order(of: target) + order(of: owner)

        case .container:
            let description = merged.container ?? ""
            found.append(.ownerlessReferrer)
            (source, container) = (nil, description)
            key = order(of: target) + [.listed(description)]
        }
        if merged.mask.contains(.nested) {
            found.append(.nestingFamily)
        }
        let detail = CrossCheckIndexReferrer(
            target: endpoint(target),
            source: source,
            fromContainer: container,
            mask: merged.mask.names,
            file: merged.first?.file,
            line: merged.first?.line,
            column: merged.first?.column
        )
        add(
            CrossCheckKind.first(of: found) ?? .unclassified,
            .indexReferrer(detail),
            key: key,
            position: CrossCheckOrder.position(file: detail.file, line: detail.line, column: detail.column)
        )
    }

    /// The kind of the syntax-only referrer `source` of `target`.
    private func syntaxReferrerKind(_ target: CrossCheckKey, _ source: CrossCheckKey) -> CrossCheckKind {
        if let kind = CrossCheckKind.first(of: memberKinds(target)) {
            return kind
        }
        if source.isGroup {
            return .extensionPlacement
        }
        if let edge = edgeKinds[EdgeKey(source: source, target: target)], edge.side == .syntax {
            return edge.kind
        }
        return .unclassified
    }
}
