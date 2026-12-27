import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's Swift files compiled for coverage with some code that uses
/// them, run once, and scanned with the coverage of that run and the risk
/// markers a stand-in for SwiftProjectLint finds. Xcode's selected compiler
/// is used, with no package manager, so a scenario takes a few seconds. A
/// second program can be compiled from the same files and run, as one the
/// tests started.
struct CoveredRun {
    /// A marker SwiftProjectLint finds.
    struct Finding {
        /// Its rule.
        let rule: String
        /// Its file.
        let file: String
        /// Its line.
        let line: Int
    }

    /// Describes the package the scenario's files make.
    struct Describer: PackageDescriber {
        /// The package.
        let package: DescribedPackage

        /// The package, wherever it is.
        func describePackage(at _: URL) -> DescribedPackage {
            package
        }
    }

    /// The module everything is compiled as when the files are all of one
    /// module, whatever its name.
    private static let module = "Covered"
    /// The compiler, measuring coverage.
    private static let compiler = ["swiftc", "-profile-generate", "-profile-coverage-mapping"]

    /// The folder everything is in.
    private let folder: URL
    /// The package's folder.
    private let root: URL
    /// The package.
    private let package: DescribedPackage
    /// Whether there is a program the tests started.
    private let startsProgram: Bool

    /// `files`, the sources of `package`, written to a new folder, beside
    /// `code`, which a program runs, and `started`, which a program it is
    /// taken to start does.
    init(
        package: DescribedPackage,
        files: [StatsWorld.SwiftFile],
        running code: String,
        starting started: String?
    ) throws {
        self.package = package
        startsProgram = started != nil
        let made = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        folder = URL(fileURLWithPath: IndexStoreReader.realPath(made.path))
        root = folder.appendingPathComponent("package")
        for file in files {
            try Self.write(file.source, to: root.appendingPathComponent(file.path))
        }
        try Self.write("// swift-tools-version: 6.0\n", to: root.appendingPathComponent("Package.swift"))
        let modules = package.targets.count > 1 ? package.targets.map(\.name) : []
        let imports = modules.map { "@testable import \($0)\n" }.joined()
        try Self.write(imports + code + "\n", to: folder.appendingPathComponent("main.swift"))
        if let started {
            try Self.write(imports + started + "\n", to: folder.appendingPathComponent("started/main.swift"))
        }
    }

    /// Writes `text` to `url`, in a new folder when it has none.
    private static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// SwiftProjectLint's JSON report of `findings`.
    private static func report(_ findings: [Finding]) throws -> String {
        let issues = findings.map { finding -> [String: Any] in
            [
                "category": "safety", "kind": "defect", "message": finding.rule, "ruleIdentifier": finding.rule,
                "ruleName": finding.rule, "severity": "Warning", "suggestion": "",
                "locations": [["filePath": finding.file, "lineNumber": finding.line]]
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "issues": issues, "schemaVersion": 1, "summary": ["totalIssues": issues.count],
            "tool": ["name": "SwiftProjectLint", "version": "0"]
        ])
        return String(bytes: data, encoding: .utf8) ?? ""
    }

    /// Runs `arguments` with `xcrun` in the folder.
    private func xcrun(_ arguments: [String]) throws -> Data {
        do {
            return try ProcessRunner.run(executable: "/usr/bin/xcrun", arguments: arguments, in: folder)
        } catch {
            throw StepFailure("The files don't compile, or there is no Xcode to compile them with: \(error)")
        }
    }

    /// Compiles the files of `target` as a module of its own, which can
    /// import those before it; its object file.
    private func compile(_ target: DescribedTarget) throws -> String {
        let object = folder.appendingPathComponent(target.name + ".o").path
        _ = try xcrun(
            Self.compiler + [
                "-c", "-whole-module-optimization", "-parse-as-library", "-enable-testing",
                "-module-name", target.name, "-emit-module", "-emit-module-path", target.name + ".swiftmodule",
                "-I", folder.path, "-o", object
            ] + target.sources.map { root.appendingPathComponent($0).path }
        )
        return object
    }

