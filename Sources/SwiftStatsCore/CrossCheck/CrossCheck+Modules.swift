//
//  CrossCheck+Modules.swift
//  SwiftStatsCore
//
//  The module families of the cross-check (M7b, design §6.2.1–§6.2.2,
//  §6.3, §6.3.1). Module pairs: the syntax side's import pairs less self
//  pairs and pairs to the modules `ceAll` leaves out (counted in
//  `excluded`), against M7's module edges of both kinds; a pair on one
//  side is an item, kind `pluginTarget` for a plugin target's,
//  `reexport` for an index pair no file imports, `buildConfiguration` for
//  a syntax pair only conditional imports make and that names no system
//  module, `systemModule` for one that does or that names a module the
//  toolchain implies and the index never records (`SwiftShims`,
//  `Builtin`; design errata E8 and E9: such a pair is `systemModule` even
//  when its imports are all conditional). Module values: each target's
//  `ceAll`, `cePackage`, `caDirect`, `caTests` and instability, the index
//  side's derived from its module edges with SwiftCodeMetrics'
//  definitions, `cePackage` counting only edges to a scanned target
//  (design erratum E13); a count that differs is classed only when the
//  one-sided pairs feeding it explain the whole difference, with the first
//  of their kinds, and instability when its `cePackage` and `caDirect`
//  items are classed; otherwise `unclassified`.
//

