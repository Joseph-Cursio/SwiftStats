import Foundation
@testable import SwiftStatsCore
import Testing

/// SwiftLint under a configuration with an `included` list (PRD §7.7, issue
/// 196): for each folder it is given it lints the whole list.
@Suite("SwiftLint's included list")
struct SwiftLintIncludedTests {
    /// One force cast, on its first line.
    static let source = "func cast(_ value: Any) -> Int { value as! Int }\n"
    /// The paths of the adapter's runs here.
    private static let paths = ["Sources/Lib", "Tests/LibTests"]
    /// The options of a run on them, without the last.
    private static let options = [
        "lint --reporter json --quiet --force-exclude --config .swiftlint.yml Sources/Lib Tests/LibTests",
        "config: the package's .swiftlint.yml"
    ]

    /// A package with a force cast in each of two targets and in a folder of
    /// no target, under `configuration`.
    private static func package(configuration: String) throws -> TemporaryPackage {
        try TemporaryPackage([
            "Sources/Lib/Store.swift": source,
            "Tests/LibTests/StoreTests.swift": source,
            "Examples/Example.swift": source,
            ".swiftlint.yml": configuration
        ])
    }

    /// SwiftLint's JSON for a `force_cast` in each of `files` of `package`.
    private static func report(_ files: [String], in package: TemporaryPackage) -> String {
        let violations = files.map { file in
            """
            {"character": 40, "file": "\(package.root.appendingPathComponent(file).path)", "line": 1,
             "reason": "Force casts", "rule_id": "force_cast", "severity": "Error", "type": "Force Cast"}
            """
        }
        return "[" + violations.joined(separator: ",") + "]"
    }

    /// The findings of a scan of `package` with `tool`, by file, and the
    /// collector's status.
    static func scan(
        _ package: TemporaryPackage,
        with tool: URL
    ) throws -> (files: [String], status: CollectorStatus) {
        let report = try package.scan(tools: ToolLocator { $0 == "swiftlint" ? tool : nil })
        let files = report.findings.filter { $0.tool == "swiftlint" }.flatMap(\.locations).map(\.file)
        return (files.sorted(), try #require(report.collectors.first { $0.name == "swiftlint" }))
    }

    @Test("a list is linted once, through an empty folder, and only the targets' files count")
    func listedOnce() throws {
        let package = try Self.package(configuration: "included: [Sources, Tests, Examples]\n")
        defer { package.remove() }
        let files = ["Examples/Example.swift", "Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"]
        let lint = Self.report(files, in: package)
        let tool = try FakeTool.make(outputs: ["0.65.1\n", lint], errorText: "", statuses: [0, 2])

        let found = try Self.scan(package, with: tool)

        #expect(found.files == ["Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"])
        #expect(found.status.options == Self.options + [SwiftLintAdapter.includedOption])
        #expect(FakeTool.arguments(of: tool).count == 2)
    }

    /// A configuration can allow that there is no file to lint, so an answer
    /// without findings doesn't say whether it has a list. The number of
    /// files does.
    @Test("an answer without findings is a list's when SwiftLint linted a file", arguments: [0, 1, 12])
    func emptyAnswer(_ linted: Int) throws {
        let package = try Self.package(configuration: "allow_zero_lintable_files: true\n")
        defer { package.remove() }
        let lint = Self.report(["Sources/Lib/Store.swift"], in: package)
        let tool = try FakeTool.make(
            outputs: ["0.65.1\n", "[]", lint],
            errorText: "Done linting! Found 0 violations, 0 serious in \(linted) file\(linted == 1 ? "" : "s").\n",
            statuses: [0, 0, 2]
        )

        let found = try Self.scan(package, with: tool)

        let isList = linted > 0
        #expect(found.files == (isList ? [] : ["Sources/Lib/Store.swift"]))
        #expect(found.status.options == Self.options + (isList ? [SwiftLintAdapter.includedOption] : []))
        #expect(FakeTool.arguments(of: tool).count == (isList ? 2 : 3))
    }

    @Test("the empty folder's run doesn't write the package's baseline, which the next run may read")
    func baseline() throws {
        let configuration = "allow_zero_lintable_files: true\nbaseline: b.json\nwrite_baseline: b.json\n"
        let package = try Self.package(configuration: configuration)
        defer { package.remove() }
        let tool = try FakeTool.make(outputs: ["0.65.1\n", "[]"], errorText: "", statuses: [0])

        _ = try Self.scan(package, with: tool)

        let arguments = FakeTool.arguments(of: tool)
        #expect(arguments.map { $0.contains("--write-baseline /") } == [false, true, false])
    }

    @Test("SwiftLint failing on the empty folder for another reason is reported")
    func failure() throws {
        let package = try Self.package(configuration: "included: [Sources]\n")
        defer { package.remove() }
        let tool = try FakeTool.make(outputs: ["0.65.1\n", "", "[]"], errorText: "it broke\n", statuses: [0, 1, 0])

        let found = try Self.scan(package, with: tool)

        #expect(found.status.state == .failed)
        #expect(found.status.reason?.contains("it broke") == true)
    }

    @Test("a violation without a file is kept, and one spelling's two violations are two")
    func repeats() throws {
        let package = try Self.package(configuration: "")
        defer { package.remove() }
        let files = ["Sources/Lib/Store.swift", "Sources/Lib/Store.swift", "Examples/Example.swift"]
        let linked = Self.report(files, in: package)
        let unplaced = """
            [{"reason": "Broken", "rule_id": "other", "severity": "Error", "type": "Other"}]
            """
        let violations = try [linked, unplaced].flatMap { try SwiftLintAdapter.decode(Data($0.utf8)) }
        let targets = Self.paths.map { path in
            TargetSummary(name: path, type: "library", isTest: false, path: path, files: [])
        }

        let findings = SwiftLintAdapter.ListedFiles(targets: targets, root: package.root)
            .findings(for: SwiftLintAdapter.Listed(violations: violations))

        #expect(findings.flatMap(\.places).map(\.file) == ["Sources/Lib/Store.swift", "Sources/Lib/Store.swift", ""])
    }

    /// What the adapter relies on, of the installed SwiftLint.
    @Test(
        "SwiftLint itself finds each force cast once, whatever names the list",
        .enabled(if: SwiftLintRunner.binary != nil, "needs swiftlint"),
        arguments: [
            ("", ["Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"]),
            ("included: [Sources, Tests, Examples]", ["Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"]),
            ("included: [Sources, Sources/Lib, 'T*s']", ["Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"]),
            ("included: [Sources]", ["Sources/Lib/Store.swift"]),
            ("included: [Examples]", []),
            ("{included: [Sources, Tests], excluded: [Tests]}", ["Sources/Lib/Store.swift"]),
            ("allow_zero_lintable_files: true", ["Sources/Lib/Store.swift", "Tests/LibTests/StoreTests.swift"])
        ]
    )
    func installed(_ configuration: String, _ files: [String]) throws {
        let binary = try #require(SwiftLintRunner.binary)
        // The list is in a file of its own, which the package's names.
        let package = try Self.package(configuration: "parent_config: lists.yml\nonly_rules: [force_cast]\n")
        defer { package.remove() }
        try configuration.write(
            to: package.root.appendingPathComponent("lists.yml"),
            atomically: true,
            encoding: .utf8
        )

        let found = try Self.scan(package, with: binary)

        #expect(found.status.state == .ran, "\(found.status)")
        #expect(found.files == files)
    }
}
