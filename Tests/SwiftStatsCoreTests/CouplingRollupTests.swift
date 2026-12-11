//
//  CouplingRollupTests.swift
//  SwiftStatsCoreTests
//
//  The roll-ups' coupling group (M7b, design §8.3, §9.2; step 4, the
//  module group): each module roll-up of a scan holds its target's module
//  values, the project roll-ups none; they flatten into
//  `coupling.module.*` metrics of the `swiftstats` collector, a null
//  instability giving no row. The scan's `syntaxCoupling` block survives
//  the index group's re-attachment of the report.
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

    @Test("each module roll-up holds its target's module values; the project roll-ups hold none")
    func moduleGroup() async throws {
        let expected = try SyntaxTypeJoinTests.fixture().moduleValues
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let rollups = outcome.report.rollups
            for rollup in rollups {
                switch rollup.scope {
                case .module:
                    #expect(rollup.coupling == CouplingRollup(module: expected[rollup.name]), "\(rollup.name)")
                    #expect(rollup.coupling?.module != nil, "\(rollup.name)")
                case .project:
                    #expect(rollup.coupling == nil, "\(rollup.name)")
                }
            }
            #expect(rollups.count { $0.scope == .module } == 7)
        }
    }

    @Test("the module values flatten into coupling.module metrics of swiftstats, a null instability left out")
    func metrics() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let rollups = outcome.report.rollups
            let core = try #require(rollups.first { $0.name == "CouplingCore" })
            let plugin = try #require(rollups.first { $0.name == "CouplingPlugin" })
            let production = try #require(rollups.first { $0.name == "production" })
            let coreMetrics = try RollupMetrics.metrics(of: core).filter { $0.path.hasPrefix("coupling.") }
            let pluginMetrics = try RollupMetrics.metrics(of: plugin).filter { $0.path.hasPrefix("coupling.") }

            #expect(coreMetrics.map(\.path) == (Self.names + ["coupling.module.instability"]).sorted())
            #expect(coreMetrics.allSatisfy { $0.collector == "swiftstats" })
            #expect(coreMetrics.first { $0.path == "coupling.module.instability" }?.value == 0.25)
            #expect(coreMetrics.first { $0.path == "coupling.module.importPairs" }?.value == 3)
            #expect(pluginMetrics.map(\.path) == Self.names)
            #expect(try RollupMetrics.metrics(of: production).contains { $0.path.hasPrefix("coupling.") } == false)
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
