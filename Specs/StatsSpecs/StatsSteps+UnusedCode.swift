import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Unused code, which outskirts finds (PRD §7.6a).
extension StatsSteps {
    /// The column of a table of modules.
    enum UsedModuleColumn: String, CaseIterable {
        /// The module's name.
        case module
    }

    /// The columns of `When outskirts lists as unused:`.
    enum UnusedCodeColumn: String, CaseIterable {
        /// What it declares, in outskirts' words.
        case kind
        /// Its name.
        case name
        /// Its file and line.
        case place
    }

    /// The columns of `Then the report leaves out:`.
    enum LeftOutColumn: String, CaseIterable {
        /// Its name.
        case name
        /// Its file and line.
        case place
        /// Why it is left out.
        case reason
    }

    /// The columns of `Then the report lists as unused:`.
    enum ListedColumn: String, CaseIterable {
        /// Its name.
        case name
        /// Its file and line.
        case place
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
        try defineLeftOutCodeSteps(in: &registry)
    }

    /// Defines the steps about unused code the report leaves out.
    private static func defineLeftOutCodeSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("outskirts lists as unused:") { world, context in
            let table = try context.dataTable()
            let columns = try columns(of: table, as: UnusedCodeColumn.self)
            try expect(columns.count == UnusedCodeColumn.allCases.count, "The table needs a kind, a name and a place.")
            let listed = try includedRows(of: table).map { row in
                let cells = Dictionary(uniqueKeysWithValues: zip(columns, row))
                return StatsWorld.UnusedCode(
                    kind: cells[.kind] ?? "",
                    name: cells[.name] ?? "",
                    place: cells[.place] ?? "",
                    reason: nil
                )
            }
            world.unusedCode = try await world.judge(listed)
        }
        try registry.define("the report leaves out:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LeftOutColumn.self)
            let leftOut = try world.require(world.unusedCode).code.filter { $0.reason != nil }
            try expectEqual(
                rows: leftOut.map { code in
                    columns.map { column in
                        switch column {
                        case .name:
                            code.name

                        case .place:
                            code.place

                        case .reason:
                            code.reason ?? ""
                        }
                    }
                },
                try includedRows(of: table),
                what: "What is left out",
                header: table.header
            )
        }
        try registry.define("the report lists as unused:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: ListedColumn.self)
            let listed = try world.require(world.unusedCode).code.filter { $0.reason == nil }
            try expectEqual(
                rows: listed.map { code in columns.map { $0 == .name ? code.name : code.place } },
                try includedRows(of: table),
                what: "The unused code",
                header: table.header
            )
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

    /// A declaration outskirts lists as unused.
    struct UnusedCode {
        /// What it declares, in outskirts' words.
        let kind: String
        /// Its name.
        let name: String
        /// Its file and line, as `Sources/Kit/Kit.swift:3`.
        let place: String
        /// Why the report leaves it out; nil when it lists it, or before
        /// that is known.
        let reason: String?

        /// The same, left out for `reason`, or listed when it is nil.
        func leftOut(for reason: String?) -> Self {
            Self(kind: kind, name: name, place: place, reason: reason)
        }
    }

    /// What a When step found of the code outskirts lists as unused.
    struct JudgedCode {
        /// Each declaration, in the order listed.
        let code: [UnusedCode]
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

    /// What the report says of a class of declarations; nil when it lists
    /// them as unused.
    private static func reason(for entryClass: PeripheryEntryClass) -> String? {
        switch entryClass {
        case .coding:
            "Codable support"

        case .marked:
            "marked as kept"

        case .production:
            nil

        default:
            entryClass.rawValue
        }
    }

    /// outskirts' entry for `code`, with the symbol `index` gives the
    /// function there.
    private static func entry(
        for code: UnusedCode,
        files: [SwiftFile],
        records: [FunctionRecord],
        index: IndexReport
    ) throws -> PeripheryEntry {
        let parts = code.place.split(separator: ":").map(String.init)
        let baseName = String(code.name.prefix { $0 != "(" })
        guard let file = files.first(where: { $0.path == parts.first }),
            let line = parts.last.flatMap({ Int($0) }), line > 0,
            let text = file.source.split(separator: "\n", omittingEmptySubsequences: false).dropFirst(line - 1).first,
            let found = text.firstRange(of: baseName) else {
            throw StepFailure("\(code.place) doesn't declare \(code.name).")
        }
        let position = SourcePosition(line: line, column: text[..<found.lowerBound].utf8.count + 1)
        let function = USRJoin.innermost(of: records.filter { $0.file == file.path }, holding: position)
        let usr = index.records.first { $0.key == function?.key }?.usr
        try expect(code.kind.hasPrefix("function.") == false || usr != nil, "The index has no \(code.name).")
        return PeripheryEntry(
            run: .roots,
            ordinal: 1,
            hint: DeadCodeMapper.unusedHint,
            hintText: nil,
            kind: code.kind,
            name: code.name,
            accessibility: "internal",
            attributes: [],
            modifiers: [],
            ids: [usr].compactMap(\.self),
            modules: [file.module],
            path: file.path,
            file: file.path,
            line: line,
            column: position.column,
            entryClass: .production
        )
    }

    /// What classing outskirts' entries on `package`, at `root`, needs.
    private static func context(
        _ root: URL,
        package: DescribedPackage,
        measured: ScanMeasurements
    ) -> PeripheryOutput.Context {
        PeripheryOutput.Context(
            root: root.path,
            scratch: root.appendingPathComponent(".build").path,
            package: package,
            modules: [:],
            files: Dictionary(uniqueKeysWithValues: measured.files.map { ($0.path, $0.module) }),
            changedFiles: [],
            records: measured.records,
            localUSRs: [],
            types: measured.types,
            markedLines: PackageScanner.parsedByPath(measured.parsed).mapValues(KeptMarks.lines(in:))
        )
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

    /// `listed` with why the report leaves each out. The files are
    /// compiled, so that a function has the symbol outskirts would give.
    func judge(_ listed: [UnusedCode]) async throws -> JudgedCode {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let files = try requireFiles()
        return try await OwnThread.run {
            let folder = try CompiledFiles(package: package, files: files, dependencies: [])
            defer { folder.remove() }
            let targets = TargetResolver.resolve(package)
            let measured = PackageScanner.measure(
                targets,
                root: folder.root,
                configuration: SwiftStatsConfiguration(),
                moduleNames: ModuleNames(targets: package.targets),
                platformTable: .located
            )
            let index = try folder.indexReport(of: measured, targets: targets)
            let context = Self.context(folder.root, package: package, measured: measured)
            return JudgedCode(code: try listed.map { code in
                let entry = try Self.entry(for: code, files: files, records: measured.records, index: index)
                let records = measured.records.filter { $0.file == entry.file }
                let entryClass = PeripheryOutput.entryClass(of: entry, context: context, records: records)
                return code.leftOut(for: Self.reason(for: entryClass))
            })
        }
    }
}
