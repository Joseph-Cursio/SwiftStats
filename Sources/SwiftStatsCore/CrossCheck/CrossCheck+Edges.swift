//
//  CrossCheck+Edges.swift
//  SwiftStatsCore
//
//  The type edges of the cross-check (M7b, design §6.2.3, §6.3). The
//  index's edges are its `typeEdge` rows with bit `edge`, merged per pair
//  of keys (masks OR-ed, rows counted, the first reference kept); the
//  syntax side's are its stored edges between production types, merged
//  per pair of keys (kinds united, references summed, the alias flag
//  AND-ed, the first edge's target class and the first reference kept).
//  An edge on one side is an item. An edge with a test endpoint is no
//  item: each test target's are counted for its `testModules` item
//  (`testScope`). An index-only edge's kind reads its endpoints (rules
//  1–5, 7, 12), a local type's syntax edge to its target (rule 13,
//  `CrossCheck+LocalTypes`) and its mask (rules 11, 12, 14–16, 21, 22,
//  27); a syntax-only edge's reads its endpoints, an extension group
//  source (rule 11), a local source's owner's index edge (rule 13) and
//  its kinds and alias flag (rule 25), or a `typealias` edge into its
//  target from a type enclosing its source (rule 25, design erratum
//  E8: a member spelled through an enclosing type's same-name
//  alias). One nothing else explains is `buildConfiguration` when every
//  reference behind it is inside an `#if` (issue 147).
//

extension CrossCheck {
    /// The index's `typeEdge` rows with bit `edge` for one pair of keys,
    /// merged.
    struct MergedIndexEdge {
        /// How many rows.
        var rows = 0
        /// The OR of their masks.
        var mask: TypeEdgeMask = []
        /// Their first reference, by file in code point order, line and
        /// column.
        var first: CrossCheckFacts.TypeEdge?

        /// The merge with `row` added.
        mutating func add(_ row: CrossCheckFacts.TypeEdge) {
            rows += 1
            mask.formUnion(row.mask)
            if row.file != nil, first.map({ CrossCheck.isEarlier(row, than: $0) }) ?? true {
                first = row
            }
        }
    }

    /// A key and its path's names, split once for the many pairs rule 25
    /// compares.
    struct NamedKey {
        /// The key.
        let key: CrossCheckKey
        /// Its path's components without backticks.
        let names: [String]

        /// `key` with its names.
        init(_ key: CrossCheckKey) {
            self.key = key
            names = EscapedPath.bareComponents(of: key.typePath)
        }
    }

    /// The type-mention site bits rule 15 allows.
    private static let signatureSites: TypeEdgeMask = [.siteQualifier, .siteSignature, .siteExtensionHead]

    /// The type-mention site bits rule 16 allows: rule 15's, and the one it
    /// needs. A plain mention leaves something else to explain.
    private static let attributeSites = signatureSites.union(.siteAttributeName)

    /// The reference-class bits.
    private static let referenceClasses: TypeEdgeMask = [.implicit, .typeMention, .memberCase, .member]

    /// Whether `row`'s reference comes before `other`'s: file in code point
    /// order, then line, then column.
    static func isEarlier(_ row: CrossCheckFacts.TypeEdge, than other: CrossCheckFacts.TypeEdge) -> Bool {
        let file = row.file ?? ""
        let otherFile = other.file ?? ""
        if file.unicodeScalars.elementsEqual(otherFile.unicodeScalars) == false {
            return CodePointOrder.precedes(file, otherFile)
        }
        return (row.line ?? 0, row.column ?? 0) < (other.line ?? 0, other.column ?? 0)
    }

    /// Whether a foreign extension places the edge with `mask` (rule 11):
    /// every reference is in one, or every plain mention is, and the other
    /// rules have a kind for what is left at home.
    private static func isPlacedAbroad(_ mask: TypeEdgeMask) -> Bool {
        mask.contains(.foreignTarget)
            && (mask.contains(.ownerTarget) == false
                || (mask.contains(.siteForeignPlain) && mask.contains(.sitePlain) == false))
    }

