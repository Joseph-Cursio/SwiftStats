//
//  CrossCheckPBT+Model.swift
//  SwiftStatsCoreTests
//
//  The checks `CrossCheckPBT`'s properties and examples share: the set
//  model of design §6.2, written from its words over the reference's
//  facts, not from the product's merges; the comparison with the
//  reference; and the shuffle's.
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

    /// `members`' parts in code point order, joined.
    static func cycleKey(_ members: Set<CrossCheckReference.Key>) -> [String] {
        let ordered = members.map(\.parts).sorted { first, second in
            first.lexicographicallyPrecedes(second) { lhs, rhs in
                lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
            }
        }
        return Array(ordered.joined())
    }

    /// The items §6.2 defines on `facts`, but module values: each family's
    /// one-sided members, and each test target with syntax edges.
    static func modelLines(_ facts: CrossCheckReference.Facts) -> [String] {
        typealias Key = CrossCheckReference.Key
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
        lines += indexEdges.subtracting(syntaxEdges).map { line("edges", "index", $0[0].parts + $0[1].parts) }
        lines += syntaxEdges.subtracting(indexEdges).map { line("edges", "syntax", $0[0].parts + $0[1].parts) }

        let nominal = facts.syntaxTypes.filter { $0.identity.key.isGroup == false && $0.isTest == false }
        let production = Set(nominal.map(\.identity.key)).union(facts.indexTypes.map(\.key))
        for target in production {
            let syntax = Set(syntaxEdges.filter { $0[1] == target }.map { $0[0].parts })
            let rows = facts.typeEdges.filter { row in
                row.target == target && row.mask & CrossCheckReference.Mask.sameTarget != 0
            }
            let index = Set(rows.map { row in row.source?.parts ?? [row.container ?? ""] })
            lines += index.subtracting(syntax).map { line("referrers", "index", target.parts + $0) }
            lines += syntax.subtracting(index).map { line("referrers", "syntax", target.parts + $0) }
        }

        lines += cycleLines(facts, types: types)
        lines += testModules.map { line("testModules", "syntax", [$0]) }
        return lines.sorted()
    }

    /// The cycles §6.2.3 lists on `facts`: each production cycle whose
    /// member keys aren't the other side's, `types` the syntax types by
    /// identity.
    static func cycleLines(
        _ facts: CrossCheckReference.Facts,
        types: [CrossCheckReference.Identity: CrossCheckReference.SyntaxType]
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
            line("cycles", "index", cycleKey(cycle))
        }
        lines += syntaxCycles.filter { indexCycles.contains($0) == false }.map { cycle in
            line("cycles", "syntax", cycleKey(cycle))
        }
        return lines
    }

    /// The lines of `block`'s items, but module values.
    static func productLines(_ block: CrossCheckReport) -> [String] {
        CrossCheckListing.listings(block)
            .filter { $0.family != "moduleValues" }
            .map { line($0.family, $0.side ?? "-", $0.key) }
            .sorted()
    }

    /// Records an issue naming the first `limit` lines `expected` holds and
    /// `found` doesn't, and the other way round, as `what`; returns
    /// whether the two are equal.
    static func compare(_ found: [String], _ expected: [String], what: String) -> Bool {
        guard found != expected else {
            return true
        }
        let limit = 4
        let missing = expected.filter { found.contains($0) == false }.prefix(limit)
        let extra = found.filter { expected.contains($0) == false }.prefix(limit)
        let counts = "\(found.count) found, \(expected.count) expected"
        Issue.record(Comment(rawValue: PBTTrace.ascii(
            "\(what): \(counts); missing \(Array(missing)); extra \(Array(extra))"
        )))
        return false
    }

    /// Whether `block`'s items, but module values, are the model's on
    /// `facts`; records an issue when they aren't.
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

    /// Whether `moved`, the block of the shuffled facts, is `block`;
    /// records an issue when it isn't.
    static func checkShuffle(_ block: CrossCheckReport, _ moved: CrossCheckReport) -> Bool {
        guard moved == block else {
            let found = CrossCheckListing.listings(moved).map(\.description)
            let expected = CrossCheckListing.listings(block).map(\.description)
            _ = compare(found, expected, what: "the shuffled facts' items")
            if found == expected {
                Issue.record("the shuffled facts' block differs outside the items' listings")
            }
            return false
        }
        return true
    }
}
