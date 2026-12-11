//
//  SwiftStatsOptionTests.swift
//  SwiftStatsCoreTests
//
//  The platform table as a `swiftstats` option (M7b, design §4): it is read
//  at run time, so the build identity doesn't cover it. A stored snapshot's
//  options end with the table's SDK version, which the scan's `metrics`
//  records too; a scan that found no table records `missing` and warns;
//  and the two don't compare, with "different options".
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// SwiftStats' own options with the platform table.
@Suite("SwiftStats options")
struct SwiftStatsOptionTests {
    /// A one-function library and its test.
    private static let files = [
        "Sources/Lib/Lib.swift": "public func double(_ value: Int) -> Int { value * 2 }\n",
        "Tests/LibTests/LibTests.swift": "import Testing\n@Test func doubles() { #expect(double(2) == 4) }\n"
    ]

    /// `package` scanned as the test build with the platform table `table`
    /// gives, stored in a new store in `directory` named `name` and read
    /// back.
    private static func stored(
        _ package: TemporaryPackage,
        table: PlatformTableSource,
        store name: String,
        in directory: URL
    ) throws -> StoredSnapshot {
        var scanner = PackageScanner(describer: package.describer, tools: SnapshotHarness.noTools)
        scanner.platformTable = table
        let snapshot = try SnapshotScanner(scanner: scanner, build: SnapshotHarness.build).scan(
            packageAt: package.root,
            configurationFile: nil,
            git: SnapshotHarness.git(commit: "c1"),
            toolchain: SnapshotHarness.toolchain,
            date: SnapshotHarness.date
        )
        let store = try SnapshotStore(at: directory.appendingPathComponent(name))
        return try store.load(id: try store.save(snapshot))
    }

    /// The `swiftstats` collector's options in `snapshot`.
    private static func options(_ snapshot: StoredSnapshot) -> [String] {
        snapshot.info.collectors.first { $0.name == SwiftStatsCollector.name }?.options ?? []
    }

    @Test("a stored snapshot's swiftstats options end with the platform table, as its metrics record it")
    func tableOption() throws {
        let directory = try SnapshotHarness.temporaryDirectory("Options")
        defer { try? FileManager.default.removeItem(at: directory) }
        let package = try TemporaryPackage(Self.files)
        defer { package.remove() }

        let snapshot = try Self.stored(
            package,
            table: .file(PlatformTableLocatorTests.fixtureTable),
            store: "stats.sqlite",
            in: directory
        )

        #expect(Self.options(snapshot).suffix(2) == [
            "swiftlint ignores case statements: false",
            "coupling platform table: fixture"
        ])
        let report = try SnapshotStore(at: directory.appendingPathComponent("stats.sqlite")).report(id: snapshot.id)
        #expect(report.metrics.platformTable == "fixture")
        #expect(report.metrics.couplingDefinition == "coupling-2")
        #expect(report.metrics.swiftSyntax == "603.0.2")
        #expect(report.warnings.isEmpty)
    }

    @Test("""
        a scan that finds no table records missing, says why, and doesn't compare with one that found it, \
        for different options
        """)
    func missingTable() throws {
        let directory = try SnapshotHarness.temporaryDirectory("Options")
        defer { try? FileManager.default.removeItem(at: directory) }
        let empty = directory.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let package = try TemporaryPackage(Self.files)
        defer { package.remove() }

        let found = try Self.stored(
            package,
            table: .file(PlatformTableLocatorTests.fixtureTable),
            store: "found.sqlite",
            in: directory
        )
        let missing = try Self.stored(package, table: .candidates([empty]), store: "missing.sqlite", in: directory)

        #expect(Self.options(missing).last == "coupling platform table: missing")
        let report = try SnapshotStore(at: directory.appendingPathComponent("missing.sqlite")).report(id: missing.id)
        #expect(report.metrics.platformTable == "missing")
        #expect(report.warnings == [PlatformTableLocator.missingWarning(looked: [empty], undecodable: [])])
        let own = SnapshotDiff.diff(found, missing).collectors.first { $0.name == SwiftStatsCollector.name }
        #expect(own?.outcome == .notComparable)
        #expect(own?.reason == "different options")
    }
}
