//
//  CrossCheckWorld+Items.swift
//  SwiftStatsCoreTests
//
//  The items a `CrossCheckWorld` must give (M7b PBT round 2), from
//  the kinds its planted causes state and the derivations of
//  `Docs/m7b-design-v2.md` §6.3.1. Causes state the kinds of pairs, edges,
//  test targets and of referrers that come from no edge item; a type's own
//  kind (the list's first five) is stated once, for the type. The rest is
//  derived here and in `+Values` and `+Cycles`.
//
//  An item of several kinds takes the earliest in `listOrder`, which is
//  copied from §6.3's table and not read from the product.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// What each side holds of a family that both have.
    struct Sides<Held: Hashable> {
        /// The syntax side's.
        let syntax: Set<Held>
        /// M7's.
        let index: Set<Held>

        /// How many both have.
        var agreed: Int {
            syntax.intersection(index).count
        }
    }

    /// §6.3's list.
    static let listOrder: [CrossCheckKind] = [
        .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared,
        .crossModuleCycle, .crossModule, .systemModule, .reexport, .testScope,
        .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference, .signatureExpression,
        .attributeName, .ownerlessReferrer, .nestedFunctionCall, .localTypeConstructor, .labels,
        .inferredReceiver, .implicitMemberCase, .overloadMerge, .receiverSplit, .typealiasExpansion,
        .callableValue, .implicitOnly, .unindexedSymbol, .unclassified
    ]

    /// The modules whose imports aren't compared (§6.2).
    static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]

    /// The modules the toolchain implies, which no unit records (erratum E8).
    static let toolchainModules = ["SwiftShims", "Builtin"]

    /// Every item the world must give, with its kind.
    var items: [CrossCheckSlot: CrossCheckKind] {
        answer.items
    }

    /// The agreements per family with no cause planted: the world's sizes.
    var agreements: [CrossCheckFamily: Int] {
        answer.agreements
    }

    /// The items and the agreements, over one reading of what each side
    /// holds.
    var answer: (items: [CrossCheckSlot: CrossCheckKind], agreements: [CrossCheckFamily: Int]) {
        let (pairs, edges, referrers, cycles) = (pairSides, edgeSides, referrerSides, comparedCycles)
        let edgeItems = oneSided(.edges, edges)
        let values = valueItems(pairs)
        let found = [
            oneSided(.modulePairs, pairs), edgeItems, testItems, values, oneSided(.referrers, referrers),
            cycleItems(cycles, edges, edgeItems)
        ]
        .reduce(into: [:]) { $0.merge($1) { first, _ in first } }
        let agreed: [CrossCheckFamily: Int] = [
            .modulePairs: pairs.agreed,
            .moduleValues: targets.count * Self.valueNames.count - values.count,
            .edges: edges.agreed,
            .referrers: referrers.agreed,
            .cycles: cycles.agreed
        ]
        return (found, agreed)
    }

    /// The one-sided pairs, edges and referrers no cause accounts for, and
    /// the stated kinds of items that aren't there: both empty when each
    /// cause states exactly what it changes.
    var unaccounted: [String] {
        let given = items
        let sided = given.filter { $0.key.family != .moduleValues && $0.key.family != .cycles }
        let silent = sided.keys.filter { candidates(for: $0).isEmpty }
        let idle = stated.keys.filter { given[$0] == nil }
        return (silent.map { "no cause: \($0)" } + idle.map { "no item: \($0)" }).sorted()
    }

    /// The syntax pairs left out: self pairs, then implicit modules' ones.
    var excluded: [Int] {
        let selfPairs = imports.count { $0.fromModule == $0.toModule }
        return [selfPairs, imports.count { Self.implicitModules.contains($0.toModule) }]
    }

    /// The syntax side's compared pairs (§6.2 1).
    var syntaxPairs: Set<Arrow> {
        Set(
            imports
                .filter { $0.fromModule != $0.toModule && Self.implicitModules.contains($0.toModule) == false }
                .map { Arrow(source: $0.fromModule, target: $0.toModule) }
        )
    }

    /// M7's pairs.
    var indexPairs: Set<Arrow> {
        Set(moduleEdges.map { Arrow(source: $0.fromModule, target: $0.toModule) })
    }

    /// Each side's pairs.
    var pairSides: Sides<Arrow> {
        Sides(syntax: syntaxPairs, index: indexPairs)
    }

    /// Each side's edges.
    private var edgeSides: Sides<Arrow> {
        Sides(syntax: syntaxArrows, index: indexArrows)
    }

    /// The test targets with syntax edges (§6.2 3).
    private var testItems: [CrossCheckSlot: CrossCheckKind] {
        let tests = testTargets
        let named = Set(syntaxEdges.flatMap { [$0.source.module, $0.target.module] }).intersection(tests)
        return classed(named.map { CrossCheckSlot(.testModules, .syntax, [$0]) })
    }

    /// Each side's referrers, as (referenced type, referrer) (§6.2 4): the
    /// syntax edges' sources, and M7's rows from the type's own target.
    private var referrerSides: Sides<Arrow> {
        let labels = labelsByUSR
        let rows = indexLinks.filter { $0.mask.contains(.sameTarget) }.compactMap { row -> Arrow? in
            guard let target = labels[row.target], let source = row.source.map({ labels[$0] }) ?? row.container else {
                return nil
            }
            return Arrow(source: target, target: source)
        }
        return Sides(syntax: Set(syntaxArrows.map { Arrow(source: $0.target, target: $0.source) }), index: Set(rows))
    }

    /// The earliest of `kinds` in the list; nil when there are none.
    static func earliest(_ kinds: [CrossCheckKind]) -> CrossCheckKind? {
        listOrder.first(where: kinds.contains)
    }

    /// The items of `family` for what only one of `sides` has.
    func oneSided(_ family: CrossCheckFamily, _ sides: Sides<Arrow>) -> [CrossCheckSlot: CrossCheckKind] {
        let left = sides.syntax.subtracting(sides.index)
            .map { CrossCheckSlot(family, .syntax, [$0.source, $0.target]) }
        let right = sides.index.subtracting(sides.syntax)
            .map { CrossCheckSlot(family, .index, [$0.source, $0.target]) }
        return classed(left + right)
    }

    /// Each of `slots` with its kind.
    private func classed(_ slots: [CrossCheckSlot]) -> [CrossCheckSlot: CrossCheckKind] {
        Dictionary(
            uniqueKeysWithValues: slots.map { ($0, Self.earliest(candidates(for: $0)) ?? .unclassified) }
        )
    }

    /// The kinds the causes give the item at `slot`. For an edge these are
    /// the ones stated for it and its two types' own.
    private func candidates(for slot: CrossCheckSlot) -> [CrossCheckKind] {
        let own = stated[slot] ?? []
        switch slot.family {
        case .edges:
            return own + slot.key.flatMap { typeKinds[$0] ?? [] }

        case .referrers:
            return own + referrerKinds(slot)

        default:
            return own
        }
    }

    /// The kinds §6.3.1 derives for the referrer at `slot`. An index-only
    /// one has its two types' own and its edge item's; a syntax-only one the
    /// first there is of the referenced type's own, the extension group's
    /// and its edge item's.
    private func referrerKinds(_ slot: CrossCheckSlot) -> [CrossCheckKind] {
        let referenced = typeKinds[slot.key[0]] ?? []
        let edge = CrossCheckSlot(.edges, slot.side, slot.key.reversed())
        let fromEdge = (stated[edge] ?? []) + (typeKinds[slot.key[1]] ?? [])
        guard slot.side == .syntax else {
            return referenced + fromEdge
        }
        if referenced.isEmpty == false {
            return referenced
        }
        return slot.key[1].hasSuffix("+") ? [.extensionPlacement] : fromEdge
    }
}
