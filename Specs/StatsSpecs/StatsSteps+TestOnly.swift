import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Test-only production code (PRD §8).
extension StatsSteps {
    /// The columns of `Then the functions are used by:`.
    enum UserColumn: String, CaseIterable {
        /// The function's key.
        case function
        /// What refers to it.
        case usedBy = "used by"
    }

    /// Defines the steps about functions only tests use.
    static func defineTestOnlySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats looks for functions that only tests use") { world, _ in
            world.testOnly = try await world.findTestOnly()
        }
        try registry.define("the functions are used by:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: UserColumn.self)
            let actual = try world.require(world.testOnly).functions.map { function in
                columns.map { column in
                    switch column {
                    case .function:
                        function.key

                    case .usedBy:
                        function.usedBy
                    }
                }
            }
            try expectEqual(
                rows: actual,
                try includedRows(of: table),
                what: "The functions",
                header: table.header
            )
        }
        try registry.define("the report on them counts {string}") { world, context in
            let counted = context.arguments.map(\.text).joined()
            let rule = try world.require(world.testOnly).rule
            // "1 with" isn't in "11 with".
            let isCounted = rule.ranges(of: counted).contains { range in
                rule[..<range.lowerBound].last?.isNumber != true
            }
            try expect(isCounted, "The report doesn't say that. It says: \(rule)")
        }
    }
}

extension StatsWorld {
    /// What a When step found of the functions only tests use.
    struct TestOnlyFunctions {
        /// The functions outside `Tests/` and generated files, by key.
        let functions: [UsedFunction]
        /// The signal's rule, as the report states it.
        let rule: String
    }

    /// A function and what uses it.
    struct UsedFunction {
        /// Its key.
        let key: String
        /// `tests only`, `production code`, `only the code around it` or
        /// `no other code`; `left out` for one the signal doesn't judge.
        let usedBy: String
    }

    /// What `verdict` says uses a function.
    private static func user(for verdict: TestOnlyProduction.Verdict) -> String {
        switch verdict {
        case .excluded, .withoutUSR:
            "left out"

        case .listed:
            "tests only"

        case .local:
            "only the code around it"

        case .production:
            "production code"

        case .unreferenced:
            "no other code"
        }
    }

    /// What `read` reads back from the store holding a scan with the index
    /// the compiler writes for `files`, the sources of `package`, under
    /// `.swiftstats.yml`'s text `configuration` when there is one, given
    /// the snapshot's ID.
    static func indexed<Reading>(
        package: DescribedPackage,
        files: [SwiftFile],
        configuration text: String?,
        read: (SnapshotStore, Int64) throws -> Reading
    ) throws -> Reading {
        let folder = try CompiledFiles(package: package, files: files, dependencies: [])
        defer { folder.remove() }
        let settings = folder.root.appendingPathComponent(SwiftStatsConfiguration.fileName)
        try text.map { try Data($0.utf8).write(to: settings) }
        let configuration = try text.map { try SwiftStatsConfiguration.parse($0, path: settings.path) }
            ?? SwiftStatsConfiguration()
        let targets = PackageScanner.excluding(TargetResolver.resolve(package), by: configuration).targets
        let measured = PackageScanner.measure(
            targets,
            root: folder.root,
            configuration: configuration,
            moduleNames: ModuleNames(targets: package.targets),
            platformTable: .located
        )
        let index = try folder.indexReport(of: measured, targets: targets)
        try Data("// swift-tools-version: 6.0\n".utf8).write(to: folder.root.appendingPathComponent("Package.swift"))
        let scanner = PackageScanner(
            describer: CoveredRun.Describer(package: package),
            tools: ToolLocator { _ in nil }
        )
        let scanned = try SnapshotScanner(scanner: scanner, build: SwiftStatsBuild(identity: "specs", label: nil))
            .scan(packageAt: folder.root, configurationFile: text == nil ? nil : settings)
        let run = CollectorRunInfo(
            name: IndexAdapter.name,
            state: .ran,
            reason: nil,
            version: nil,
            identity: nil,
            identityLabel: nil,
            options: IndexAdapter.options,
            durationMilliseconds: 0
        )
        let status = CollectorStatus(name: run.name, state: run.state, version: nil, reason: nil, options: run.options)
        let store = try SnapshotStore(at: folder.root.appendingPathComponent("stats.sqlite"))
        return try read(store, try store.save(ScannedSnapshot(
            info: scanned.info.with(run: run),
            report: scanned.report.with(index: IndexRows.normalized(index), status: status)
        )))
    }

    /// What the report on the scenario's files says of the functions only
    /// tests use.
    func findTestOnly() async throws -> TestOnlyFunctions {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let files = try requireFiles()
        let configuration = configurationText
        let snapshot = try await OwnThread.run {
            try Self.indexed(package: package, files: files, configuration: configuration) { store, id in
                try store.load(id: id)
            }
        }
        let inputs = SignalInputs(snapshot: snapshot)
        let signal = SignalEngine.signals(of: inputs, thresholds: SignalThresholds())
            .first { $0.name == .testOnlyProduction }
        guard let signal, signal.leftOut == nil, let index = inputs.snapshot.index?.report else {
            throw StepFailure("The report leaves the signal out: \(signal?.leftOut ?? "no reason given")")
        }
        let functions = TestOnlyProduction.judged(inputs, index: index)
            .map { UsedFunction(key: $0.row.key, usedBy: Self.user(for: $0.verdict)) }
            .sorted { $0.key < $1.key }
        try expect(
            functions.filter { $0.usedBy == "tests only" }.map(\.key) == signal.items.map(\.subject).sorted(),
            "The report lists other functions: \(signal.items.map(\.subject))"
        )
        return TestOnlyFunctions(functions: functions, rule: signal.rule)
    }
}
