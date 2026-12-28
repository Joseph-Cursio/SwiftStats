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
//  by the predicate tables below, in list order. Rule 25 also holds for a
//  syntax-only edge A → T when the syntax side has an edge E → T with kind
//  `typealias` and E strictly encloses A: same module, A's path starts
//  with E's path and a dot, E is nominal and E's type file is empty or
//  A's (design erratum E8).
//  Rule 13, `localTypePlacement` (design erratum E5, decided 2026-12-10):
//  an index-only edge A → B is explained when some stored syntax edge
//  between production types, read row by row before the merge, runs from a
//  nominal local type L to B and A is L's owner, the type M7 credits with
//  L's stored properties (`CrossCheckReferenceRun+LocalOwners`). Its twin:
//  a syntax-only edge L → B whose key one syntax type alone holds, that
//  type local, no second USR on the key, and an index edge from L's owner
//  to B.
//  Where the index has L → B as well, L may name B in its functions alone,
//  so A's edge must then hold a mention that L's declaration can be: a plain
//  one or an attribute's name (design erratum E17).
//  Rule 11, `extensionPlacement`, also takes an index-only edge with code at
//  home when what is plainly named is named in an extension abroad only
//  (design erratum E17).
//  Rule 16, `attributeName` (design erratum E10): the type is named as an
//  attribute, at any site beside it that SwiftCodeMetrics doesn't walk, but
//  nowhere at a plain site, which SwiftCodeMetrics should have seen.
//  Design erratum E15: a syntax-only edge no rule explains is
//  `buildConfiguration` when each stored edge under its key pair has
//  references and all of them are inside an `#if`.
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
        /// Whether each edge has references, every one inside an `#if`,
        /// AND-ed.
        var allUnderIf = true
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
        /// The index key pairs rule 13 explains: (owner of a local type,
        /// target of that local type's production syntax edge).
        var localPairs: Set<EdgeKey> = []
    }

    /// Whether `outer` strictly encloses `inner` (rule 25's extension), by
    /// their names without backticks (erratum E12).
    static func encloses(_ outer: Key, _ inner: Key) -> Bool {
        let names = CrossCheckReference.names(of: outer.typePath)
        let innerNames = CrossCheckReference.names(of: inner.typePath)
        return !outer.isGroup && outer.module == inner.module
            && innerNames.count > names.count && Array(innerNames.prefix(names.count)) == names
            && (outer.typeFile.isEmpty || outer.typeFile == inner.typeFile)
    }

    /// Whether `mask` has a mention as a type's own declaration makes them,
    /// in a property's type or value, a case, a clause or a wrapper's name.
    static func namesAsDeclared(_ mask: Int) -> Bool {
        typealias Mask = CrossCheckReference.Mask
        return mask & Mask.sitePlain != 0 || mask & Mask.siteAttributeName != 0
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
            if !edge.source.key.isGroup, !edge.source.localTo.isEmpty, let owner = owners[edge.source].flatMap(\.self) {
                let ofOwner = EdgeKey(source: owner, target: edge.target.key)
                if sets.index[key] == nil || Self.namesAsDeclared(sets.index[ofOwner] ?? 0) {
                    sets.localPairs.insert(ofOwner)
                }
            }
            var merge = sets.syntax[key] ?? SyntaxMerge()
            merge.kinds.formUnion(edge.kinds)
            merge.aliasOnly = merge.aliasOnly && edge.aliasOnly
            let isUnderIf = edge.references != 0 && edge.conditionalReferences.map { $0 == edge.references } ?? false
            merge.allUnderIf = merge.allUnderIf && isUnderIf
            sets.syntax[key] = merge
        }
        for (key, mask) in sets.index where sets.syntax[key] == nil {
            let kind = indexEdgeKind(key, mask: mask, local: sets.localPairs.contains(key))
            sets.items[key] = item(.edges, .index, kind, parts(key.source) + parts(key.target))
        }
        for (key, merge) in sets.syntax where sets.index[key] == nil {
            let twin = isLocalTwin(key, index: sets.index, owners: owners)
            let kind = syntaxEdgeKind(key, merge: merge, syntax: sets.syntax, twin: twin)
            sets.items[key] = item(.edges, .syntax, kind, parts(key.source) + parts(key.target))
        }
        return sets
    }

    /// An index-only edge's kind (design §6.3); `local` when rule 13's
    /// local type explains it.
    func indexEdgeKind(_ key: EdgeKey, mask: Int, local: Bool) -> Kind {
        typealias Mask = CrossCheckReference.Mask
        let mention = mask & Mask.typeMention != 0
        let sites = mask & Mask.sites
        let signatureSites = Mask.siteSignature | Mask.siteExtensionHead
        let member = mask & Mask.member != 0
        let signatureOnly = sites & ~(Mask.siteQualifier | signatureSites) == 0 && sites & signatureSites != 0
        let attribute = sites & Mask.siteAttributeName != 0
            && sites & (Mask.sitePlain | Mask.siteForeignPlain) == 0
        let abroad = mask & Mask.foreignTarget != 0
        let home = mask & Mask.ownerTarget != 0
        let plainOnlyAbroad = sites & Mask.siteForeignPlain != 0 && sites & Mask.sitePlain == 0
        let rules: [(applies: Bool, kind: Kind)] = [
            (key.source.module != key.target.module, .crossModule),
            (abroad && (!home || plainOnlyAbroad), .extensionPlacement),
            (shareFamily(key.source, key.target) || mask & Mask.nested != 0, .nestingFamily),
            (local, .localTypePlacement),
            (mention && sites == Mask.siteQualifier, .qualifierReference),
            (mention && signatureOnly, .signatureExpression),
            (mention && attribute, .attributeName),
            (!mention && member, .inferredReceiver),
            (!mention && !member && mask & Mask.memberCase != 0, .implicitMemberCase),
            (mask & Mask.referenceClasses == Mask.implicit, .implicitOnly)
        ]
        let kinds = memberRules(key.source) + memberRules(key.target) + rules.filter(\.applies).map(\.kind)
        return Kind.first(of: kinds)
    }

    /// A syntax-only edge's kind (design §6.3), given every merged syntax
    /// edge in `syntax`; `twin` when rule 13's twin explains it.
    func syntaxEdgeKind(_ key: EdgeKey, merge: SyntaxMerge, syntax: [EdgeKey: SyntaxMerge], twin: Bool) -> Kind {
        let enclosingAlias = syntax.contains { other, otherMerge in
            other.target == key.target && otherMerge.kinds.contains("typealias")
                && Self.encloses(other.source, key.source)
        }
        let rules: [(applies: Bool, kind: Kind)] = [
            (key.source.isGroup, .extensionPlacement),
            (twin, .localTypePlacement),
            (merge.kinds.contains("typealias") || merge.aliasOnly || enclosingAlias, .typealiasExpansion)
        ]
        let kinds = memberRules(key.source) + memberRules(key.target) + rules.filter(\.applies).map(\.kind)
        return kinds.isEmpty && merge.allUnderIf ? .buildConfiguration : Kind.first(of: kinds)
    }

    /// Rule 13's twin: `key`'s source is held by one syntax type and no
    /// more than one USR, that type is local, and the index has an edge
    /// from its owner (in `owners`) to `key`'s target.
    func isLocalTwin(_ key: EdgeKey, index: [EdgeKey: Int], owners: [CrossCheckReference.Identity: Key?]) -> Bool {
        guard !isShared(key.source), let holders = syntaxHolders[key.source], holders.count == 1,
              !holders[0].identity.localTo.isEmpty, let owner = owners[holders[0].identity].flatMap(\.self) else {
            return false
        }
        return index[EdgeKey(source: owner, target: key.target)] != nil
    }

    /// One `testScope` item per test target with syntax edges.
    func testModuleItems(edges: EdgeSets) -> [Item] {
        edges.testEdges.keys.map { item(.testModules, .syntax, .testScope, [$0]) }
    }
}
