//
//  CoverageIndexScanTests.swift
//  SwiftStatsCoreTests
//
//  A whole `scan --coverage` whose build's index reads (issue 57): a copy
//  of the Links fixture with a toolchain of shell scripts, whose build
//  leaves a store's folder and whose tests run every function, and the
//  fixture's recorded index in place of the store.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A coverage scan that reads its build's index.
@Suite("Coverage index scan")
struct CoverageIndexScanTests {
    /// The report of a coverage scan of a copy of the Links fixture whose
    /// toolchain holds a `libIndexStore.dylib` when `hasLibrary`.
    private static func report(hasLibrary: Bool) throws -> ScanReport {
        let fixture = try BuildFixture(.links)
        defer { fixture.remove() }
        let export = LinksFixture.export(of: fixture)
        let functions = export.names + ["$s\(LinksFixture.kitTests.count)\(LinksFixture.kitTests)1fyyF"]
        let shown = functions.map { "  \($0):\n    Hash: 0x0\n    Counters: 1\n    Function count: 1\n" }.joined()
        var scenario = FakeToolchain.Scenario(
            bundles: [LinksFixture.kitTests],
            profiles: [("Swift Testing1_0.1.profraw", 1), ("XCTest1_0.2.profraw", 1)],
            shows: ["1": "Counters:\n" + shown],
            demangled: "",
            export: export.text
        )
        scenario.buildScript = "mkdir -p \"$scratch/out/v5/units\""
        scenario.describe = String(bytes: try RecordedFixture.links.data("describe.json"), encoding: .utf8)
        let toolchain = try FakeToolchain.make(scenario)
        defer { toolchain.remove() }
        let library = toolchain.directory.appendingPathComponent("usr/lib/libIndexStore.dylib")
        if hasLibrary {
            try Data().write(to: library)
        }
        let root = fixture.package.root
        try "collectors:\n  coverage:\n    path: \(toolchain.proxy.path)\n"
            .write(to: root.appendingPathComponent(".swiftstats.yml"), atomically: true, encoding: .utf8)
        let recorded = try LinksFixture.source(for: fixture)
        return try PackageScanner(describer: fixture.package.describer, tools: SnapshotHarness.noTools)
            .readingIndex { store, given in
                // Only the store the build left, read with its toolchain's
                // library, holds the recorded index.
                let isBuilt = store.path.hasSuffix("/.swiftstats/coverage-build/out")
                let isToolchains = given.resolvingSymlinksInPath() == library.resolvingSymlinksInPath()
                return isBuilt && isToolchains ? recorded : RecordedIndexSource(units: [], records: [])
            }
            .scan(packageAt: root, tiers: RequestedTiers(coverage: true))
    }

    @Test("a coverage scan links tests by the index its build wrote, says so, and doesn't warn")
    func indexed() throws {
        let report = try Self.report(hasLibrary: true)

        let status = report.collectors.first { $0.name == CoverageAdapter.name }
        #expect(status?.state == .ran, "\(status?.reason ?? "")")
        #expect(status?.options.last == "links: " + CoverageIndexLinks.rule)
        #expect(status?.options.contains { $0.hasPrefix(CoverageIndex.unreadLead) } == false)
        #expect(report.warnings.contains(PackageScanner.unreadIndexWarning) == false)
        let pad = report.coverage?.records.first { $0.key == "Kit::func pad(by: Int)" }
        #expect(pad?.linkedTests == 1)
        #expect(pad?.directTests == 1)
    }

    @Test("one whose toolchain has no library to read it with links them by names, says so, and warns")
    func unread() throws {
        let report = try Self.report(hasLibrary: false)

        let status = report.collectors.first { $0.name == CoverageAdapter.name }
        #expect(status?.options.suffix(2) == [FakeToolchain.unreadIndex, "links: " + CoverageTestLinks.rule])
        #expect(report.warnings.contains(PackageScanner.unreadIndexWarning))
        let pad = report.coverage?.records.first { $0.key == "Kit::func pad(by: Int)" }
        #expect(pad?.linkedTests == 3)
        #expect(pad?.directTests == nil)
    }
}
