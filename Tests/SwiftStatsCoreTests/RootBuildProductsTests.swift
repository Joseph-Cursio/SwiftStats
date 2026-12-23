import Foundation
@testable import SwiftStatsCore
import Testing

/// What each T1 build must compile again (issue 144) against a fake
/// toolchain: the root package's plugins in SwiftPM's own cache, and the
/// local packages in its folder, whose warnings a build that doesn't
/// compile them leaves out.
@Suite("Root build products")
struct RootBuildProductsTests {
    /// A build for which the list of what the last one compiled can't be read.
    private struct Unlisted {
        /// The build.
        let scenario: FakeToolchain.BuildScenario
        /// What the list's file holds; nil for no file.
        let list: String?
        /// Whether an earlier build left something.
        let isBuilt: Bool
        /// What the build notes.
        let notes: [String]
    }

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

    /// A passing build of a package with a local dependency.
    private static func localScenario() throws -> FakeToolchain.BuildScenario {
        var scenario = try FakeToolchain.recordedBuild()
        scenario.describe = #"{"name":"IndexFixture","targets":[],"dependencies":["#
            + #"{"identity":"one","type":"fileSystem","path":"@ROOT@/Local/one"}]}"#
        return scenario
    }

    /// Where the package at `root` keeps every package's intermediates.
    private static func intermediates(_ root: URL) -> URL {
        root.appendingPathComponent(".swiftstats/index-build/out/Intermediates.noindex")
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

    /// The package `name`, in the folder `path`.
    private static func package(_ name: String, at path: String) -> NestedPackages.Package {
        NestedPackages.Package(name: name, path: path)
    }

    /// Leaves something compiled of each package of `names`, for the
    /// package at `root`.
    private static func compile(_ names: [String], root: URL) throws {
        for name in names {
            try FileManager.default.createDirectory(
                at: intermediates(root).appendingPathComponent("\(name).build/stale"),
                withIntermediateDirectories: true
            )
        }
    }

    /// Those of `names` that `compile(_:root:)` left and are still there.
    private static func compiled(_ names: [String], root: URL) -> [String] {
        names.filter { FileClone.exists(intermediates(root).appendingPathComponent("\($0).build/stale")) }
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
            #expect(reason.hasPrefix("could not remove the package's compiled plugins: "))
            #expect(reason.contains(outcome.realRoot.path) == false)
            #expect(outcome.built == false)
        }
    }

    @Test("""
        the intermediates of local packages in the package's folder, by manifest name, are removed with the whole \
        plugin cache, whether or not the package still depends on one; those of other packages stay
        """)
    func nestedPackages() throws {
        let names = ["IndexFixture", "PkgOne", "one", "PkgTwo", "Beside", "Aggregate", "Git"]
        for scenario in [try Self.localScenario(), try Self.scenario()] {
            try BuildHarness.run(scenario) { root in
                try BuildHarness.list([
                    Self.package("IndexFixture", at: root.path),
                    Self.package("PkgOne", at: "\(root.path)/Local/one"),
                    Self.package("PkgTwo", at: "\(root.path)/Local/one/deep/two"),
                    Self.package("Beside", at: "\(root.path)Beside"),
                    Self.package("Git", at: "\(root.path)/.swiftstats/index-build/checkouts/git")
                ], root: root)
                try Self.plant(["PkgPlugin", "GitPlugin"], root: root)
                try Self.compile(names, root: root)
            } check: { outcome in
                #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
                let left = Self.compiled(names, root: outcome.realRoot)
                #expect(left == ["one", "Beside", "Aggregate", "Git"])
                #expect(FileClone.exists(Self.cache(outcome.realRoot)) == false)
            }
        }
    }

    @Test("a local package's intermediates are removed when no plugin was compiled")
    func nestedPackageWithoutPlugins() throws {
        try BuildHarness.run(try Self.localScenario()) { root in
            try BuildHarness.list([Self.package("PkgOne", at: "\(root.path)/Local/one")], root: root)
            try Self.compile(["IndexFixture", "PkgOne"], root: root)
        } check: { outcome in
            #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
            let left = Self.compiled(["PkgOne"], root: outcome.realRoot)
            #expect(left.isEmpty)
        }
    }

    @Test("a local package whose name differs from the package's only in case leaves nothing noted")
    func nestedPackageNamedAlike() throws {
        try BuildHarness.run(try Self.localScenario()) { root in
            try BuildHarness.list([Self.package("indexfixture", at: "\(root.path)/Local/one")], root: root)
            try Self.compile(["IndexFixture"], root: root)
        } check: { outcome in
            #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
            #expect(outcome.run.products?.complete == true)
            let left = Self.compiled(["IndexFixture"], root: outcome.realRoot)
            #expect(left.isEmpty)
        }
    }

    @Test("""
        a list of packages that is missing, unreadable or empty is noted, without failing the build, only when the \
        package has a local dependency and an earlier build left something
        """)
    func packagesNotListed() throws {
        let note = "warnings of local packages may be missing: <build>/manifest.pif doesn't list them"
        let local = try Self.localScenario()
        let cases = [
            Unlisted(scenario: local, list: nil, isBuilt: true, notes: [note]),
            Unlisted(scenario: local, list: "{}", isBuilt: true, notes: [note]),
            Unlisted(scenario: local, list: #"[{"contents":{"guid":"PACKAGE:one"}}]"#, isBuilt: true, notes: [note]),
            Unlisted(scenario: local, list: nil, isBuilt: false, notes: []),
            Unlisted(scenario: try Self.scenario(), list: nil, isBuilt: true, notes: [])
        ]
        for unlisted in cases {
            try BuildHarness.run(unlisted.scenario) { root in
                if unlisted.isBuilt {
                    try Self.compile(["IndexFixture", "PkgOne"], root: root)
                }
                if let list = unlisted.list {
                    try BuildHarness.write(list: list, root: root)
                }
            } check: { outcome in
                #expect(outcome.run.status.state == .ran && outcome.built)
                #expect(outcome.run.products?.notes == unlisted.notes)
                #expect(outcome.run.products?.complete == true)
            }
        }
    }
}
