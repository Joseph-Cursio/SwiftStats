//
//  CrossCheckFactsGenTests+Run.swift
//  SwiftStatsCoreTests
//
//  The census of `CrossCheckFactsGen.withRun` (M7b, design §6.5, §9.4).
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the facts with an index run reach: from the fixed seed, a thousand
/// draws hold each index run, a block that isn't compared, and an item of
/// each family and side an exact number of times; every run that isn't the
/// one that ran gives its own reason; and what 200 runs must reach comes
/// often enough. A label that names one run isn't required of any run
/// count: six of them share a quarter of the draws. Nor is a container's
/// referrer, whose 96 are just under what 200 runs ask for with the margin;
/// `CrossCheckShapePBT+JSONExamples` has one made by hand.
extension CrossCheckFactsGenTests {
    /// The runs a property of the whole block's JSON makes.
    static let blockRuns = 200
    /// The chance design D14 allows a run count to miss a label.
    static let missChance = 1e-6
    /// How much more often than D14 asks a label must come.
    static let margin = 1.5

    /// How many of `draws` draws must reach a label for `runs` runs to miss
    /// it with no more than D14's chance, with the margin: 101 for 200 runs.
    static func floor(runs: Int) -> Double {
        margin * Double(draws) * (1 - pow(missChance, 1 / Double(runs)))
    }

    @Test("a thousand draws with an index run reach each run, and an item of each family and side, exactly so often")
    func indexRuns() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draw = try CrossCheckFactsGen.withRun.run(using: &random, limit: Self.attempts)
            for label in CrossCheckFactsGen.labels(of: draw) {
                counts[label, default: 0] += 1
            }

            #expect(CrossCheck.notCompared(draw.facts)?.reason == draw.run.reason)
        }

        #expect(counts == Self.runCensus)
    }

    @Test("a block not compared, and an item of each family and side, come often enough for 200 runs")
    func runLabelsComeOften() {
        for label in CrossCheckFactsGen.runLabels {
            #expect(Double(Self.runCensus[label] ?? 0) >= Self.floor(runs: Self.blockRuns), Comment(rawValue: label))
        }
    }
}
