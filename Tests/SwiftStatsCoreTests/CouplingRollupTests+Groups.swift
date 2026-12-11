//
//  CouplingRollupTests+Groups.swift
//  SwiftStatsCoreTests
//
//  The roll-ups' function and type groups (M7b, design §8.3; step 8a).
//  The function group summarises the scope's records: fan-out and its
//  side counts over the records SwiftCodeMetrics computed, and the
//  records reaching mutable globals, mutable statics or singletons. The
//  type group summarises the scope's production nominal types, extension
//  groups and test types left out and local types kept: WMC, `ce` and
//  `caWithinModule` as distributions, LCOM4 above 1, each null reason in
//  order (zeros listed), the edges with both ends among them, the cycles
//  they are in, and, on a production scope, the unresolved extensions.
//  No group without syntax coupling.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CouplingRollupTests {
    /// Each scope's targets in the Coupling fixture's `report`, by
    /// roll-up name.
    static func modules(of rollup: Rollup, in report: ScanReport) -> Set<String> {
        RollupBuilder.modules(of: rollup, targets: report.targets)
    }

    /// A block of `Core`'s types `Alpha`, `Beta`, a local `Gamma`, a
    /// protocol `Shape`, an extension group and a test type `Helper`,
    /// with `values` in that order, the edges `edges` between them by
    /// those places, and an unresolved extension at each of `lines`.
    static func ruleReport(
        _ values: [SyntaxTypeSamples.Values],
        edges: [(Int, Int)],
        lines: [Int]
    ) -> SyntaxCouplingReport {
        let identities = [
            SyntaxTypeSamples.identity("Core", "Alpha"), SyntaxTypeSamples.identity("Core", "Beta"),
            SyntaxTypeSamples.identity("Core", "Gamma", localTo: "Core::f()"),
            SyntaxTypeSamples.identity("Core", "Shape"),
            SyntaxTypeSamples.group("Core", "Swift.String"),
            SyntaxTypeSamples.identity("Core", "Helper")
        ]
        return SyntaxTypeSamples.report(
            zip(identities, values).map { SyntaxTypeSamples.type($0, $1) },
            edges: edges.map { SyntaxTypeSamples.edge(identities[$0.0], identities[$0.1]) },
            unresolved: lines.map { line in
                SyntaxUnresolvedExtension(module: "Core", extendedType: "Alpha.Missing", file: "A.swift", line: line)
            }
        )
    }

    /// The roll-ups `RollupBuilder` makes of `report` over a library
    /// `Core` and a test target `CoreTests`, holding nothing else, by name.
    static func built(_ report: SyntaxCouplingReport) -> [String: Rollup] {
        let targets = [
            TargetSummary(name: "Core", type: "library", isTest: false, path: "Sources/Core", files: []),
            TargetSummary(name: "CoreTests", type: "test", isTest: true, path: "Tests/CoreTests", files: [])
        ]
        var input = RollupInput(
            records: [],
            types: [],
            files: [],
            declarations: [],
            tests: [],
            findings: FindingTally(findings: [], tools: []),
            effectsCollected: false,
            laws: [],
            properties: nil,
            clones: nil
        )
        input.syntaxCoupling = report
        let rollups = RollupBuilder.rollups(targets: targets, input: input)
        return Dictionary(rollups.map { ($0.name, $0) }) { first, _ in first }
    }

    @Test("every roll-up's function group is its records' fan-out and mutable-state users, re-derived")
    func functionGroup() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let report = outcome.report
            for rollup in report.rollups {
                let modules = Self.modules(of: rollup, in: report)
                let records = report.records.filter { modules.contains($0.module) }
                let computed = records.compactMap { record in
                    record.coupling?.status == .computed ? record.coupling?.fanOut : nil
                }
                let common = records.compactMap(\.coupling?.common)
                let coupling = try #require(rollup.coupling)
                #expect(coupling.fanOut == Distribution(computed.map(\.headline)), "\(rollup.name)")
                #expect(coupling.fanOutImplicitMember == Distribution(computed.map(\.implicitMember)))
                #expect(coupling.fanOutChained == Distribution(computed.map(\.chained)), "\(rollup.name)")
                #expect(coupling.mutableGlobalUsers == common.count { $0.mutableGlobals.isEmpty == false })
                #expect(coupling.mutableStaticUsers == common.count { $0.mutableStatics.isEmpty == false })
                #expect(coupling.singletonUsers == common.count { $0.singletons.isEmpty == false })
            }
            let core = try #require(report.rollups.first { $0.name == "CouplingCore" }?.coupling)
            let placed = report.records.filter { $0.module == "CouplingCore" && $0.coupling?.status == .placed }
            #expect(placed.isEmpty == false && placed.allSatisfy { $0.coupling?.fanOut == nil })
            #expect(core.mutableGlobalUsers == 1 && core.mutableStaticUsers == 1 && core.singletonUsers == 1)
            #expect((core.fanOut?.count ?? 0) > 0)
        }
    }

    @Test("every roll-up's type group is its production nominal types' figures, re-derived")
    func typeGroupOnFixture() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let report = outcome.report
            let block = try #require(report.syntaxCoupling)
            for rollup in report.rollups {
                let modules = Self.modules(of: rollup, in: report)
                let types = block.types.filter { type in
                    modules.contains(type.module) && type.kindClass == .nominal && type.isTest == false
                }
                let members = Set(types.map(\.identity))
                let coupling = try #require(rollup.coupling)
                #expect(coupling.wmc == Distribution(types.map(\.wmcCognitive)), "\(rollup.name)")
                #expect(coupling.ceTotals == Distribution(types.map(\.ceTotal)), "\(rollup.name)")
                #expect(coupling.caWithinModule == Distribution(types.map(\.caWithinModule)), "\(rollup.name)")
                #expect(coupling.lcom4AboveOne == types.count { ($0.lcom4 ?? 0) > 1 }, "\(rollup.name)")
                let edges = block.typeEdges.count { edge in
                    members.contains(edge.source) && members.contains(edge.target)
                }
                #expect(coupling.typeEdges == edges, "\(rollup.name)")
                #expect(coupling.typesInCycles == types.count { $0.cycle != nil }, "\(rollup.name)")
                #expect(coupling.typeCycles == Set(types.compactMap(\.cycle)).count, "\(rollup.name)")
            }
        }
    }

    @Test("the fixture's type groups: CouplingCore's three cycles and one unresolved extension; tests count none")
    func typeGroupFixtureValues() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let report = outcome.report
            let block = try #require(report.syntaxCoupling)
            let pairs = report.rollups.compactMap { rollup in rollup.coupling.map { (rollup.name, $0) } }
            let rollups = Dictionary(pairs) { first, _ in first }
            let tests = try #require(rollups["CouplingCoreTests"])
            #expect(tests.wmc == Distribution([]) && tests.typeEdges == 0 && tests.unresolvedExtensions == 0)
            #expect(block.types.contains { $0.module == "CouplingCoreTests" && $0.cycle != nil })
            let core = try #require(rollups["CouplingCore"])
            // Ping ↔ Pong, Tick ↔ Tock and the 3-cycle closed through an
            // extension member; `Ledger.Missing` is the one unresolved
            // extension; `Split` has LCOM4 2.
            #expect(core.typeCycles == 3 && core.typesInCycles == 7)
            #expect(core.unresolvedExtensions == 1 && rollups["production"]?.unresolvedExtensions == 1)
            #expect((core.lcom4AboveOne ?? 0) >= 1)
            #expect(rollups["tests"]?.typeCycles == 0)
        }
    }

    @Test("""
        the type group leaves out extension groups and test types, keeps local types, lists every null reason \
        in order, counts edges with both ends kept, and unresolved extensions only on a production scope
        """)
    func typeGroupRules() throws {
        var paired = SyntaxTypeSamples.Values()
        (paired.lcom4, paired.cycle, paired.wmcCognitive, paired.ceTotal, paired.caWithinModule) = (2, 1, 9, 3, 5)
        var stateless = SyntaxTypeSamples.Values()
        (stateless.lcom4, stateless.nullReason, stateless.cycle) = (nil, .noStateUse, 1)
        (stateless.wmcCognitive, stateless.ceTotal, stateless.caWithinModule) = (4, 1, 2)
        var empty = SyntaxTypeSamples.Values()
        (empty.lcom4, empty.nullReason, empty.wmcCognitive, empty.ceTotal, empty.caWithinModule) =
            (nil, .noStoredProperties, 1, 0, 0)
        var requirement = SyntaxTypeSamples.Values()
        (requirement.kind, requirement.lcom4, requirement.nullReason) = (.protocolType, nil, .notApplicableKind)
        (requirement.wmcCognitive, requirement.ceTotal, requirement.caWithinModule) = (0, 0, 1)
        var tested = SyntaxTypeSamples.Values()
        (tested.isTest, tested.lcom4, tested.cycle) = (true, 3, 3)
        var grouped = requirement
        grouped.cycle = 2
        let values = [paired, stateless, empty, requirement, grouped, tested]
        let report = Self.ruleReport(values, edges: [(0, 1), (1, 0), (0, 2), (4, 0), (5, 0)], lines: [1, 2])

        let production = try #require(CouplingRollup.of(module: nil, records: [], syntax: report, isProduction: true))
        let test = CouplingRollup.of(module: nil, records: [], syntax: report, isProduction: false)

        #expect(production.wmc == Distribution([9, 4, 1, 0]))
        #expect(production.ceTotals == Distribution([3, 1, 0, 0]))
        #expect(production.caWithinModule == Distribution([5, 2, 0, 1]))
        #expect(production.lcom4AboveOne == 1)
        #expect(production.lcom4Null.map(\.count) == [1, 1, 0, 1])
        #expect(production.lcom4Null.map(\.reason) == CouplingRollup.reasonOrder)
        #expect(production.typeEdges == 3 && production.typeCycles == 1 && production.typesInCycles == 2)
        #expect(production.unresolvedExtensions == 2 && test?.unresolvedExtensions == 0)
        #expect(production.fanOut == Distribution([]) && production.mutableGlobalUsers == 0)
        let encoder = JSONEncoder()
        #expect(try JSONDecoder().decode(CouplingRollup.self, from: encoder.encode(production)) == production)
    }

    @Test("""
        RollupBuilder narrows the type group to each scope's targets; a test scope counts no type; \
        each null reason flattens to a metric of its own
        """)
    func typeGroupBuilt() throws {
        var stateless = SyntaxTypeSamples.Values()
        (stateless.lcom4, stateless.nullReason, stateless.ceTotal) = (nil, .noStateUse, 2)
        var tested = SyntaxTypeSamples.Values()
        (tested.isTest, tested.ceTotal) = (true, 7)
        let (alpha, beta) = (SyntaxTypeSamples.identity("Core", "Alpha"), SyntaxTypeSamples.identity("Core", "Beta"))
        let helper = SyntaxTypeSamples.identity("CoreTests", "Helper")
        let report = SyntaxTypeSamples.report(
            [
                SyntaxTypeSamples.type(alpha), SyntaxTypeSamples.type(beta, stateless),
                SyntaxTypeSamples.type(helper, tested)
            ],
            edges: [SyntaxTypeSamples.edge(alpha, beta), SyntaxTypeSamples.edge(helper, alpha)],
            unresolved: []
        )

        let built = Self.built(report)

        let core = try #require(built["Core"]?.coupling)
        #expect(core.ceTotals == Distribution([3, 2]) && core.typeEdges == 1)
        #expect(built["production"]?.coupling == core)
        #expect(built["CoreTests"]?.coupling?.ceTotals == Distribution([]))
        #expect(built["tests"]?.coupling?.typeEdges == 0 && built["tests"]?.coupling?.unresolvedExtensions == 0)
        let metrics = try RollupMetrics.metrics(of: try #require(built["Core"]))
        let values = Dictionary(metrics.map { ($0.path, $0.value) }) { first, _ in first }
        #expect(values["coupling.lcom4Null.no_state_use"] == 1)
        #expect(values["coupling.lcom4Null.not_applicable_kind"] == 0)
        #expect(values["coupling.ce.total"] == 5 && values["coupling.typeEdges"] == 1)
        #expect(metrics.contains { $0.path.hasPrefix("coupling.lcom4Null") && $0.collector != "swiftstats" } == false)
    }

    @Test("without syntax coupling there is no function or type group, and no lcom4Null in the JSON")
    func noGroups() throws {
        let values = SyntaxModuleValues(
            ceAll: 1,
            cePackage: 0,
            ceWithReexports: 1,
            caDirect: 0,
            caWithReexports: 0,
            caTests: 0,
            instability: nil,
            importPairs: 1
        )

        let moduleOnly = try #require(CouplingRollup.of(module: values, records: [], syntax: nil, isProduction: true))

        #expect(CouplingRollup.of(module: nil, records: [], syntax: nil, isProduction: true) == nil)
        #expect(moduleOnly == CouplingRollup(module: values))
        #expect(moduleOnly.fanOut == nil && moduleOnly.wmc == nil && moduleOnly.unresolvedExtensions == nil)
        #expect(moduleOnly.lcom4Null.isEmpty)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(bytes: try encoder.encode(moduleOnly), encoding: .utf8) ?? ""
        #expect(json.hasPrefix("{\"module\":{") && json.contains("lcom4Null") == false)
        #expect(try JSONDecoder().decode(CouplingRollup.self, from: encoder.encode(moduleOnly)) == moduleOnly)
    }
}
