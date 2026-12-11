//
//  CouplingRollupTests.swift
//  SwiftStatsCoreTests
//
//  The roll-ups' coupling groups (M7b, design §8.3, §9.2; step 4, the
//  module group, and step 8a, the function and type groups): each module
//  roll-up of a scan holds its target's module values, the project
//  roll-ups none; every roll-up holds the function and type groups; they
//  flatten into `coupling.*` metrics of the `swiftstats` collector, a null
//  instability giving no row and the LCOM4 null reasons one row each. The
//  scan's `syntaxCoupling` block survives the index group's re-attachment
//  of the report. The groups' values are `CouplingRollupTests+Groups`, the
//  directions `CouplingRollupTests+Directions`.
//

@testable import SwiftStatsCore
import Testing

/// The roll-ups' coupling group.
@Suite("Coupling roll-up")
struct CouplingRollupTests {
    /// The module group's metric names, but instability.
    private static let names = [
        "coupling.module.caDirect", "coupling.module.caTests", "coupling.module.caWithReexports",
        "coupling.module.ceAll", "coupling.module.cePackage", "coupling.module.ceWithReexports",
        "coupling.module.importPairs"
    ]
    /// The function and type groups' distributions.
    static let distributions = ["fanOut", "fanOutImplicitMember", "fanOutChained", "wmc", "ce", "caWithinModule"]
    /// The function and type groups' counts.
    static let counts = [
        "mutableGlobalUsers", "mutableStaticUsers", "singletonUsers", "lcom4AboveOne", "typeEdges", "typeCycles",
        "typesInCycles", "unresolvedExtensions"
    ]
    /// The LCOM4 null reasons, in design §2.3's order.
    static let reasons = ["not_applicable_kind", "no_stored_properties", "fewer_than_two_members", "no_state_use"]

    /// The function and type groups' metric names, with `fields` of each
    /// distribution.
    static func groupNames(fields: [String]) -> [String] {
        distributions.flatMap { name in fields.map { "coupling.\(name).\($0)" } }
            + counts.map { "coupling.\($0)" } + reasons.map { "coupling.lcom4Null.\($0)" }
    }

    @Test("each module roll-up holds its target's module values; the project roll-ups hold none; all hold the groups")
    func moduleGroup() async throws {
        let expected = try SyntaxTypeJoinTests.fixture().moduleValues
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let rollups = outcome.report.rollups
            for rollup in rollups {
                switch rollup.scope {
                case .module:
                    #expect(rollup.coupling?.module == expected[rollup.name], "\(rollup.name)")
                    #expect(rollup.coupling?.module != nil, "\(rollup.name)")
                case .project:
                    #expect(rollup.coupling?.module == nil, "\(rollup.name)")
                }
                #expect(rollup.coupling?.fanOut != nil && rollup.coupling?.wmc != nil, "\(rollup.name)")
                #expect(rollup.coupling?.lcom4Null.map(\.reason.rawValue) == Self.reasons, "\(rollup.name)")
            }
            #expect(rollups.count { $0.scope == .module } == 7)
            #expect(rollups.count { $0.scope == .project } == 2)
        }
    }

    @Test("""
        the groups flatten into coupling metrics of swiftstats, a null instability left out, \
        each LCOM4 null reason a metric of its own
        """)
    func metrics() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let rollups = outcome.report.rollups
            let core = try #require(rollups.first { $0.name == "CouplingCore" })
            let plugin = try #require(rollups.first { $0.name == "CouplingPlugin" })
            let production = try #require(rollups.first { $0.name == "production" })
            let coreMetrics = try RollupMetrics.metrics(of: core).filter { $0.path.hasPrefix("coupling.") }
            let pluginMetrics = try RollupMetrics.metrics(of: plugin).filter { $0.path.hasPrefix("coupling.") }

            let fields = ["count", "max", "median", "min", "p90", "total"]
            let full = Self.groupNames(fields: fields)
            #expect(coreMetrics.map(\.path) == (Self.names + ["coupling.module.instability"] + full).sorted())
            #expect(coreMetrics.allSatisfy { $0.collector == "swiftstats" })
            #expect(coreMetrics.first { $0.path == "coupling.module.instability" }?.value == 0.25)
            #expect(coreMetrics.first { $0.path == "coupling.module.importPairs" }?.value == 3)
            // The plugin's types are its own two helpers: production, so its
            // distributions are full too.
            #expect(pluginMetrics.map(\.path) == (Self.names + full).sorted())
            let productionMetrics = try RollupMetrics.metrics(of: production).filter { $0.path.hasPrefix("coupling.") }
            #expect(productionMetrics.map(\.path) == full.sorted())
            let values = Dictionary(coreMetrics.map { ($0.path, $0.value) }) { first, _ in first }
            let nullCounts = try #require(core.coupling?.lcom4Null)
            #expect(nullCounts.count == 4)
            for entry in nullCounts {
                #expect(values["coupling.lcom4Null.\(entry.reason.rawValue)"] == Double(entry.count))
            }
        }
    }

    @Test("the scan's syntaxCoupling is kept through the index group's attachment, only its cross-check recomputed")
    func blockAttached() async throws {
        var syntaxOnly: SyntaxCouplingReport?
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            syntaxOnly = outcome.report.syntaxCoupling
            #expect(outcome.report.index == nil)
        }
        let block = try #require(syntaxOnly)
        try await CouplingFixtureScan.indexed().run { _, outcome in
            #expect(outcome.report.index != nil)
            #expect(outcome.report.syntaxCoupling?.with(crossCheck: block.crossCheck) == block)
        }
        #expect(block.types.count == 85)
        #expect(block.typeEdges.count == 51)
        #expect(block.crossCheck.notCompared?.text == "needs index: skipped, not requested; scan --index runs it")
    }
}
