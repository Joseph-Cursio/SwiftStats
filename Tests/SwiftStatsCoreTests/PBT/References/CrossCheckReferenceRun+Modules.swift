//
//  CrossCheckReferenceRun+Modules.swift
//  SwiftStatsCoreTests
//
//  Design §6.2.1–§6.2.2: module pairs, with rules 1, 2, 8 and 9 (rule 8
//  also for an import of `SwiftShims` or `Builtin` when no target has that
//  name, conditional or not, and rule 1 not for it: design errata E8 and
//  E9), and the
//  module values, with §6.3.1's arithmetic. A value is classed only when
//  the one-sided pairs that feed it explain its whole difference:
//  syntax − index = (syntax-only feeding pairs) − (index-only feeding pairs).
//  `instability` is classed when its `cePackage` and `caDirect` are each
//  equal or classed, and one of them is an item (reading 83).
//

/// Module pairs and module values.
extension CrossCheckReferenceRun {
    /// A module pair: from and to.
    struct PairKey: Hashable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
    }

    /// A one-sided pair, with its item.
    struct PairItem {
        /// Its pair.
        let pair: PairKey
        /// Its item.
        let item: Item
    }

    /// The module pair items.
    func pairItems() -> [PairItem] {
        var syntax: [PairKey: CrossCheckReference.SyntaxPair] = [:]
        for pair in facts.syntaxPairs where pair.sourceModule != pair.targetModule
            && !Self.implicitModules.contains(pair.targetModule) {
            syntax[PairKey(source: pair.sourceModule, target: pair.targetModule)] = pair
        }
        let keyed = facts.moduleEdges.map { (PairKey(source: $0.sourceModule, target: $0.targetModule), $0) }
        let index = Dictionary(keyed) { first, _ in first }
        let system = Set(facts.systemModules.map { PairKey(source: $0.module, target: $0.systemModule) })
        var found: [PairItem] = []
        for (pair, edge) in index where syntax[pair] == nil {
            let rules: [(applies: Bool, kind: Kind)] = [
                (isPlugin(pair.source) || isPlugin(pair.target), .pluginTarget),
                (edge.files == 0, .reexport)
            ]
            let kind = Kind.first(of: rules.filter(\.applies).map(\.kind))
            found.append(PairItem(pair: pair, item: item(.modulePairs, .index, kind, [pair.source, pair.target])))
        }
        for (pair, facts) in syntax where index[pair] == nil {
            let implied = Self.toolchainModules.contains(pair.target) && targets[pair.target] == nil
            let rules: [(applies: Bool, kind: Kind)] = [
                (facts.conditionalFacts == facts.facts && !system.contains(pair) && !implied, .buildConfiguration),
                (isPlugin(pair.source) || isPlugin(pair.target), .pluginTarget),
                (system.contains(pair) || implied, .systemModule)
            ]
            let kind = Kind.first(of: rules.filter(\.applies).map(\.kind))
            found.append(PairItem(pair: pair, item: item(.modulePairs, .syntax, kind, [pair.source, pair.target])))
        }
        return found
    }

    /// The index side's module values of `module`, with SwiftCodeMetrics'
    /// definitions over `moduleEdge` (design §6.2.2): `cePackage` counts the
    /// `package` edges to a target of the facts (design erratum E13).
    func indexValues(of module: String) -> CrossCheckReference.ModuleValues {
        let outgoing = facts.moduleEdges.filter { $0.sourceModule == module }
        let incoming = facts.moduleEdges.filter { $0.targetModule == module && $0.isPackage }
        let reached = outgoing.filter { $0.isPackage && targets[$0.targetModule] != nil }
        let cePackage = Set(reached.map(\.targetModule)).count
        let caDirect = Set(incoming.filter { !isTest($0.sourceModule) }.map(\.sourceModule)).count
        let total = caDirect + cePackage
        return CrossCheckReference.ModuleValues(
            ceAll: Set(outgoing.map(\.targetModule)).count,
            cePackage: cePackage,
            caDirect: caDirect,
            caTests: Set(incoming.filter { isTest($0.sourceModule) }.map(\.sourceModule)).count,
            instability: total == 0 ? nil : Double(cePackage) / Double(total)
        )
    }

    /// The pair items that feed `value` of `module` (design §6.3.1).
    func feeding(_ value: String, of module: String, pairs: [PairItem]) -> [PairItem] {
        switch value {
        case "ceAll":
            return pairs.filter { $0.pair.source == module }

        case "cePackage":
            return pairs.filter { $0.pair.source == module && targets[$0.pair.target] != nil }

        default:
            let tests = value == "caTests"
            return pairs.filter { entry in
                entry.pair.target == module && targets[entry.pair.source] != nil && isTest(entry.pair.source) == tests
            }
        }
    }

    /// The kind of a differing count, by the arithmetic of design §6.3.1.
    func countKind(_ value: String, of module: String, sides: (syntax: Int?, index: Int), pairs: [PairItem]) -> Kind {
        let feeding = feeding(value, of: module, pairs: pairs)
        let index = sides.index
        guard let syntax = sides.syntax, !feeding.isEmpty else {
            return .unclassified
        }
        let kinds = feeding.map(\.item.kind)
        let syntaxOnly = feeding.filter { $0.item.side == .syntax }.count
        let explained = syntax - index == syntaxOnly - (feeding.count - syntaxOnly)
        return explained && !kinds.contains(.unclassified) ? Kind.first(of: kinds) : .unclassified
    }

    /// The module value items.
    func valueItems(pairs: [PairItem]) -> [Item] {
        var found: [Item] = []
        for target in facts.targets {
            let stored = facts.syntaxValues[target.name]
            let index = indexValues(of: target.name)
            let counts: [(name: String, value: KeyPath<CrossCheckReference.ModuleValues, Int>)] = [
                ("ceAll", \.ceAll), ("cePackage", \.cePackage), ("caDirect", \.caDirect), ("caTests", \.caTests)
            ]
            var kinds: [String: Kind] = [:]
            for count in counts where stored?[keyPath: count.value] != index[keyPath: count.value] {
                let sides = (syntax: stored?[keyPath: count.value], index: index[keyPath: count.value])
                let kind = countKind(count.name, of: target.name, sides: sides, pairs: pairs)
                kinds[count.name] = kind
                found.append(item(.moduleValues, nil, kind, [target.name, count.name]))
            }
            if stored?.instability?.bitPattern != index.instability?.bitPattern {
                let parts = ["cePackage", "caDirect"].compactMap { kinds[$0] }
                let kind = parts.isEmpty || parts.contains(.unclassified) ? Kind.unclassified : Kind.first(of: parts)
                found.append(item(.moduleValues, nil, kind, [target.name, "instability"]))
            }
        }
        return found
    }
}