extension CrossCheck {
    /// A module pair.
    private struct Pair: Hashable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
    }

    /// The module value that is a ratio, `cePackage / (cePackage + caDirect)`.
    static let ratioValue = "instability"
    /// The compared module values, in their order.
    private static let values = ["ceAll", "cePackage", "caDirect", "caTests", ratioValue]

    /// `items` as explanations, once each, by importing target, imported
    /// module and side.
    private static func explanations(_ items: [PairItem]) -> [CrossCheckExplanation] {
        let distinct = Set(items.map { item in
            CrossCheckExplanation(fromModule: item.fromModule, toModule: item.toModule, side: item.side)
        })
        let key = { (item: CrossCheckExplanation) in
            CrossCheckOrder.listed([item.fromModule, item.toModule]) + [.number(CrossCheckSide.rank(item.side))]
        }
        return distinct.sorted { CrossCheckOrder.precedes(key($0), key($1)) }
    }

    /// Compares the module pairs (§6.2.1).
    mutating func comparePairs() {
        var syntax: [Pair: SyntaxModuleEdge] = [:]
        var selfPairs = 0
        var implicitPairs = 0
        for pair in facts.syntaxPairs {
            if pair.fromModule == pair.toModule {
                selfPairs += 1
            } else if Self.implicitModules.contains(pair.toModule) {
                implicitPairs += 1
            } else {
                syntax[Pair(source: pair.fromModule, target: pair.toModule)] = pair
            }
        }
        excluded = CrossCheckReport.Excluded(selfPairs: selfPairs, implicitModulePairs: implicitPairs)
        let index = Dictionary(facts.moduleEdges.map { (Pair(source: $0.fromModule, target: $0.toModule), $0) }) { $1 }
        agreements[.modulePairs] = syntax.keys.filter { index[$0] != nil }.count
        for (pair, edge) in index where syntax[pair] == nil {
            let kind: CrossCheckKind = isPlugin(pair.source) || isPlugin(pair.target)
                ? .pluginTarget
                : (edge.files == 0 ? .reexport : .unclassified)
            let detail = CrossCheckItem.IndexPair(
                fromModule: pair.source,
                toModule: pair.target,
                edgeKind: edge.kind.rawValue,
                references: edge.references,
                files: edge.files
            )
            pairItems.append(PairItem(fromModule: pair.source, toModule: pair.target, side: .index, kind: kind))
            add(kind, .indexPair(detail), key: CrossCheckOrder.listed([pair.source, pair.target]), position: [])
        }
        let system = Set(facts.systemModules.map { Pair(source: $0.module, target: $0.systemModule) })
        for (pair, edge) in syntax where index[pair] == nil {
            let kind = syntaxPairKind(pair, edge: edge, isSystem: system.contains(pair))
            let detail = CrossCheckItem.SyntaxPair(
                fromModule: pair.source,
                toModule: pair.target,
                facts: edge.facts,
                conditionalFacts: edge.conditionalFacts,
                exportedFacts: edge.exportedFacts,
                conditions: edge.conditions,
                files: edge.files
            )
            pairItems.append(PairItem(fromModule: pair.source, toModule: pair.target, side: .syntax, kind: kind))
            add(kind, .syntaxPair(detail), key: CrossCheckOrder.listed([pair.source, pair.target]), position: [])
        }
    }

    /// Compares each target's module values (§6.2.2, §6.3.1).
    mutating func compareValues() {
        for target in facts.targets {
            let stored = facts.moduleValues[target.name]
            let mine: [Double?] = [
                stored.map { Double($0.ceAll) },
                stored.map { Double($0.cePackage) },
                stored.map { Double($0.caDirect) },
                stored.map { Double($0.caTests) },
                stored?.instability
            ]
            let theirs = indexValues(of: target.name)
            var classed: [String: (kind: CrossCheckKind, feeding: [PairItem])] = [:]
            for (place, name) in Self.values.enumerated() {
                let isRatio = name == Self.ratioValue
                let same = mine[place]?.bitPattern == theirs[place]?.bitPattern
                let equal = same && (isRatio || mine[place] != nil)
                if equal {
                    agreements[.moduleValues, default: 0] += 1
                    continue
                }
                let found = isRatio
                    ? ratioKind(classed)
                    : valueKind(of: target.name, name, syntax: mine[place], index: theirs[place])
                classed[name] = found
                let detail = CrossCheckItem.ModuleValue(
                    module: target.name,
                    value: name,
                    syntax: mine[place],
                    index: theirs[place],
                    explainedBy: found.kind == .unclassified ? [] : Self.explanations(found.feeding)
                )
                add(found.kind, .moduleValue(detail), key: [.listed(target.name), .number(place)], position: [])
            }
        }
    }

    /// The kind of the syntax-only pair `pair`: rule 1 when only
    /// conditional imports make it and it names neither a system module
    /// nor a module the toolchain implies that no target is named, then
    /// rule 2, then rule 8 for either of those. The index records a
    /// toolchain-implied module under no branch, active or not, so rule 8
    /// explains such a pair without `#if` being evaluated (design erratum
    /// E9).
    private func syntaxPairKind(_ pair: Pair, edge: SyntaxModuleEdge, isSystem: Bool) -> CrossCheckKind {
        let implied = Self.toolchainModules.contains(pair.target) && targets[pair.target] == nil
        if edge.conditionalFacts == edge.facts, isSystem == false, implied == false {
            return .buildConfiguration
        }
        if isPlugin(pair.source) || isPlugin(pair.target) {
            return .pluginTarget
        }
        return isSystem || implied ? .systemModule : .unclassified
    }

    /// `module`'s values on the index side, in `values`' order: distinct
    /// modules its edges reach, of both kinds, and by `package` edges to a
    /// scanned target, so not to one with no Swift source (design erratum
    /// E13); production and test targets with a `package` edge into it; and
    /// `cePackage / (caDirect + cePackage)`, nil when both are 0.
    private func indexValues(of module: String) -> [Double?] {
        let out = facts.moduleEdges.filter { $0.fromModule == module }
        let into = facts.moduleEdges.filter { $0.toModule == module && $0.kind == .package }
        let ceAll = Set(out.map(\.toModule)).count
        let cePackage = Set(out.filter { $0.kind == .package && targets[$0.toModule] != nil }.map(\.toModule)).count
        let caDirect = Set(into.filter { isTest($0.fromModule) == false }.map(\.fromModule)).count
        let caTests = Set(into.filter { isTest($0.fromModule) }.map(\.fromModule)).count
        let total = caDirect + cePackage
        let instability = total == 0 ? nil : Double(cePackage) / Double(total)
        return [Double(ceAll), Double(cePackage), Double(caDirect), Double(caTests), instability]
    }

    /// The one-sided pair items feeding `module`'s `value`: its outgoing
    /// pairs for `ceAll`, those to a target for `cePackage`, its incoming
    /// pairs from production or test targets for `caDirect` and `caTests`.
    private func feeding(_ module: String, _ value: String) -> [PairItem] {
        switch value {
        case "ceAll":
            return pairItems.filter { $0.fromModule == module }
        case "cePackage":
            return pairItems.filter { $0.fromModule == module && targets[$0.toModule] != nil }
        default:
            let wantsTests = value == "caTests"
            return pairItems.filter { item in
                item.toModule == module && targets[item.fromModule] != nil && isTest(item.fromModule) == wantsTests
            }
        }
    }

    /// The kind of `module`'s differing count `value`: the first of the
    /// feeding pairs' kinds when they explain the whole difference and
    /// none is unclassified; `unclassified` otherwise.
    private func valueKind(
        of module: String,
        _ value: String,
        syntax: Double?,
        index: Double?
    ) -> (kind: CrossCheckKind, feeding: [PairItem]) {
        let feeding = feeding(module, value)
        guard let syntax, let index, feeding.isEmpty == false else {
            return (.unclassified, feeding)
        }
        let explained = feeding.filter { $0.side == .syntax }.count - feeding.filter { $0.side == .index }.count
        let kinds = feeding.map(\.kind)
        guard Int(syntax) - Int(index) == explained, kinds.contains(.unclassified) == false else {
            return (.unclassified, feeding)
        }
        return (CrossCheckKind.first(of: kinds) ?? .unclassified, feeding)
    }

    /// The kind of a differing instability: the first of its `cePackage`
    /// and `caDirect` items' kinds when there is one and none is
    /// unclassified.
    private func ratioKind(
        _ classed: [String: (kind: CrossCheckKind, feeding: [PairItem])]
    ) -> (kind: CrossCheckKind, feeding: [PairItem]) {
        let parts = ["cePackage", "caDirect"].compactMap { classed[$0] }
        let feeding = parts.flatMap(\.feeding)
        let kinds = parts.map(\.kind)
        guard kinds.isEmpty == false, kinds.contains(.unclassified) == false else {
            return (.unclassified, feeding)
        }
        return (CrossCheckKind.first(of: kinds) ?? .unclassified, feeding)
    }
}
