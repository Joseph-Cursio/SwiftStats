//
//  CrossCheckReferenceRun+Edges.swift
//  SwiftStatsCoreTests
//
//  Design §6.2.3: type edges between production types, by endpoint key.
//  Index edges are the `typeEdge` rows with bit `edge`, masks OR-ed per
//  key pair. Syntax edges are the `syntaxTypeEdge` rows between production
//  types, kinds united and `aliasOnly` AND-ed per key pair. An edge with a
//  test-target endpoint counts toward its test target's `testModules`
//  item, one per stored row (reading 84). Each one-sided edge is classed
//  by the predicate tables below, in list order. Rule 23 also holds for a
//  syntax-only edge A → T when the syntax side has an edge E → T with kind
//  `typealias` and E strictly encloses A: same module, A's path starts
//  with E's path and a dot, E is nominal and E's type file is empty or
//  A's (design erratum E8).
//

/// Type edges and test modules.
extension CrossCheckReferenceRun {
    /// An edge between two keys.
    struct EdgeKey: Hashable {
        /// The source.
        let source: Key
        /// The target.
        let target: Key
    }

    /// A syntax edge merged under its key pair.
    struct SyntaxMerge {
        /// The raw edge kinds, united.
        var kinds: Set<String> = []
        /// `aliasOnly`, AND-ed.
        var aliasOnly = true
    }

    /// Both sides' edges and the edge items.
    struct EdgeSets {
        /// The index edges, each with its OR-ed mask.
        var index: [EdgeKey: Int] = [:]
        /// The syntax edges between production types.
        var syntax: [EdgeKey: SyntaxMerge] = [:]
        /// The one-sided edges' items.
        var items: [EdgeKey: Item] = [:]
        /// Syntax edges with an endpoint in each test target.
        var testEdges: [String: Int] = [:]
    }

    /// Whether `outer` strictly encloses `inner` (rule 23's extension).
    static func encloses(_ outer: Key, _ inner: Key) -> Bool {
        !outer.isGroup && outer.module == inner.module && inner.typePath.hasPrefix(outer.typePath + ".")
            && (outer.typeFile.isEmpty || outer.typeFile == inner.typeFile)
    }

    /// Both sides' edges and the edge items.
    func edgeSets() -> EdgeSets {
        var sets = EdgeSets()
        for row in facts.typeEdges where row.mask & CrossCheckReference.Mask.edge != 0 {
            if let source = row.source {
                sets.index[EdgeKey(source: source, target: row.target), default: 0] |= row.mask
            }
        }
        for edge in facts.syntaxEdges {
            guard let source = types[edge.source], let target = types[edge.target] else {
                continue
            }
            guard !source.isTest, !target.isTest else {
                for module in Set([source, target].filter(\.isTest).map(\.identity.key.module)) {
                    sets.testEdges[module, default: 0] += 1
                }
                continue
            }
            let key = EdgeKey(source: edge.source.key, target: edge.target.key)
            var merge = sets.syntax[key] ?? SyntaxMerge()
            merge.kinds.formUnion(edge.kinds)
            merge.aliasOnly = merge.aliasOnly && edge.aliasOnly
            sets.syntax[key] = merge
        }
        for (key, mask) in sets.index where sets.syntax[key] == nil {
            sets.items[key] = item(.edges, .index, indexEdgeKind(key, mask: mask), key.source.parts + key.target.parts)
        }
        for (key, merge) in sets.syntax where sets.index[key] == nil {
            let kind = syntaxEdgeKind(key, merge: merge, syntax: sets.syntax)
            sets.items[key] = item(.edges, .syntax, kind, key.source.parts + key.target.parts)
        }
        return sets
    }

    /// An index-only edge's kind (design §6.3).
    func indexEdgeKind(_ key: EdgeKey, mask: Int) -> Kind {
        typealias Mask = CrossCheckReference.Mask
        let mention = mask & Mask.typeMention != 0
        let sites = mask & Mask.sites
        let signatureSites = Mask.siteSignature | Mask.siteExtensionHead
        let member = mask & Mask.member != 0
        let signatureOnly = sites & ~(Mask.siteQualifier | signatureSites) == 0 && sites & signatureSites != 0
        let rules: [(applies: Bool, kind: Kind)] = [
            (key.source.module != key.target.module, .crossModule),
            (mask & Mask.foreignTarget != 0 && mask & Mask.ownerTarget == 0, .extensionPlacement),
            (shareFamily(key.source, key.target) || mask & Mask.nested != 0, .nestingFamily),
            (mention && sites == Mask.siteQualifier, .qualifierReference),
            (mention && signatureOnly, .signatureExpression),
            (!mention && member, .inferredReceiver),
            (!mention && !member && mask & Mask.memberCase != 0, .implicitMemberCase),
            (mask & Mask.referenceClasses == Mask.implicit, .implicitOnly)
        ]
        let kinds = memberRules(key.source) + memberRules(key.target) + rules.filter(\.applies).map(\.kind)
        return Kind.first(of: kinds)
    }

    /// A syntax-only edge's kind (design §6.3), given every merged syntax
    /// edge in `syntax`.
    func syntaxEdgeKind(_ key: EdgeKey, merge: SyntaxMerge, syntax: [EdgeKey: SyntaxMerge]) -> Kind {
        let enclosingAlias = syntax.contains { other, otherMerge in
            other.target == key.target && otherMerge.kinds.contains("typealias")
                && Self.encloses(other.source, key.source)
        }
        let rules: [(applies: Bool, kind: Kind)] = [
            (key.source.isGroup, .extensionPlacement),
            (merge.kinds.contains("typealias") || merge.aliasOnly || enclosingAlias, .typealiasExpansion)
        ]
        let kinds = memberRules(key.source) + memberRules(key.target) + rules.filter(\.applies).map(\.kind)
        return Kind.first(of: kinds)
    }

    /// One `testScope` item per test target with syntax edges.
    func testModuleItems(edges: EdgeSets) -> [Item] {
        edges.testEdges.keys.map { item(.testModules, .syntax, .testScope, [$0]) }
    }
}
