//
//  OldLineEndingTests.swift
//  SwiftStatsCoreTests
//
//  A coverage run that llvm-cov ends with "malformed coverage data" (M5):
//  the Swift compiler writes such data for a file whose lines end in a
//  carriage return alone, and llvm-cov names no file, so the reason names
//  the files that have one.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The files a failed coverage run's reason names for their line endings.
@Suite("Old line endings and coverage")
struct OldLineEndingTests {
    /// What llvm-cov says.
    private static let malformed = "error: failed to load coverage: malformed coverage data"
    /// Lines that end in a carriage return alone.
    private static let old = "public func old() -> Int {\r    1\r}\r"

    /// The reason of a run that `state` and `reason` describe once the
    /// files with `sources`, by path, have been looked through.
    private static func reason(
        _ state: CollectorState,
        _ reason: String?,
        sources: [String: String]
    ) -> String? {
        let run = CoverageRun(
            status: CollectorStatus(name: "coverage", state: state, version: nil, reason: reason, options: []),
            executable: nil,
            identity: nil,
            milliseconds: 0,
            profiles: nil,
            export: nil
        )
        let files = sources.compactMap { SourceDecoding.parsedFile(Data($0.value.utf8), path: $0.key) }
        let root = FileManager.default.temporaryDirectory
        return PackageScanner.namingOldLineEndings(run, in: files, excluded: [], root: root).status.reason
    }

    /// The coverage collector's status in a scan whose llvm-cov says
    /// `malformed`, of a package with an old file in its library, one in
    /// its tests and `configuration` in its `.swiftstats.yml`.
    private static func scanned(configuration: String) throws -> CollectorStatus {
        var scenario = try FakeToolchain.recorded()
        scenario.failing = ["export"]
        let toolchain = try FakeToolchain.make(scenario)
        defer { toolchain.remove() }
        let cov = toolchain.directory.appendingPathComponent("usr/bin/llvm-cov")
        let script = try String(contentsOf: cov, encoding: .utf8)
        try Data(script.replacingOccurrences(of: "error: unable to export", with: Self.malformed).utf8).write(to: cov)
        let package = try TemporaryPackage([
            ".swiftstats.yml": "collectors:\n  coverage:\n    path: \(toolchain.proxy.path)\n" + configuration,
            "Sources/Lib/Lib.swift": "public func one() -> Int { 1 }\n",
            "Sources/Lib/Old.swift": Self.old,
            "Tests/LibTests/LibTests.swift": Self.old
        ])
        defer { package.remove() }

        let report = try PackageScanner(describer: package.describer, tools: SnapshotHarness.noTools)
            .scan(packageAt: package.root, tiers: .coverage)

        return try #require(report.collectors.first { $0.name == CoverageAdapter.name })
    }

    @Test(
        """
        a scan whose coverage run fails so names the package's files with old Mac line endings, tests included, \
        and those left out of the scan, which are compiled too
        """,
        arguments: ["", "excluded:\n  - Sources/Lib/Old.swift\n", "excluded:\n  - Tests\n  - Sources/Lib/Old.swift\n"]
    )
    func scan(configuration: String) throws {
        let status = try Self.scanned(configuration: configuration)
        #expect(status.state == .failed)
        #expect(status.reason == """
            `llvm-cov export -instr-profile <build>/swiftstats.profdata (2 bundles)` exited with status 1: \
            `\(Self.malformed)`; the likely cause is the old Mac line endings (a carriage return alone) in \
            `Sources/Lib/Old.swift`, `Tests/LibTests/LibTests.swift`, which the Swift compiler's coverage data can't \
            describe; change them to line feeds
            """)
    }

    @Test("a carriage return counts when no line feed follows it, at the file's end too")
    func loneReturns() {
        let hinted = { (source: String) in
            Self.reason(.failed, Self.malformed, sources: ["A.swift": source]) != Self.malformed
        }

        #expect(hinted(Self.old))
        #expect(hinted("let one = 1\r\nlet two = 2\r"))
        #expect(hinted("let one = 1\r\r\n"))
        #expect(hinted("let one = 1\r\nlet two = 2\r\n") == false)
        #expect(hinted("let one = 1\n") == false)
        #expect(hinted("") == false)
    }

    @Test("a run that failed for another reason, or didn't fail, keeps its reason")
    func otherRuns() {
        let sources = ["A.swift": Self.old]

        #expect(Self.reason(.failed, "error: Build failed", sources: sources) == "error: Build failed")
        #expect(Self.reason(.ran, nil, sources: sources) == nil)
    }

    @Test("the reason names the first five files, by path, and counts the others")
    func manyFiles() throws {
        let sources = Dictionary(uniqueKeysWithValues: (1...7).map { ("F\($0).swift", Self.old) })

        let reason = try #require(Self.reason(.failed, Self.malformed, sources: sources))

        #expect(reason.contains(" in `F1.swift`, `F2.swift`, `F3.swift`, `F4.swift`, `F5.swift` and 2 more, which "))
    }
}
