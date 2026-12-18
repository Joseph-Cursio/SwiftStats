//
//  CrossCheckShape+Values.swift
//  SwiftStatsCoreTests
//
//  The cross-check's module values (M7b PBT round 2, R2.14): both sides of
//  each, as design §6.2.2 derives them, and §6.3.1's arithmetic over the
//  one-sided pairs that feed each one. Written from those two sections
//  alone (see `CrossCheckShape.swift`).
//
//  - A value is one of a target with stored syntax values. §2.5 gives
//    every target some, so a target without them, which only hand-built
//    facts have, has nothing to compare.
//  - The index side reads the module edges: `ceAll` counts a module's
//    distinct `to`, `cePackage` its `package` edges to a scanned target,
//    one the facts list, and `caDirect` and `caTests` the production and
//    test modules with a `package` edge into it. Both sides are `Double`s,
//    equal when their bits are, and two nil instabilities are equal.
//  - The `to` of a pair that feeds `cePackage` is a scanned target too. The
//    package may have others, with no Swift source, and M7 gives an edge to
//    one the kind `package`; neither side counts it (erratum E13).
//  - The item "lists them in `explainedBy`": them is the feeding pair
//    items of a value that is classed, the case that sentence is in. The
//    next one gives the other case, "the value item is `unclassified`", and
//    names no list: such a value's pairs don't explain it, so its
//    `explainedBy` is empty. §6.3.1 gives the list no order, so it is a set
//    here, and a feeding item's own kind is the caller's to read.
//

/// The module values and what feeds them.
extension CrossCheckShape {
    /// An entry of `explainedBy`: a pair only one side has.
    struct Feed: Hashable, Sendable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
        /// The side that has it.
        let side: String
    }

    /// A target's value on both sides.
    struct Value: Hashable, Sendable {
        /// The target.
        let module: String
        /// The value's name.
        let name: String
        /// The syntax side's; nil only for an instability.
        let syntax: Double?
        /// The index side's; nil only for an instability.
        let index: Double?
        /// The one-sided pairs that feed it.
        let feeds: Set<Feed>
        /// Whether some pair feeds it and the pairs give the whole
        /// difference (§6.3.1). An item for which this is false is
        /// `unclassified`.
        let explained: Bool

        /// Whether the sides are equal, so that it is no item.
        var agrees: Bool {
            syntax?.bitPattern == index?.bitPattern
        }

        /// Its item's `explainedBy`, when the items of the pairs `open` are
        /// `unclassified`: its feeding pairs when it is classed, else none.
        func explainedBy(open: Set<Feed>) -> Set<Feed> {
            isClassed(open: open) ? feeds : []
        }

        /// Whether its item has a kind of §6.3's list (§6.3.1): the pairs
        /// give the whole difference, and none of them is in `open`.
        func isClassed(open: Set<Feed>) -> Bool {
            explained && feeds.isDisjoint(with: open)
        }
    }

    /// The counts design §6.2.2 derives from the module edges.
    private struct IndexCounts {
        /// `ceAll`.
        let ceAll: Int
        /// `cePackage`.
        let cePackage: Int
        /// `caDirect`.
        let caDirect: Int
        /// `caTests`.
        let caTests: Int

        /// `instability`, nil when both its parts are 0.
        var instability: Double? {
            let total = caDirect + cePackage
            return total == 0 ? nil : Double(cePackage) / Double(total)
        }

        /// The counts of `module` in a package whose scanned targets are
        /// `scanned`, the test ones `tests`.
        init(
            _ module: String,
            edges: [CrossCheckReference.ModuleEdge],
            scanned: Set<String>,
            tests: Set<String>
        ) {
            let outgoing = edges.filter { $0.sourceModule == module }
            let importers = Set(edges.filter { $0.isPackage && $0.targetModule == module }.map(\.sourceModule))
            ceAll = Set(outgoing.map(\.targetModule)).count
            cePackage = outgoing.count { $0.isPackage && scanned.contains($0.targetModule) }
            caDirect = importers.subtracting(tests).count
            caTests = importers.intersection(tests).count
        }
    }

    /// The values' names, in design §6.6's order.
    static let valueList = ["ceAll", "cePackage", "caDirect", "caTests", "instability"]

    /// Every target's five values, in the facts' order of targets.
    static func moduleValues(_ facts: CrossCheckReference.Facts) -> [Value] {
        let feeds = oneSidedPairs(facts)
        let tests = testTargets(facts)
        let scanned = Set(facts.targets.map(\.name))
        return facts.targets.flatMap { target -> [Value] in
            guard let syntax = facts.syntaxValues[target.name] else {
                return []
            }
            let name = target.name
            let index = IndexCounts(name, edges: facts.moduleEdges, scanned: scanned, tests: tests)
            let outgoing = feeds.filter { $0.source == name }
            let incoming = feeds.filter { $0.target == name }
            let toScanned = outgoing.filter { scanned.contains($0.target) }
            let fromTests = incoming.filter { tests.contains($0.source) }
            let cePackage = count(name, "cePackage", (syntax.cePackage, index.cePackage), fedBy: toScanned)
            let fromProduction = incoming.subtracting(fromTests)
            let caDirect = count(name, "caDirect", (syntax.caDirect, index.caDirect), fedBy: fromProduction)
            return [
                count(name, "ceAll", (syntax.ceAll, index.ceAll), fedBy: outgoing),
                cePackage,
                caDirect,
                count(name, "caTests", (syntax.caTests, index.caTests), fedBy: fromTests),
                instability(name, sides: (syntax.instability, index.instability), parts: [cePackage, caDirect])
            ]
        }
    }

    /// The pairs one side has, each with that side (§6.2.1).
    private static func oneSidedPairs(_ facts: CrossCheckReference.Facts) -> Set<Feed> {
        let syntax = syntaxPairs(facts)
        let index = indexPairs(facts)
        let syntaxOnly = syntax.subtracting(index).map { Feed(source: $0.source, target: $0.target, side: "syntax") }
        let indexOnly = index.subtracting(syntax).map { Feed(source: $0.source, target: $0.target, side: "index") }
        return Set(syntaxOnly + indexOnly)
    }

    /// A count of `module` with its feeding pairs: explained when syntax
    /// less index is the syntax-only ones less the index-only ones
    /// (§6.3.1).
    private static func count(
        _ module: String,
        _ name: String,
        _ sides: (syntax: Int, index: Int),
        fedBy feeds: Set<Feed>
    ) -> Value {
        let syntaxOnly = feeds.count { $0.side == "syntax" }
        let indexOnly = feeds.count - syntaxOnly
        return Value(
            module: module,
            name: name,
            syntax: Double(sides.syntax),
            index: Double(sides.index),
            feeds: feeds,
            explained: feeds.isEmpty == false && sides.syntax - sides.index == syntaxOnly - indexOnly
        )
    }

    /// The instability of `module`, from its `cePackage` and `caDirect`: fed
    /// by what feeds those of the two that are items, and explained when
    /// each is equal or explained (§6.3.1).
    private static func instability(
        _ module: String,
        sides: (syntax: Double?, index: Double?),
        parts: [Value]
    ) -> Value {
        let items = parts.filter { $0.agrees == false }
        return Value(
            module: module,
            name: "instability",
            syntax: sides.syntax,
            index: sides.index,
            feeds: Set(items.flatMap(\.feeds)),
            explained: items.isEmpty == false && items.allSatisfy(\.explained)
        )
    }
}
