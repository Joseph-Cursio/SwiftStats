//
//  CrossCheckReferenceRun+Referrers.swift
//  SwiftStatsCoreTests
//
//  Design §6.2.4 and §6.3.1: `caWithinModule` referrers per production
//  nominal type T (a key held by a production nominal syntax type or a
//  `typeIndex` row). The syntax referrers are the sources of the merged
//  syntax edges into T. The index referrers are the `typeEdge` rows to T
//  with bit `sameTarget`: owner rows by the owner's key, container rows by
//  the container's description, masks OR-ed per referrer (reading 85), and
//  a description in two spellings written as erratum E14 says.
//  - An index-only referrer takes the first kind among rules 1–5 (on T and
//    the owner), 7, 12 and 17 that apply to it, and its owner pair's edge
//    item's kind (rules 13's and 16's among them).
//  - A syntax-only referrer takes rules 1–5 on T, then rule 11 for a group
//    source, then its syntax-only edge's kind.
//

/// `caWithinModule` referrers.
extension CrossCheckReferenceRun {
    /// A referrer on the index side.
    enum Referrer: Hashable {
        /// A container row's description.
        case container(String)
        /// An owner row's owner type.
        case owner(Key)
    }

    /// How an item's key spells `referrer`, whose rows are `rows`.
    func parts(_ referrer: Referrer, rows: [CrossCheckReference.TypeEdgeRow]) -> [String] {
        switch referrer {
        case .container:
            [CrossCheckReference.container(of: rows)]

        case .owner(let key):
            parts(key)
        }
    }

    /// The referrer items.
    func referrerItems(edges: EdgeSets) -> [Item] {
        var sources: [Key: Set<Key>] = [:]
        for key in edges.syntax.keys {
            sources[key.target, default: []].insert(key.source)
        }
        var referrers: [Key: [Referrer: [CrossCheckReference.TypeEdgeRow]]] = [:]
        for row in facts.typeEdges where row.mask & CrossCheckReference.Mask.sameTarget != 0 {
            let referrer = row.source.map(Referrer.owner) ?? .container(row.container ?? "")
            referrers[row.target, default: [:]][referrer, default: []].append(row)
        }
        let nominal = facts.syntaxTypes.filter { !$0.identity.key.isGroup && !$0.isTest }.map(\.identity.key)
        var found: [Item] = []
        for target in Set(nominal).union(indexHolders.keys) {
            let syntax = sources[target] ?? []
            var owners: Set<Key> = []
            for (referrer, rows) in referrers[target] ?? [:] {
                if case .owner(let owner) = referrer {
                    owners.insert(owner)
                    if syntax.contains(owner) {
                        continue
                    }
                }
                let mask = rows.reduce(0) { $0 | $1.mask }
                let kind = indexReferrerKind(target, referrer: referrer, mask: mask, edges: edges)
                found.append(item(.referrers, .index, kind, parts(target) + parts(referrer, rows: rows)))
            }
            for source in syntax.subtracting(owners) {
                let kind = syntaxReferrerKind(target, source: source, edges: edges)
                found.append(item(.referrers, .syntax, kind, parts(target) + parts(source)))
            }
        }
        return found
    }

    /// An index-only referrer's kind.
    func indexReferrerKind(_ target: Key, referrer: Referrer, mask: Int, edges: EdgeSets) -> Kind {
        var kinds = memberRules(target)
        if mask & CrossCheckReference.Mask.nested != 0 {
            kinds.append(.nestingFamily)
        }
        switch referrer {
        case .container:
            kinds.append(.ownerlessReferrer)

        case .owner(let owner):
            kinds += memberRules(owner)
            if owner.module != target.module {
                kinds.append(.crossModule)
            }
            if shareFamily(owner, target) {
                kinds.append(.nestingFamily)
            }
            if let edge = edges.items[EdgeKey(source: owner, target: target)] {
                kinds.append(edge.kind)
            }
        }
        return Kind.first(of: kinds)
    }

    /// A syntax-only referrer's kind.
    func syntaxReferrerKind(_ target: Key, source: Key, edges: EdgeSets) -> Kind {
        let rules = memberRules(target)
        if !rules.isEmpty {
            return Kind.first(of: rules)
        }
        if source.isGroup {
            return .extensionPlacement
        }
        guard let edge = edges.items[EdgeKey(source: source, target: target)], edge.side == .syntax else {
            return .unclassified
        }
        return edge.kind
    }
}