    /// Compiles and runs the program whose top-level code is in `code`, and
    /// gives its path and its profile's.
    private func run(_ code: String, as name: String) throws -> (program: String, profile: String) {
        let program = folder.appendingPathComponent(name).path
        let main = folder.appendingPathComponent(code).path
        let inputs = package.targets.count > 1
            ? try package.targets.map(compile)
            : package.targets.flatMap(\.sources).map { root.appendingPathComponent($0).path }
        _ = try xcrun(
            Self.compiler + ["-module-name", Self.module, "-I", folder.path, "-o", program] + inputs + [main]
        )
        let raw = folder.appendingPathComponent(name + ".raw").path
        _ = try ProcessRunner.run(
            executable: program,
            arguments: [],
            in: folder,
            environment: ["LLVM_PROFILE_FILE": raw]
        )
        let profile = folder.appendingPathComponent(name + ".profile").path
        _ = try xcrun(["llvm-profdata", "merge", "-sparse", raw, "-o", profile])
        return (program, profile)
    }

    /// How often the program the tests started entered each function.
    private func programCounts() throws -> [String: Int64] {
        let profile = try run("started/main.swift", as: "started-program").profile
        let shown = try xcrun(["llvm-profdata", "show", "--all-functions", "--counts", profile])
        return ProfileShow.counts(String(bytes: shown, encoding: .utf8) ?? "")
    }

    /// Runs the program, and gives `llvm-cov`'s export.
    private func export() throws -> CoverageExport {
        let (program, profile) = try run("main.swift", as: "program")
        return try CoverageExport.decode(try xcrun(["llvm-cov", "export", "-instr-profile", profile, program]))
    }

    /// The coverage of the run, as `scan --coverage` maps it.
    func coverage() throws -> CoverageReport {
        let targets = TargetResolver.resolve(package)
        let measured = PackageScanner.measure(
            targets,
            root: root,
            configuration: SwiftStatsConfiguration(),
            moduleNames: ModuleNames(targets: package.targets),
            platformTable: .located
        )
        let mapper = CoverageMapper(
            measured: measured,
            targets: targets,
            root: root,
            excluded: [],
            skipPatterns: [],
            index: nil
        )
        var profiles = CoverageProfiles(
            export: folder,
            bundles: [],
            testStatus: 0,
            hasExtraProfiles: false,
            counts: [:]
        )
        if startsProgram {
            profiles.programCounts = try programCounts()
        }
        return mapper.report(of: try export(), profiles: profiles) { _ in [:] }
    }

    /// The tool that finds `findings` on its first run, and none after it.
    private func tool(finding findings: [Finding]) throws -> URL {
        let tool = folder.appendingPathComponent("tool")
        try Self.write(try Self.report(findings), to: folder.appendingPathComponent("found"))
        try Self.write(try Self.report([]), to: folder.appendingPathComponent("nothing"))
        try Self.write(
            """
            #!/bin/sh
            here="$(dirname "$0")"
            cat "$here/found"
            cp "$here/nothing" "$here/found"
            """,
            to: tool
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        return tool
    }

    /// The package scanned with `findings` and the run's coverage, and a
    /// judge of its markers.
    func judged(_ findings: [Finding]) throws -> [(marker: RiskMarker, verdict: MarkerVerdict)] {
        let linter = try tool(finding: findings)
        let scanner = PackageScanner(
            describer: Describer(package: package),
            tools: ToolLocator { $0 == SwiftProjectLintAdapter.name ? linter : nil }
        )
        let scanned = try SnapshotScanner(scanner: scanner, build: SwiftStatsBuild(identity: "specs", label: nil))
            .scan(packageAt: root, configurationFile: nil)
        let coverage = try coverage()
        let status = CollectorStatus(name: CoverageAdapter.name, state: .ran, version: nil, reason: nil, options: [])
        let run = CollectorRunInfo(
            name: CoverageAdapter.name,
            state: .ran,
            reason: nil,
            version: nil,
            identity: nil,
            identityLabel: nil,
            options: ["map: " + CoverageMapper.rule],
            durationMilliseconds: 0
        )
        let store = try SnapshotStore(at: folder.appendingPathComponent("stats.sqlite"))
        let stored = try store.load(id: try store.save(ScannedSnapshot(
            info: scanned.info.with(run: run),
            report: scanned.report.with(coverage: coverage, status: status, warnings: [])
        )))
        let judge = MarkerJudge(stored, coverage: stored.coverage?.report ?? coverage)
        return RiskMarker.markers(in: stored.findings.filter(judge.isProduction)).map { ($0, judge.verdict($0)) }
    }

    /// Removes the folder.
    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}