    /// Rules 14, 15, 16, 21, 22 and 27 on `mask`.
    private static func referenceKinds(_ mask: TypeEdgeMask) -> [CrossCheckKind] {
        let mention = mask.contains(.typeMention)
        let sites = mask.intersection(.sites)
        var found: [CrossCheckKind] = []
        if mention, sites == .siteQualifier {
            found.append(.qualifierReference)
        }
        if mention, sites.isEmpty == false, signatureSites.isSuperset(of: sites),
           sites.isDisjoint(with: [.siteSignature, .siteExtensionHead]) == false {
            found.append(.signatureExpression)
        }
        if mention, sites.contains(.siteAttributeName), attributeSites.isSuperset(of: sites) {
            found.append(.attributeName)
        }
        if mention == false, mask.contains(.member) {
            found.append(.inferredReceiver)
        }
        if mention == false, mask.contains(.member) == false, mask.contains(.memberCase) {
            found.append(.implicitMemberCase)
        }
        if mask.intersection(referenceClasses) == .implicit {
            found.append(.implicitOnly)
        }
        return found
    }

    /// Whether `edge` has the edge kind `typealias`.
    private static func isAliasEdge(_ edge: CrossCheckFacts.SyntaxEdge) -> Bool {
        edge.kinds.contains(SyntaxTypeEdge.Kind.typeAlias.rawValue)
    }

    /// Whether every reference credited to `edge` is inside an `#if`; false
    /// when it has none, or they weren't counted.
    private static func isUnderIfConfig(_ edge: CrossCheckFacts.SyntaxEdge) -> Bool {
        edge.references > 0 && edge.conditionalReferences == edge.references
    }

    /// Whether the nominal type `outer` encloses `inner`: one target, the
    /// path of `inner` within `outer`'s, backticks aside (erratum E12), and
    /// `outer` not file-scoped or in `inner`'s file.
    static func encloses(_ outer: NamedKey, _ inner: NamedKey) -> Bool {
        outer.names.count < inner.names.count && outer.key.isGroup == false
            && outer.key.module == inner.key.module
            && (outer.key.typeFile.isEmpty || outer.key.typeFile == inner.key.typeFile)
            && inner.names.starts(with: outer.names)
    }

    /// Compares the type edges (§6.2.3).
    mutating func compareEdges() {
        for row in facts.typeEdges where row.mask.contains(.edge) {
            if let source = row.source {
                indexEdges[EdgeKey(source: source, target: row.target), default: MergedIndexEdge()].add(row)
            }
        }
        for edge in facts.syntaxEdges {
            guard let source = syntaxTypes[edge.source], let target = syntaxTypes[edge.target] else {
                continue
            }
            if source.isTest || target.isTest {
                for module in Set([source, target].filter(\.isTest).map(\.identity.module)) {
                    testEdges[module, default: 0] += 1
                }
                continue
            }
            let key = EdgeKey(source: facts.key(of: edge.source), target: facts.key(of: edge.target))
            syntaxEdges[key, default: []].append(edge)
        }
        agreements[.edges] = indexEdges.keys.filter { syntaxEdges[$0] != nil }.count
        (localOwners, localSurroundings) = localTypeOwners()
        localPlacements = localTypePlacements()
        for (key, merged) in indexEdges where syntaxEdges[key] == nil {
            listIndexEdge(key, merged)
        }
        var aliasSources: [CrossCheckKey: [NamedKey]] = [:]
        for (key, edges) in syntaxEdges where edges.contains(where: Self.isAliasEdge) {
            aliasSources[key.target, default: []].append(NamedKey(key.source))
        }
        for (key, merged) in syntaxEdges where indexEdges[key] == nil {
            let source = NamedKey(key.source)
            let aliased = (aliasSources[key.target] ?? []).contains { Self.encloses($0, source) }
            listSyntaxEdge(key, merged, aliasedOutside: aliased)
        }
    }

    /// Lists each test target's syntax edges (rule 10).
    mutating func listTestModules() {
        for (module, count) in testEdges {
            let detail = CrossCheckItem.TestModule(module: module, syntaxEdges: count)
            add(.testScope, .testModule(detail), key: [.listed(module)], position: [])
        }
    }

    /// The index-only edge `key`'s item.
    private mutating func listIndexEdge(_ key: EdgeKey, _ merged: MergedIndexEdge) {
        let kind = indexEdgeKind(key, mask: merged.mask)
        let detail = CrossCheckIndexEdge(
            source: endpoint(key.source),
            target: endpoint(key.target),
            rows: merged.rows,
            mask: merged.mask.names,
            file: merged.first?.file,
            line: merged.first?.line,
            column: merged.first?.column
        )
        edgeKinds[key] = (.index, kind)
        add(
            kind,
            .indexEdge(detail),
            key: order(of: key.source) + order(of: key.target),
            position: CrossCheckOrder.position(file: detail.file, line: detail.line, column: detail.column)
        )
    }

