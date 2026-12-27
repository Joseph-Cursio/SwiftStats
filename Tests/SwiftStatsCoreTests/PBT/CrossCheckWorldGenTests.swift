//
//  CrossCheckWorldGenTests.swift
//  SwiftStatsCoreTests
//
//  The census of `CrossCheckWorldGen`, and what its draws must be: 1,000
//  from a fixed seed for each family group of causes. The cross-check itself
//  is never called here: these tests are about the worlds it will be given
//  and what is expected of it.
//
//  `+Counts` holds the counts, and `+Worlds` two worlds written out and the
//  checks that a scan could give what is drawn.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The generator of worlds with planted causes.
@Suite("Cross-check worlds generator")
struct CrossCheckWorldGenTests {
    /// How many draws a census counts.
    private static let drawCount = 1_000
    /// How many of them the digest of the descriptions is of.
    private static let digestCount = 100
    /// D14's margin over the chance that a label stays silent.
    private static let margin = 1.5
    /// The chance D14 allows a label to stay silent in a run.
    private static let silence = 1e-6
    /// How many draws each of `leastShown` was counted in.
    private static let rateDraws = 50_000
    /// How many standard deviations below its rate a count may be.
    private static let spread = 3.0
    /// FNV-1a's two numbers.
    private static let digestStart: UInt64 = 0xCBF2_9CE4_8422_2325
    private static let digestFactor: UInt64 = 0x100_0000_01B3

    /// The census draws of each group, or the error that ended them.
    private static let drawn = Dictionary(
        uniqueKeysWithValues: CrossCheckCause.Group.allCases.map { group in
            (group, Result { try draws(of: group, count: drawCount) })
        }
    )

    /// The census draws of `group`.
    static func census(_ group: CrossCheckCause.Group) throws -> [CrossCheckPlanting] {
        try drawn[group]?.get() ?? []
    }

    /// The first `count` draws of `group` from the census seed. Throws when
    /// one is dropped because a cause has no place.
    private static func draws(of group: CrossCheckCause.Group, count: Int) throws -> [CrossCheckPlanting] {
        var generator = Xoshiro(seed: (1, 2, 3, 4))
        return try (0..<count).map { _ in
            switch group {
            case .cycles:
                try CrossCheckWorldGen.cycleCases.run(using: &generator, limit: 0).planting

            case .edges:
                try CrossCheckWorldGen.edgeCases.run(using: &generator, limit: 0).planting

            case .locals:
                try CrossCheckWorldGen.localCases.run(using: &generator, limit: 0).planting

            case .modules:
                try CrossCheckWorldGen.moduleCases.run(using: &generator, limit: 0).planting
            }
        }
    }

    /// The runs a property over `group` makes.
    private static func runs(_ group: CrossCheckCause.Group) -> Int {
        switch group {
        case .cycles:
            CrossCheckWorldGen.cycleRuns

        case .edges:
            CrossCheckWorldGen.edgeRuns

        case .locals:
            CrossCheckWorldGen.localRuns

        case .modules:
            CrossCheckWorldGen.moduleRuns
        }
    }

    /// The counts pinned for `group`, by label.
    private static func pinned(_ group: CrossCheckCause.Group) -> [String: Int] {
        table(sharedCounts + "\n" + (groupCounts[group] ?? ""))
    }

