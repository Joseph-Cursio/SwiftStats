//
//  CrossCheckPBT+Model.swift
//  SwiftStatsCoreTests
//
//  The checks `CrossCheckPBT`'s properties and examples share: the set
//  model of design §6.2, written from its words over the reference's
//  facts, not from the product's merges; the comparison with the
//  reference; and the shuffle's. A module value's index side is counted
//  here from the module edges, by the definitions §6.2.2 lists. The models
//  of the items' fields and of the summaries count it too, each in its own
//  code: all three read the same sentences.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// The modules SwiftCodeMetrics' `ceAll` leaves out (§6.2.1).
    static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]

    /// One item as the model and the checks spell it: family, side and
    /// key.
    static func line(_ family: String, _ side: String, _ key: [String]) -> String {
        "\(family) \(side) " + key.joined(separator: " | ")
    }

    /// `members`' parts in code point order, joined, each key spelled as
    /// `spellings` says.
    static func cycleKey(
        _ members: Set<CrossCheckReference.Key>,
        spellings: [CrossCheckReference.Key: CrossCheckReference.Key]
    ) -> [String] {
        let ordered = members.map { (spellings[$0] ?? $0).parts }.sorted { first, second in
            first.lexicographicallyPrecedes(second) { lhs, rhs in
                lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
            }
        }
        return Array(ordered.joined())
    }

    /// The items §6.2 defines on `facts`: each family's one-sided members,
    /// each module value whose sides differ, with both, and each test target
    /// with syntax edges. A key, and a container's description, is written in
    /// the one spelling design erratum E14 gives it.
    static func modelLines(_ facts: CrossCheckReference.Facts) -> [String] {
        typealias Key = CrossCheckReference.Key
        let spellings = CrossCheckReference.spellings(facts)
        let parts = { (key: Key) in (spellings[key] ?? key).parts }
        let compared = facts.syntaxPairs.filter { pair in
            pair.sourceModule != pair.targetModule && implicitModules.contains(pair.targetModule) == false
        }
        let syntaxPairs = Set(compared.map { [$0.sourceModule, $0.targetModule] })
        let indexPairs = Set(facts.moduleEdges.map { [$0.sourceModule, $0.targetModule] })
        var lines = indexPairs.subtracting(syntaxPairs).map { line("modulePairs", "index", $0) }
        lines += syntaxPairs.subtracting(indexPairs).map { line("modulePairs", "syntax", $0) }

        let types = Dictionary(facts.syntaxTypes.map { ($0.identity, $0) }) { first, _ in first }
        var syntaxEdges: Set<[Key]> = []
        var testModules: Set<String> = []
        for edge in facts.syntaxEdges {
            guard let source = types[edge.source], let target = types[edge.target] else {
                continue
            }
            if source.isTest || target.isTest {
                testModules.formUnion([source, target].filter(\.isTest).map(\.identity.key.module))
            } else {
                syntaxEdges.insert([edge.source.key, edge.target.key])
            }
        }
        let indexEdges = Set(facts.typeEdges.compactMap { row in
            row.mask & CrossCheckReference.Mask.edge == 0 ? nil : row.source.map { [$0, row.target] }
        })
        lines += indexEdges.subtracting(syntaxEdges).map { line("edges", "index", parts($0[0]) + parts($0[1])) }
        lines += syntaxEdges.subtracting(indexEdges).map { line("edges", "syntax", parts($0[0]) + parts($0[1])) }

        let nominal = facts.syntaxTypes.filter { $0.identity.key.isGroup == false && $0.isTest == false }
        let production = Set(nominal.map(\.identity.key)).union(facts.indexTypes.map(\.key))
        for target in production {
            let syntax = Set(syntaxEdges.filter { $0[1] == target }.map { $0[0] })
            let rows = facts.typeEdges.filter { row in
                row.target == target && row.mask & CrossCheckReference.Mask.sameTarget != 0
            }
            let owners = Set(rows.compactMap(\.source))
            let containers = Dictionary(grouping: rows.filter { $0.source == nil }) { $0.container ?? "" }.values
                .map { [CrossCheckReference.container(of: $0)] }
            let index = owners.subtracting(syntax).map(parts) + containers
            lines += index.map { line("referrers", "index", parts(target) + $0) }
            lines += syntax.subtracting(owners).map { line("referrers", "syntax", parts(target) + parts($0)) }
        }

        lines += valueLines(facts)
        lines += cycleLines(facts, types: types, spellings: spellings)
        lines += testModules.map { line("testModules", "syntax", [$0]) }
        return lines.sorted()
    }

    /// A module value's two sides as an item's line spells them: the
    /// shortest text that reads back as the same number, so two numbers have
    /// one text only when their bits are equal.
    static func sides(_ syntax: Double?, _ index: Double?) -> [String] {
        [("syntax", syntax), ("index", index)].map { side, number in
            "\(side) " + (number.map { "\($0)" } ?? "none")
        }
    }

    /// The module values §6.2.2 lists on `facts`: each target's whose two
    /// sides' bits differ, nil apart from every number. On the index side
    /// `ceAll` is the distinct modules its edges reach; `cePackage` the
    /// targets its `package` edges reach, less any the facts don't list
    /// (erratum E13); `caDirect` and `caTests` the production and the
    /// test modules with a `package` edge into it; and `instability`
    /// `cePackage / (caDirect + cePackage)`, nil when both are 0. Every
    /// target has stored values (§2.5), so one without them gives no line.
    static func valueLines(_ facts: CrossCheckReference.Facts) -> [String] {
        let tests = facts.targets.filter(\.isTest).map(\.name)
        let scanned = Set(facts.targets.map(\.name))
        let package = facts.moduleEdges.filter(\.isPackage)
        return facts.targets.flatMap { target -> [String] in
            guard let stored = facts.syntaxValues[target.name] else {
                return []
            }
            let reached = Set(facts.moduleEdges.filter { $0.sourceModule == target.name }.map(\.targetModule))
            let reachedPackage = scanned
                .intersection(package.filter { $0.sourceModule == target.name }.map(\.targetModule))
            let importers = Set(package.filter { $0.targetModule == target.name }.map(\.sourceModule))
            let production = importers.subtracting(tests)
            let both = Double(production.count + reachedPackage.count)
            let values: [(name: String, sides: (syntax: Double?, index: Double?))] = [
                ("ceAll", (Double(stored.ceAll), Double(reached.count))),
                ("cePackage", (Double(stored.cePackage), Double(reachedPackage.count))),
                ("caDirect", (Double(stored.caDirect), Double(production.count))),
                ("caTests", (Double(stored.caTests), Double(importers.intersection(tests).count))),
                ("instability", (stored.instability, both == 0 ? nil : Double(reachedPackage.count) / both))
            ]
            return values.filter { $0.sides.syntax?.bitPattern != $0.sides.index?.bitPattern }.map { value in
                line("moduleValues", "-", [target.name, value.name] + sides(value.sides.syntax, value.sides.index))
            }
        }
    }

    /// The cycles §6.2.5 lists on `facts`: each production cycle whose
    /// member keys aren't the other side's, `types` the syntax types by
    /// identity and `spellings` how each key is written.
    static func cycleLines(
        _ facts: CrossCheckReference.Facts,
        types: [CrossCheckReference.Identity: CrossCheckReference.SyntaxType],
        spellings: [CrossCheckReference.Key: CrossCheckReference.Key]
    ) -> [String] {
        let syntaxCycles = Set(facts.syntaxCycles
            .filter { members in
                let held = members.compactMap { types[$0] }
                return held.count == members.count && held.contains(where: \.isTest) == false
            }
            .map { Set($0.map(\.key)) })
        let indexCycles = Set(Dictionary(grouping: facts.indexTypes.filter { $0.cycle != nil }) { $0.cycle ?? 0 }
            .values
            .map { Set($0.map(\.key)) })
        var lines = indexCycles.filter { syntaxCycles.contains($0) == false }.map { cycle in
            line("cycles", "index", cycleKey(cycle, spellings: spellings))
        }
        lines += syntaxCycles.filter { indexCycles.contains($0) == false }.map { cycle in
            line("cycles", "syntax", cycleKey(cycle, spellings: spellings))
        }
        return lines
    }

    /// The lines of `block`'s items, a module value's with its two sides.
    static func productLines(_ block: CrossCheckReport) -> [String] {
        block.items.map { item in
            let listing = CrossCheckListing(item)
            guard case .moduleValue(let value) = item.detail else {
                return line(listing.family, listing.side ?? "-", listing.key)
            }
            return line(listing.family, listing.side ?? "-", listing.key + sides(value.syntax, value.index))
        }
        .sorted()
    }

    /// Records an issue naming the first `limit` lines `expected` holds and
    /// `found` doesn't, and the other way round, as `what`; returns
    /// whether the two are equal, scalar for scalar.
    static func compare(_ found: [String], _ expected: [String], what: String) -> Bool {
        guard CrossCheckListing.areSpelledAlike(found, expected) == false else {
            return true
        }
        let limit = 4
        let lines = [found, expected].map { $0.map(PBTTrace.ascii) }
        let missing = lines[1].filter { lines[0].contains($0) == false }.prefix(limit)
        let extra = lines[0].filter { lines[1].contains($0) == false }.prefix(limit)
        let counts = "\(found.count) found, \(expected.count) expected"
        Issue.record(Comment(rawValue: "\(what): \(counts); missing \(Array(missing)); extra \(Array(extra))"))
        return false
    }

    /// Whether `block`'s items are the model's on `facts`; records an issue
    /// when they aren't.
    static func checkModel(_ facts: CrossCheckReference.Facts, _ block: CrossCheckReport) -> Bool {
        compare(productLines(block), modelLines(facts), what: "items against the set model")
    }

    /// Whether `block`'s items and kinds are the reference's `items`, each
    /// kind one M7b produces, with `counts` tallying them, in the order
    /// `checkOrder` asks; records an issue when they aren't.
    static func checkReference(_ items: [CrossCheckReference.Item], _ block: CrossCheckReport) -> Bool {
        let listed = CrossCheckListing.listings(block)
        let referenced = items.map(CrossCheckListing.init)
        let counted = { (listings: [CrossCheckListing]) in listings.reduce(into: [:]) { $0[$1, default: 0] += 1 } }
        let same = counted(listed) == counted(referenced)
        let found = same ? [] : listed.map(\.description).sorted()
        let expected = same ? [] : referenced.map(\.description).sorted()
        let produced = block.items.allSatisfy { CrossCheckKind.produced.contains($0.kind) }
        let tallied = block.counts.map(\.count).reduce(0, +) == block.items.count
        if produced == false || tallied == false {
            Issue.record("an item's kind isn't produced in M7b, or counts don't tally the items")
        }
        let ordered = checkOrder(listed)
        return compare(found, expected, what: "items and kinds against the reference") && produced && tallied && ordered
    }

    /// Whether `listed`, a block's items, come by family, then by kind in
    /// the reference's list order, then by side, none last (§6.7, whose
    /// order within those is the product's own tests'); records an issue
    /// naming the first pair that doesn't.
    static func checkOrder(_ listed: [CrossCheckListing]) -> Bool {
        let places = listed.map { item in
            [
                CrossCheckReference.Family(rawValue: item.family)?.rank ?? CrossCheckReference.Family.allCases.count,
                CrossCheckReference.Kind(rawValue: item.kind)?.rank ?? CrossCheckReference.Kind.allCases.count,
                item.side.flatMap(CrossCheckReference.Side.init)?.rank ?? CrossCheckReference.Side.allCases.count
            ]
        }
        let stray = places.indices.dropFirst().first { place in
            places[place].lexicographicallyPrecedes(places[place - 1])
        }
        guard let stray else {
            return true
        }
        let pair = listed[(stray - 1)...stray].map(\.description)
        Issue.record(Comment(rawValue: PBTTrace.ascii("items out of family, kind and side order: \(pair)")))
        return false
    }

    /// Whether `moved`, the block of the shuffled facts, is `block`, scalar
    /// for scalar: `==` takes two spellings of one text as equal. Records an
    /// issue when it isn't.
    static func checkShuffle(_ block: CrossCheckReport, _ moved: CrossCheckReport) -> Bool {
        let spelled = [moved, block].map { Array("\($0)".unicodeScalars) }
        guard moved == block, spelled[0] == spelled[1] else {
            let found = CrossCheckListing.listings(moved).map(\.description)
            let expected = CrossCheckListing.listings(block).map(\.description)
            if compare(found, expected, what: "the shuffled facts' items") {
                Issue.record("the shuffled facts' block differs outside the items' listings")
            }
            return false
        }
        return true
    }
}
