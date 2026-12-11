//
//  ModuleCouplingTests.swift
//  SwiftStatsCoreTests
//
//  Each target's imports and module values (M7b, design §2.5, §9.2; step
//  4): the module values per target from SwiftCodeMetrics' package pass,
//  with the number of its import pairs; the import pairs, each counting
//  its facts, conditional and exported facts, conditions and files;
//  `CouplingCore → coupling-base` named by the target though
//  SwiftCodeMetrics' fact holds the C99 name `coupling_base`; and a
//  target's self-import and implicit modules stored as pairs. This file
//  imports SwiftCodeMetrics, so it spells none of the four names both
//  modules declare.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// Each target's imports and module values.
@Suite("Module coupling")
struct ModuleCouplingTests {
    @Test("each target's module values, with its import pairs, and no instability for the plugin")
    func moduleValues() throws {
        let values = try SyntaxTypeJoinTests.fixture().moduleValues

        #expect(values.keys.sorted() == [
            "CouplingCore", "CouplingCoreTests", "CouplingExt", "CouplingPlugin", "CouplingUI",
            "coupling-base", "coupling-tool"
        ])
        #expect(values["CouplingCore"] == SyntaxModuleValues(
            ceAll: 3,
            cePackage: 1,
            ceWithReexports: 1,
            caDirect: 3,
            caWithReexports: 3,
            caTests: 1,
            instability: 0.25,
            importPairs: 3
        ))
        #expect(values["coupling-base"] == SyntaxModuleValues(
            ceAll: 0,
            cePackage: 0,
            ceWithReexports: 0,
            caDirect: 1,
            caWithReexports: 4,
            caTests: 0,
            instability: 0,
            importPairs: 0
        ))
        #expect(values["CouplingPlugin"]?.instability == nil)
        #expect(values["CouplingPlugin"]?.importPairs == 1)
        #expect(values["CouplingExt"]?.ceWithReexports == 2)
    }

    @Test("the import pairs, each with its facts, conditional and exported facts, conditions and files")
    func importPairs() throws {
        let edges = try SyntaxTypeJoinTests.fixture().report.moduleEdges

        #expect(edges.map { "\($0.fromModule) -> \($0.toModule)" } == [
            "CouplingCore -> Darwin",
            "CouplingCore -> Foundation",
            "CouplingCore -> coupling-base",
            "CouplingCoreTests -> CouplingCore",
            "CouplingCoreTests -> Testing",
            "CouplingExt -> CouplingCore",
            "CouplingPlugin -> PackagePlugin",
            "CouplingUI -> CouplingCore",
            "CouplingUI -> SwiftUI",
            "coupling-tool -> CouplingCore",
            "coupling-tool -> Glibc"
        ])
        #expect(edges[0] == SyntaxModuleEdge(
            fromModule: "CouplingCore",
            toModule: "Darwin",
            facts: 1,
            conditionalFacts: 1,
            exportedFacts: 0,
            conditions: ["canImport(Darwin)"],
            files: 1
        ))
        #expect([edges[1].facts, edges[1].files] == [2, 2])
        #expect([edges[5].facts, edges[5].files] == [4, 4])
        #expect(edges[2].exportedFacts == 1)
    }

    @Test("CouplingCore -> coupling-base is named by the target, though SwiftCodeMetrics' fact holds coupling_base")
    func c99Target() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let core = try #require(harness.syntax.modules.first { $0.module == "CouplingCore" })
        let edges = harness.built().report.moduleEdges

        #expect(core.analysis.imports.contains { $0.module == "coupling_base" && $0.isExported })
        #expect(edges.contains { $0.fromModule == "CouplingCore" && $0.toModule == "coupling-base" })
        #expect(edges.contains { $0.toModule == "coupling_base" } == false)
    }

    @Test("a target's self-import and the modules it imports implicitly are pairs, one per module")
    func selfAndImplicit() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "One.swift", source: "import Lib\nimport Swift\nimport Foundation\n"),
            (name: "Two.swift", source: "#if canImport(Darwin)\nimport Foundation\n#endif\n")
        ])
        let built = harness.built()
        let pairs = built.report.moduleEdges
        let foundation = try #require(pairs.first { $0.toModule == "Foundation" })

        #expect(pairs.map(\.toModule) == ["Foundation", "Lib", "Swift"])
        #expect(pairs.allSatisfy { $0.fromModule == "Lib" })
        #expect([foundation.facts, foundation.conditionalFacts, foundation.files] == [2, 1, 2])
        #expect(foundation.conditions == ["canImport(Darwin)"])
        #expect(built.moduleValues["Lib"]?.importPairs == 3)
    }
}