    /// The syntax-only edge `key`'s item, from its stored edges, its target
    /// class the first one's in identity order (design §6.2), whichever
    /// edge's place it shows; `aliasedOutside` when a type enclosing its source has a `typealias`
    /// edge into its target.
    private mutating func listSyntaxEdge(
        _ key: EdgeKey,
        _ edges: [CrossCheckFacts.SyntaxEdge],
        aliasedOutside: Bool
    ) {
        let merged = edges.sorted { lhs, rhs in
            CodePointOrder.precedes(lhs.source.parts + lhs.target.parts, rhs.source.parts + rhs.target.parts)
        }
        let kinds = Set(merged.flatMap(\.kinds)).sorted(by: CodePointOrder.precedes)
        let aliasOnly = merged.allSatisfy(\.aliasOnly)
        let first = merged.filter { $0.file != nil }.min { lhs, rhs in
            let file = lhs.file ?? ""
            let otherFile = rhs.file ?? ""
            if file.unicodeScalars.elementsEqual(otherFile.unicodeScalars) == false {
                return CodePointOrder.precedes(file, otherFile)
            }
            return (lhs.line ?? 0) < (rhs.line ?? 0)
        }
        let kind = syntaxEdgeKind(key, kinds: kinds, aliased: aliasOnly || aliasedOutside)
            ?? (merged.allSatisfy(Self.isUnderIfConfig) ? .buildConfiguration : .unclassified)
        let detail = CrossCheckSyntaxEdge(
            source: endpoint(key.source),
            target: endpoint(key.target),
            kinds: kinds,
            targetClass: merged.first?.targetClass,
            aliasOnly: aliasOnly,
            references: merged.map(\.references).reduce(0, +),
            file: first?.file,
            line: first?.line
        )
        edgeKinds[key] = (.syntax, kind)
        add(
            kind,
            .syntaxEdge(detail),
            key: order(of: key.source) + order(of: key.target),
            position: CrossCheckOrder.position(file: detail.file, line: detail.line, column: nil)
        )
    }

    /// The kind of an index-only edge with merged mask `mask`: rules 1–5
    /// on both ends, 7 across modules, 11 for references all from a
    /// foreign extension, or plain mentions all from one, 12 for one nesting
    /// family or bit `nested`, 13 for a local type of the source naming the
    /// target, 14 for a
    /// qualifier the only site, 15 for signature and extension-head sites,
    /// 16 for an attribute's name with no plain site, 21, 22 and 27 by
    /// reference class.
    private func indexEdgeKind(_ key: EdgeKey, mask: TypeEdgeMask) -> CrossCheckKind {
        var found = memberKinds(key.source) + memberKinds(key.target)
        if key.source.module != key.target.module {
            found.append(.crossModule)
        }
        if Self.isPlacedAbroad(mask) {
            found.append(.extensionPlacement)
        }
        if shareFamily(key.source, key.target) || mask.contains(.nested) {
            found.append(.nestingFamily)
        }
        if localPlacements.contains(key) {
            found.append(.localTypePlacement)
        }
        found += Self.referenceKinds(mask)
        return CrossCheckKind.first(of: found) ?? .unclassified
    }

    /// The kind of a syntax-only edge: rules 1–5 on both ends, 11 for an
    /// extension group source, 13 for an unshared local source whose
    /// owner's index edge reaches the target, 25 for a `typealias` kind or
    /// alias-only references, or an enclosing type's `typealias` edge into
    /// the target (`aliased` covers the last two); nil when none holds.
    private func syntaxEdgeKind(_ key: EdgeKey, kinds: [String], aliased: Bool) -> CrossCheckKind? {
        var found = memberKinds(key.source) + memberKinds(key.target)
        if key.source.isGroup {
            found.append(.extensionPlacement)
        }
        if isLocalTwin(key) {
            found.append(.localTypePlacement)
        }
        if kinds.contains(SyntaxTypeEdge.Kind.typeAlias.rawValue) || aliased {
            found.append(.typealiasExpansion)
        }
        return CrossCheckKind.first(of: found)
    }
}
