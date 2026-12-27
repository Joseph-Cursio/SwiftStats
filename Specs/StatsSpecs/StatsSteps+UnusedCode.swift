import Gherkin
@testable import SwiftStatsCore

/// Unused code, which outskirts finds (PRD §7.6a).
extension StatsSteps {
    /// The column of a table of modules.
    enum UsedModuleColumn: String, CaseIterable {
        /// The module's name.
        case module
    }

    /// Defines the steps about unused code.
    static func defineUnusedCodeSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the file {word} of module {word} is a link to {word}") { world, context in
            let names = context.arguments.map(\.text)
            try world.link(names[0], module: names[1], to: names.last ?? "")
        }
        try registry.define("SwiftStats decides whose public code counts as used") { world, _ in
            world.modulesInUse = try await world.findModulesInUse()
        }
        try registry.define("the public code of these modules counts as used:") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: UsedModuleColumn.self)
            try expectEqual(
                rows: try world.require(world.modulesInUse).names.map { [$0] },
                try includedRows(of: table),
                what: "The modules",
                header: table.header
            )
        }
        try registry.define("outskirts finds {int} of the package's {int} functions unused") { world, context in
            let counts = context.arguments.compactMap { Int($0.text) }
            let warning = try StatsWorld.unusedCodeWarning(unused: counts[0], of: counts[1], generated: 0)
            world.unusedCodeWarning = .some(warning)
        }
        try registry.define(
            "outskirts finds {int} of the package's {int} functions unused, all in a generated file"
        ) { world, context in
            let counts = context.arguments.compactMap { Int($0.text) }
            let warning = try StatsWorld.unusedCodeWarning(unused: counts[0], of: counts[1], generated: counts[0])
            world.unusedCodeWarning = .some(warning)
        }
        try registry.define("the report warns {string}") { world, context in
            let warning = try world.require(world.unusedCodeWarning)
            try expectEqual([warning ?? "no warning"], [try text(context)], what: "The warning")
        }
        try registry.define("the report doesn't doubt it") { world, _ in
            let warning = try world.require(world.unusedCodeWarning)
            try expect(warning == nil, "It warns: \(warning ?? "")")
        }
    }
}

extension StatsWorld {
    /// What a When step found of the modules whose public code counts as
    /// used.
    struct ModulesInUse {
        /// Their names, sorted.
        let names: [String]
    }

    /// The warning on a package of `count` functions, the first `unused` of
    /// which outskirts finds unused, and the first `generated` of which are
    /// in a generated file; nil when there is none.
    static func unusedCodeWarning(unused: Int, of count: Int, generated: Int) throws -> String? {
        let world = StatsWorld()
        let source = { (numbers: Range<Int>) in numbers.map { "func f\($0)() {}" }.joined(separator: "\n") }
        try world.write(source(0..<generated), to: "Sources/Kit/Made.swift", module: "Kit")
        try world.write(source(generated..<count), to: "Sources/Kit/Own.swift", module: "Kit")
        let files = world.files.map { file in
            FileRecord(
                path: file.path,
                module: file.module,
                lines: 0,
                strippedLines: 0,
                generated: file.path.hasSuffix("Made.swift"),
                sha256: ""
            )
        }
        let records = try world.collectFunctions().records
        let report = DeadCodeReport(
            version: PeripheryAdapter.checkedVersion,
            runs: [],
            declarations: [],
            records: records.prefix(unused).enumerated().map { index, record in
                DeadCodeRecord(key: record.key, run: .roots, declaration: index + 1, via: .usr)
            },
            dropped: [:],
            deadLines: [:]
        )
        return report.doubt(records: records, files: files)
    }

    /// The folder `path`, a local package's, from the package's own, with a
    /// slash at its end, as the files in it start.
    private static func folderFromPackage(_ path: String) -> String {
        if path.hasPrefix(packageRoot + "/") {
            return String(path.dropFirst(packageRoot.count + 1)) + "/"
        }
        return path == "/" ? "../" : ".." + path + "/"
    }

    /// Makes the file at `path`, of `module`, a link to the scenario's file
    /// at `target`.
    func link(_ path: String, module: String, to target: String) throws {
        guard let file = files.first(where: { $0.path == target }) else {
            throw StepFailure("There is no file \(target) to link to yet.")
        }
        try expect(files.contains { $0.path == path } == false, "\(path) is written twice.")
        files.append(SwiftFile(path: path, module: module, source: file.source, link: target))
    }

    /// The modules whose public code outskirts is told to take as used,
    /// when the package's modules are a library product and the files in a
    /// local package's folder are that package's.
    func findModulesInUse() async throws -> ModulesInUse {
        let folders = localPackages.map { Self.folderFromPackage($0.path) }
        let direct = localPackages.filter { indirectPackages.contains($0.path) == false }
        let targets = try describedTargets()
        let isDependency = { (target: DescribedTarget) in
            target.sources.contains { source in folders.contains { source.hasPrefix($0) } }
        }
        let own = targets.filter { isDependency($0) == false }
        let dependencies = targets.filter(isDependency)
        let package = DescribedPackage(
            name: "Package",
            targets: own,
            dependencies: direct.map { Self.folderFromPackage($0.path) }.map { folder in
                DescribedDependency(
                    identity: folder,
                    type: DescribedDependency.localType,
                    location: folder,
                    requirement: nil
                )
            },
            products: [
                DescribedProduct(name: "Package", kind: IndexAdapter.libraryKind, targets: own.map(\.name))
            ]
        )
        let files = try requireFiles()
        return try await OwnThread.run {
            let folder = try CompiledFiles(package: package, files: files, dependencies: dependencies)
            defer { folder.remove() }
            try folder.list(packagesIn: folders)
            let resolved = TargetResolver.resolve(package)
            let measured = PackageScanner.measure(
                resolved,
                root: folder.root,
                configuration: SwiftStatsConfiguration(),
                moduleNames: ModuleNames(targets: package.targets),
                platformTable: .located
            )
            let run = try folder.indexRun(of: measured, targets: resolved)
            guard let report = run.report else {
                throw StepFailure("The index doesn't read: \(run.timed.result.status.reason ?? "no reason given")")
            }
            let units = PeripheryUnits(index: report, run: run)
            return ModulesInUse(names: (units.retained + units.dependencies).sorted())
        }
    }
}
