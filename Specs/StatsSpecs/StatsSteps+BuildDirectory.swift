import Foundation
import Gherkin
@testable import SwiftStatsCore

/// What each index build must compile again (PRD §7.7).
extension StatsSteps {
    /// The columns of `Given the package … with the targets:`.
    enum TargetColumn: String, CaseIterable {
        /// The target's name.
        case name
        /// Its type, as `swift package describe` gives it.
        case type
    }

    /// The columns of `Given the local packages it depends on:`.
    enum LocalPackageColumn: String, CaseIterable {
        /// The package's name.
        case name
        /// Its folder, from the package's own.
        case folder
        /// The local package that depends on it, when the package itself
        /// doesn't.
        case through
    }

    /// The column of a table of files.
    enum FileColumn: String, CaseIterable {
        /// A file's path from the build directory.
        case file
    }

    /// Defines the steps about what is left from scan to scan.
    static func defineBuildDirectorySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the package {word} with the targets:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: TargetColumn.self)
            let targets = try includedRows(of: table).map { row in
                let cells = Dictionary(uniqueKeysWithValues: zip(columns, row))
                return DescribedTarget(
                    name: cells[.name] ?? "",
                    type: cells[.type] ?? "",
                    moduleType: "",
                    path: "",
                    sources: []
                )
            }
            try world.keep(DescribedPackage(name: try text(context), targets: targets), at: \.package)
        }
        try registry.define("the local packages it depends on:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LocalPackageColumn.self)
            try world.expectFirst(world.localPackages.isEmpty)
            for row in try includedRows(of: table) {
                let cells = Dictionary(uniqueKeysWithValues: zip(columns, row))
                let package = StatsWorld.localPackage(cells[.name] ?? "", in: cells[.folder] ?? "")
                world.localPackages.append(package)
                if cells[.through]?.isEmpty == false {
                    world.indirectPackages.insert(package.path)
                }
            }
        }
        try registry.define("the last scan's build directory holds:") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: FileColumn.self)
            try world.makeBuildDirectory(holding: try includedRows(of: table).flatMap(\.self))
        }
        try registry.define("SwiftStats clears the build directory for the next build") { world, _ in
            let build = try world.require(world.buildDirectory)
            let package = try world.require(world.package)
            let nested = world.nestedPackages()
            _ = try RootBuildProducts(build: build, package: package, nested: nested, replacements: []).remove()
            world.clearedBuild = StatsWorld.ClearedBuild(files: try StatsWorld.files(in: build))
        }
        try registry.define("the build directory holds:") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: FileColumn.self)
            try expectEqual(
                rows: try world.require(world.clearedBuild).files.map { [$0] },
                Array(table.rows.dropFirst()),
                what: "The build directory's files",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// Every file under `directory`, by path from it, sorted.
    static func files(in directory: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: directory.path)
            .filter { FileClone.isDirectory(directory.appendingPathComponent($0)) == false }
            .sorted()
    }

    /// The package `name` whose folder is `folder` from the scenario's
    /// package.
    static func localPackage(_ name: String, in folder: String) -> NestedPackages.Package {
        let url = URL(fileURLWithPath: packageRoot + "/" + folder)
        return NestedPackages.Package(name: name, path: url.standardizedFileURL.path)
    }

    /// The names of the scenario's local packages in the package's folder.
    func nestedPackages() -> [String] {
        let build = Self.packageRoot + "/.swiftstats/index-build"
        return NestedPackages.names(of: localPackages, root: Self.packageRoot, build: build)
    }

    /// Makes the scenario's build directory, in a temporary folder, with
    /// empty files at `paths`.
    func makeBuildDirectory(holding paths: [String]) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try keep(directory, at: \.buildDirectory)
        for path in paths {
            let isInside = path.hasPrefix("/") == false && path.split(separator: "/").contains("..") == false
            try expect(isInside && path.isEmpty == false, "\"\(path)\" isn't a path in the build directory.")
            let file = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: file)
        }
    }
}