    /// The counts on the lines of `text`, by label.
    private static func table(_ text: String) -> [String: Int] {
        let pairs = text.split(separator: "\n").compactMap { line -> (String, Int)? in
            guard let mark = line.lastIndex(of: ":"), let count = Int(line[mark...].dropFirst(2)) else {
                return nil
            }
            return (String(line[..<mark]), count)
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }

    /// Whether a label that `shown` of `rateDraws` draws have is common enough
    /// for a property of `runs` runs that requires it.
    static func clears(_ shown: Int, runs: Int) -> Bool {
        let share = 1 - pow(silence, 1 / Double(runs))
        return Double(shown) / Double(rateDraws) >= share * margin
    }

    /// The least count of a label in `draws` draws that agrees with `shown`
    /// of `rateDraws`.
    static func leastCount(_ shown: Int, in draws: Int) -> Double {
        let expected = Double(shown) * Double(draws) / Double(rateDraws)
        return expected - spread * expected.squareRoot()
    }

    /// How many of `plantings` have each label.
    private static func counts(_ plantings: [CrossCheckPlanting]) -> [String: Int] {
        Dictionary(grouping: plantings.flatMap { CrossCheckWorldGen.labels($0) }, by: \.self).mapValues(\.count)
    }

    /// The `items` but the module values, a line each without digits, sorted.
    private static func unnumbered(_ items: [CrossCheckSlot: CrossCheckKind]) -> [String] {
        items.filter { $0.key.family != .moduleValues }
            .map { "\($0.key): \($0.value.rawValue)".filter { $0.isNumber == false } }
            .sorted()
    }

    /// Every label's count, exactly, each entry of the group among them. A
    /// world's parts are drawn before its causes, so their counts are the
    /// same for every group.
    @Test("1,000 draws of a group have each label exactly so often", arguments: CrossCheckCause.Group.allCases)
    func labelsAreCounted(_ group: CrossCheckCause.Group) throws {
        let counts = Self.counts(try Self.census(group))
        let pinned = Self.pinned(group)
        let table = counts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        #expect(counts == pinned, "\(group) counts:\n\(table)")
        #expect(CrossCheckCauses.entries(of: group).allSatisfy { counts[$0.name, default: 0] > 0 })
    }

    /// Each label a property over the group needs, its entries' kinds shown
    /// among them, is common enough for the property's runs. How common is
    /// the rate of `leastShown`, since the census is one sample and may be a
    /// lucky one. The census only has to agree that no label is rarer.
    /// `SWIFTSTATS_PBT_SCALE=50` counts as many draws as the rate is of.
    @Test("each label a property needs comes often enough for its runs", arguments: CrossCheckCause.Group.allCases)
    func neededLabelsClearTheirRuns(_ group: CrossCheckCause.Group) throws {
        let shown = Self.table(Self.leastShown)[group.rawValue] ?? 0
        #expect(Self.clears(shown, runs: Self.runs(group)))

        let count = PBTBudget.runs(Self.drawCount)
        let counts = count == Self.drawCount
            ? Self.pinned(group) : Self.counts(try Self.draws(of: group, count: count))
        let floor = Self.leastCount(shown, in: count)
        let shapes = [CrossCheckWorldGen.apartLabel, CrossCheckWorldGen.togetherLabel]
        let moved = [CrossCheckWorldGen.ownInstabilityLabel, CrossCheckWorldGen.importedInstabilityLabel]
        let others = group == .modules ? shapes + moved : shapes
        for label in CrossCheckCauses.entries(of: group).map(\.name) + others {
            #expect(Double(counts[label] ?? 0) >= floor, "\(label)")
        }
    }

    /// A world with no cause has no item, and one with causes accounts for
    /// each, with an item of each cause's kind, or of the earlier of the two
    /// where they share one.
    @Test("a world's items account for its causes, each kind shown", arguments: CrossCheckCause.Group.allCases)
    func causesShowTheirKinds(_ group: CrossCheckCause.Group) throws {
        for planting in try Self.census(group) {
            #expect(planting.base.items.isEmpty, "\(planting.causes)")
            #expect(planting.world.unaccounted.isEmpty, "\(planting.causes)")
            let kinds = Set(planting.world.items.values)
            let shown = CrossCheckWorldGen.shownEntries(planting)
            for plant in planting.plants where shown.contains(plant.cause.name) {
                #expect(kinds.contains(plant.cause.kind), "\(planting.causes)")
            }
            #expect(planting.plants.isEmpty == (planting.shape == .absent))
            #expect(planting.plants.isEmpty == kinds.isEmpty)
        }
    }

    /// Two causes apart give the items each gives by itself, and a cycle that
    /// neither closes alone. Module values are left out: a value that both
    /// feed is one item. New names are numbered in the order they are made, so
    /// numbers are left out too.
    @Test("two causes apart give each one's items and a cycle through both", arguments: CrossCheckCause.Group.allCases)
    func causesApartGiveBothItems(_ group: CrossCheckCause.Group) throws {
        for planting in try Self.census(group) where planting.shape == .apart {
            let alone = planting.plants.flatMap { plant in
                Self.unnumbered(plant.cause.planted(in: planting.base, at: plant.site).items)
            }
            let ends = Set(planting.plants.flatMap { [$0.site.from, $0.site.into] })
            let joint = planting.world.items.filter { $0.key.family == .cycles && ends.isSubset(of: $0.key.key) }
            let expected = (alone + Self.unnumbered(joint)).sorted()
            #expect(Self.unnumbered(planting.world.items) == expected, "\(planting.causes)")
        }
    }

    /// The seed gives the same worlds, sites and order of facts in every
    /// process, whose hashing differs: a digest of what the descriptions
    /// of the first draws say.
    @Test("a seed gives the same draws in every process")
    func drawsAreTheSameInEveryProcess() throws {
        for group in CrossCheckCause.Group.allCases {
            let texts = try Self.census(group).prefix(Self.digestCount).flatMap { planting in
                [
                    CrossCheckCycleCase(planting: planting).testDescription,
                    CrossCheckEdgeCase(planting: planting).testDescription,
                    CrossCheckLocalCase(planting: planting).testDescription,
                    CrossCheckModuleCase(planting: planting).testDescription
                ]
            }
            let digest = texts.joined(separator: "\n").utf8.reduce(Self.digestStart) { digest, byte in
                (digest ^ UInt64(byte)) &* Self.digestFactor
            }
            #expect(String(digest, radix: 16) == Self.digests[group], "\(group)")
        }
    }
}
