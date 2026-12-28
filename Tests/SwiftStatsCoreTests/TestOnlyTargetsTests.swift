import Foundation
@testable import SwiftStatsCore
import Testing

/// The targets only test targets depend on (issue 183), on hand-made
/// targets: which are left out of test-only production code, and what its
/// funnel says of them.
@Suite("Targets only test targets depend on")
struct TestOnlyTargetsTests {
    /// The target `name` of `type`, which depends on `dependencies`.
    private static func target(_ name: String, _ type: String, on dependencies: [String]) -> TargetSummary {
        TargetSummary(
            name: name,
            type: type,
            isTest: type == "test",
            path: name,
            files: ["\(name)/File.swift"],
            dependencies: dependencies
        )
    }

    /// The names of `targets`' ones only test targets depend on, when no
    /// library product offers any.
    private static func names(_ targets: [TargetSummary]) -> Set<String> {
        TestOnlyTargets.names(in: targets, libraryModules: [])
    }

    @Test("a library that only test targets depend on is one, whether one test target does or several")
    func testsOnly() {
        #expect(Self.names([
            Self.target("Helpers", "library", on: []),
            Self.target("KitTests", "test", on: ["Helpers"]),
            Self.target("MoreTests", "test", on: ["Helpers"])
        ]) == ["Helpers"])
    }

    @Test("a library that a test target and an executable, macro, plugin or snippet depend on isn't one", arguments: [
        "executable", "macro", "plugin", "snippet"
    ])
    func production(type: String) {
        #expect(Self.names([
            Self.target("Helpers", "library", on: []),
            Self.target("Tool", type, on: ["Helpers"]),
            Self.target("KitTests", "test", on: ["Helpers"])
        ]).isEmpty)
    }

    @Test("a library that a library product offers, or that one of its targets depends on, isn't one")
    func libraryProduct() {
        let targets = [
            Self.target("Core", "library", on: []),
            Self.target("Kit", "library", on: ["Core"]),
            Self.target("KitTests", "test", on: ["Core", "Kit"])
        ]

        #expect(TestOnlyTargets.names(in: targets, libraryModules: ["Kit"]).isEmpty)
        #expect(TestOnlyTargets.names(in: targets, libraryModules: ["Core"]) == ["Kit"])
        #expect(TestOnlyTargets.names(in: targets, libraryModules: []) == ["Core", "Kit"])
    }

    @Test("a library nothing depends on isn't one, nor is a helper that one depends on")
    func unused() {
        #expect(Self.names([Self.target("Kit", "library", on: [])]).isEmpty)
        #expect(Self.names([
            Self.target("Helpers", "library", on: []),
            Self.target("Umbrella", "library", on: ["Helpers"]),
            Self.target("KitTests", "test", on: ["Helpers"])
        ]).isEmpty)
    }

    @Test("a helper that only another helper depends on is one, unless production code reaches the outer one")
    func chain() {
        let helpers = [
            Self.target("Inner", "library", on: []),
            Self.target("Outer", "library", on: ["Inner"]),
            Self.target("KitTests", "test", on: ["Outer"])
        ]

        #expect(Self.names(helpers) == ["Inner", "Outer"])
        #expect(Self.names(helpers + [Self.target("Tool", "executable", on: ["Outer"])]).isEmpty)
    }

    @Test("an executable, macro or plugin that only tests depend on isn't one, and test targets never are")
    func otherTypes() {
        #expect(Self.names([
            Self.target("Tool", "executable", on: []),
            Self.target("Macros", "macro", on: []),
            Self.target("Plugin", "plugin", on: []),
            Self.target("BaseTests", "test", on: []),
            Self.target("KitTests", "test", on: ["BaseTests", "Macros", "Plugin", "Tool"])
        ]).isEmpty)
        #expect(Self.names([]).isEmpty)
    }

    @Test("the funnel's term names the targets in order, and none when nothing was counted out")
    func term() {
        #expect(TestOnlyTargets.term(0, names: []) == "0 in targets only test targets depend on")
        #expect(TestOnlyTargets.term(3, names: ["Support", "Helpers"])
            == "3 in targets only test targets depend on (Helpers, Support)")
    }
}
