//
//  CouplingFixtureScanTests.swift
//  SwiftStatsCoreTests
//
//  The Coupling fixture scanned with M7's code (M7b, design §9.1
//  "Harness", step 2a): at T0 the T1 group isn't requested, and at T1 over
//  the recording the index collector runs and gives the type rows, cycles,
//  module edges and no-USR reasons a real `scan --index` of the fixture by
//  the `c281da7` build gave (the step's real-tool run).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The Coupling fixture's T0 and T1 scans with M7's code.
@Suite("Coupling fixture scans")
struct CouplingFixtureScanTests {
    /// The index's numbered cycles, as `module.typePath` sets by number: the
    /// 3-cycle closed through an extension member, the cycle across modules
    /// closed by `CouplingExt`'s extension of `Ledger` (C4), the sibling
    /// pair M7 doesn't leave out, and the two 2-cycles.
    private static let expectedCycles: [Int: Set<String>] = [
        1: ["CouplingCore.Lead", "CouplingCore.Middle", "CouplingCore.Trail"],
        2: ["CouplingCore.Ledger", "CouplingExt.Auditor"],
        3: ["CouplingCore.Outer.InnerA", "CouplingCore.Outer.InnerB"],
        4: ["CouplingCore.Ping", "CouplingCore.Pong"],
        5: ["CouplingCore.Tick", "CouplingCore.Tock"]
    ]
    /// The package module edges, as `from > to files references`.
    private static let expectedEdges = [
        "CouplingCore > coupling-base 1 5",
        "CouplingCoreTests > CouplingCore 1 6",
        "CouplingExt > CouplingCore 4 7",
        "CouplingUI > CouplingCore 1 0",
        "CouplingUI > coupling-base 0 1",
        "coupling-tool > CouplingCore 1 3"
    ]
    /// The records with no USR, as `key reason`.
    private static let expectedReasons = [
        "CouplingCore::Box where Element: Equatable::func holds(_: Element) -> Bool #if compiler(>=99.0) "
            + "inactiveIfBranch",
        "CouplingPlugin::CouplingPlugin::func createBuildCommands(context: PluginContext, target: Target) async throws "
            + "-> [Command] pluginTarget",
        "CouplingPlugin::PluginHelper::func commands() -> [Command] pluginTarget",
        "coupling-tool::<top-level code> @ Sources/coupling-tool/main.swift topLevelCode"
    ]

    @Test("a scan asking for no tier lists the T1 group as not requested and keeps no index block")
    func syntaxOnly() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            #expect(outcome.built == false)
            #expect(outcome.report.index == nil)
            for name in IndexGroupHarness.names {
                #expect(outcome.statuses[name]?.state == .skipped, "\(name)")
            }
            #expect(outcome.report.records.isEmpty == false)
        }
    }

    @Test("a scan with --index over the recording runs the index and gives the real scan's cycles")
    func indexedCycles() async throws {
        try await CouplingFixtureScan.indexed().run { _, outcome in
            #expect(outcome.statuses["index"]?.state == .ran)
            #expect(outcome.built)
            let index = try #require(outcome.report.index)
            var cycles: [Int: Set<String>] = [:]
            for row in index.types {
                if let cycle = row.cycle {
                    cycles[cycle, default: []].insert("\(row.module).\(row.typePath)")
                }
            }
            #expect(cycles == Self.expectedCycles)
            let identities = Dictionary(grouping: index.types) { "\($0.module).\($0.typePath)" }
            let shared = identities.filter { $0.value.count > 1 }.keys
            #expect(Set(shared) == ["CouplingCore.Collector", "CouplingCore.Probe"])
            #expect(outcome.report.warnings.isEmpty)
        }
    }

    @Test("a scan with --index over the recording gives the real scan's module edges and no-USR reasons")
    func indexedEdgesAndReasons() async throws {
        try await CouplingFixtureScan.indexed().run { _, outcome in
            let index = try #require(outcome.report.index)
            let edges = index.moduleEdges.filter { $0.kind == .package }.map { edge in
                "\(edge.fromModule) > \(edge.toModule) \(edge.files) \(edge.references.map(String.init) ?? "-")"
            }
            #expect(edges.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } == Self.expectedEdges)
            let reasons = index.records.compactMap { record in record.reason.map { "\(record.key) \($0.rawValue)" } }
            #expect(reasons.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } == Self.expectedReasons)
        }
    }

    @Test("""
        a second build of a copy finds the root intermediates the recorded first build made, named after \
        the manifest, so it notes nothing
        """)
    func rebuildFindsRootIntermediates() throws {
        let toolchain = try FakeToolchain.make(build: try FakeToolchain.recordedBuild(.coupling))
        defer { toolchain.remove() }
        let fixture = try BuildFixture(.coupling)
        defer { fixture.remove() }
        let root = fixture.package.root
        let folder = fixture.build + "/out/Intermediates.noindex/CouplingFixture.build"
        let first = BuildAdapter.run(swift: toolchain.proxy, root: root, files: fixture.measured.files) { $0 }
        #expect(first.status.state == .ran && first.status.reason == nil)
        #expect(FileManager.default.fileExists(atPath: folder))
        let second = BuildAdapter.run(swift: toolchain.proxy, root: root, files: fixture.measured.files) { $0 }
        #expect(second.status.state == .ran)
        #expect(second.status.reason == nil)
        #expect(second.products?.notes.isEmpty == true)
    }
}
