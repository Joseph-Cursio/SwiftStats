//
//  CouplingRollupTests+Directions.swift
//  SwiftStatsCoreTests
//
//  Which way is better for every metric M7b adds (design §8.1–§8.3): a
//  record's headline fan-out, parameter kinds and mutable-state counts
//  lower, its side fan-out counts, base names, macro expansions and
//  immutable reads neutral; a type's NOM, WMC, LCOM4, `ceTotal` and cycle
//  membership lower, `caWithinModule`, `ceFamily`, NOA and unresolved
//  names neutral; the roll-ups' fan-out, WMC and `ce` sizes, mutable-state
//  users, LCOM4 above 1 and the cycle counts lower, everything else
//  neutral, distribution counts included.
//

@testable import SwiftStatsCore
import Testing

extension CouplingRollupTests {
    /// Every M7b metric name with its direction.
    static var directions: [(String, MetricDirection)] {
        let lower = MetricDirection.lowerIsBetter
        let neutral = MetricDirection.neutral
        let functions: [(String, MetricDirection)] = [
            ("fanOut", lower), ("fanOutImplicitMember", neutral), ("fanOutChained", neutral),
            ("distinctBaseNames", neutral), ("macroExpansions", neutral), ("defaultedParameters", lower),
            ("variadicParameters", lower), ("inoutParameters", lower), ("closureParameters", lower),
            ("escapingClosureParameters", lower), ("globalRefs", neutral), ("mutableGlobalRefs", lower),
            ("staticRefs", neutral), ("mutableStaticRefs", lower), ("singletonRefs", lower)
        ]
        let types: [(String, MetricDirection)] = [
            ("nom", lower), ("wmcCognitive", lower), ("wmcDecisions", lower), ("lcom4", lower), ("ceTotal", lower),
            ("inCycle", lower), ("caWithinModule", neutral), ("ceFamily", neutral), ("noa", neutral),
            ("unresolvedTypeRefs", neutral)
        ]
        let fields = ["count", "total", "min", "median", "p90", "max"]
        let sized: Set = ["fanOut", "wmc", "ce"]
        let spread = distributions.flatMap { name in
            fields.map { field in
                ("coupling.\(name).\(field)", sized.contains(name) && field != "count" ? lower : neutral)
            }
        }
        let lowerCounts: Set = [
            "mutableGlobalUsers", "mutableStaticUsers", "singletonUsers", "lcom4AboveOne", "typeCycles", "typesInCycles"
        ]
        let tallies = counts.map { ("coupling.\($0)", lowerCounts.contains($0) ? lower : neutral) }
        let nulls = reasons.map { ("coupling.lcom4Null.\($0)", neutral) }
        let moduleNames = [
            "ceAll", "cePackage", "ceWithReexports", "caDirect", "caWithReexports", "caTests", "instability",
            "importPairs"
        ]
        let module = moduleNames.map { ("coupling.module.\($0)", neutral) }
        return functions + types + spread + tallies + nulls + module
    }

    /// The names of `directions`, for the parameterized test.
    static var directionNames: [String] {
        directions.map(\.0)
    }

    @Test("every M7b metric has design §8's direction", arguments: directionNames)
    func direction(_ name: String) throws {
        let expected = try #require(Self.directions.first { $0.0 == name }?.1)
        #expect(MetricDirection.of(name) == expected)
    }

    @Test("the direction table covers each name once: 15 record, 10 type and 56 roll-up metrics")
    func directionTable() {
        #expect(Self.directions.count == 81)
        #expect(Set(Self.directions.map(\.0)).count == 81)
        #expect(Self.directions.count { $0.1 == .lowerIsBetter } == 9 + 6 + 15 + 6)
    }
}
