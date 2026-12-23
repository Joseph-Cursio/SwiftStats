import Foundation
@testable import SwiftStatsCore
import Testing

/// What each T1 build must compile again (issue 144) against a fake
/// toolchain: the root package's plugins in SwiftPM's own cache, whose
/// warnings a build that doesn't compile them leaves out.
@Suite("Root build products")
struct RootBuildProductsTests {
    /// The describe of a package with a plugin whose C99 name differs from
    /// its name, a second plugin, and a library.
    private static let describe = #"{"name":"IndexFixture","targets":["#
        + #"{"name":"IndexCore","c99name":"IndexCore","type":"library","path":"Sources/IndexCore"},"#
        + #"{"name":"my-gen","c99name":"my_gen","type":"plugin","path":"Plugins/my-gen"},"#
        + #"{"name":"Format","type":"plugin","path":"Plugins/Format"}]}"#

    /// A passing build of that package.
    private static func scenario() throws -> FakeToolchain.BuildScenario {
        var scenario = try FakeToolchain.recordedBuild()
        scenario.describe = describe
        return scenario
    }

    /// The plugin cache of the package at `root`.
    private static func cache(_ root: URL) -> URL {
        root.appendingPathComponent(".swiftstats/index-build/plugins/cache")
    }

    /// Writes the files SwiftPM caches for the plugins named `names`, by
    /// C99 name, for the package at `root`.
    private static func plant(_ names: [String], root: URL) throws {
        let cache = cache(root)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        for name in names {
            for suffix in ["", "-state.json", ".dia"] {
                try Data().write(to: cache.appendingPathComponent(name + suffix))
            }
            try FileManager.default.createDirectory(
                at: cache.appendingPathComponent(name + ".dSYM/Contents"),
                withIntermediateDirectories: true
            )
        }
    }

    /// What the plugin cache of the package at `root` holds, sorted.
    private static func cached(_ root: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: cache(root).path).sorted()
    }

    @Test("""
        the root package's compiled plugins, named by C99 name, are removed before the build, while a \
        dependency's and one named like a library stay, and nothing is noted of them
        """)
    func rootPlugins() throws {
        try BuildHarness.run(try Self.scenario()) { root in
            try Self.plant(["my_gen", "Format", "DepGen", "Formatter", "IndexCore"], root: root)
        } check: { outcome in
            #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
            #expect(outcome.run.products?.notes.isEmpty == true)
            #expect(outcome.built)
            let left = try Self.cached(outcome.realRoot)
            #expect(left == [
                "DepGen", "DepGen-state.json", "DepGen.dSYM", "DepGen.dia",
                "Formatter", "Formatter-state.json", "Formatter.dSYM", "Formatter.dia",
                "IndexCore", "IndexCore-state.json", "IndexCore.dSYM", "IndexCore.dia"
            ])
        }
    }

    @Test("a plugin with only some of its files cached, a dangling link among them, loses those")
    func partialCache() throws {
        try BuildHarness.run(try Self.scenario()) { root in
            let cache = Self.cache(root)
            try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
            try Data().write(to: cache.appendingPathComponent("my_gen-state.json"))
            try FileManager.default.createSymbolicLink(
                atPath: cache.appendingPathComponent("Format").path,
                withDestinationPath: "missing"
            )
        } check: { outcome in
            #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
            let left = try Self.cached(outcome.realRoot)
            #expect(left.isEmpty)
        }
    }

    @Test("a compiled plugin that can't be removed fails the build rather than leaving its warnings out")
    func pluginKept() throws {
        var locked: URL?
        defer {
            if let locked {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
            }
        }
        try BuildHarness.run(try Self.scenario()) { root in
            try Self.plant(["my_gen"], root: root)
            let cache = Self.cache(root)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cache.path)
            locked = cache
        } check: { outcome in
            #expect(outcome.run.status.state == .failed)
            let reason = try #require(outcome.run.status.reason)
            #expect(reason.hasPrefix("could not remove the root package's compiled plugins: "))
            #expect(reason.contains(outcome.realRoot.path) == false)
            #expect(outcome.built == false)
        }
    }
}
