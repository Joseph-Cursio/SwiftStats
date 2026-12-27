import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Tests per public function (PRD §7.8).
extension StatsSteps {
    /// The columns of a table of the public functions' tests.
    enum LinkedTestsColumn: String, CaseIterable {
        /// The function's key.
        case function
        /// How many tests are linked to it.
        case tests
        /// How many of them refer to it themselves.
        case direct
    }

    /// Defines the steps about the tests of each public function.
    static func defineLinkedTestsSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats links the tests to the functions") { world, _ in
            world.linkedTests = try await world.linkTests(isIndexed: true)
        }
        try registry.define("SwiftStats links the tests to the functions without an index") { world, _ in
            world.linkedTests = try await world.linkTests(isIndexed: false)
        }
        try registry.define("the tests of the public functions are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LinkedTestsColumn.self)
            let actual = world.linkedTests.map { function in
                columns.map { column in
                    switch column {
                    case .function:
                        function.key

                    case .tests:
                        function.count.map { String($0.all) } ?? "reached generically"

                    case .direct:
                        function.count?.direct.map(String.init) ?? "not counted"
                    }
                }
            }
            try expectEqual(
                rows: actual,
                Array(table.rows.dropFirst()),
                what: "The public functions' tests",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// A public function and its tests.
    struct LinkedFunction: Sendable {
        /// Its key.
        let key: String
        /// Its tests; nil for one tests reach generically.
        let count: CoverageTestCount?
    }

    /// The tests of each public function of `files`, the sources of
    /// `package`, as `linkTests(isIndexed:)` gives them.
    private static func linkTests(
        package: DescribedPackage,
        files: [SwiftFile],
        isIndexed: Bool
    ) throws -> [LinkedFunction] {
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
        let linker = CoverageLinker(
            measured: measured,
            targets: targets,
            root: folder.root,
            containers: [],
            skipPatterns: [],
            index: try isIndexed ? folder.index() : nil
        )
        let ran = targets.filter(\.isTest).map(\.name)
        return measured.records.sorted { $0.key < $1.key }.compactMap { record in
            linker.link(of: record).map { link in
                LinkedFunction(key: record.key, count: linker.linkedTests(of: record, link: link, targets: ran))
            }
        }
    }

    /// The scenario's files as a package: a test target for each module
    /// with files under `Tests/`, which depends on every library, and a
    /// library for each other, the libraries first, each in the order
    /// written.
    func describedTargets() throws -> [DescribedTarget] {
        var sources: [(module: String, paths: [String])] = []
        for file in try requireFiles() {
            if let index = sources.firstIndex(where: { $0.module == file.module }) {
                sources[index].paths.append(file.path)
            } else {
                sources.append((file.module, [file.path]))
            }
        }
        let isTest = { (paths: [String]) in paths.allSatisfy { $0.hasPrefix("Tests/") } }
        let libraries = sources.filter { isTest($0.paths) == false }.map(\.module)
        let targets = sources.map { module, paths in
            DescribedTarget(
                name: module,
                type: isTest(paths) ? "test" : "library",
                moduleType: "SwiftTarget",
                path: "",
                sources: paths,
                targetDependencies: isTest(paths) ? libraries : []
            )
        }
        return targets.filter { $0.type != "test" } + targets.filter { $0.type == "test" }
    }

    /// The tests of each public function of the scenario's files, by key,
    /// when every test target ran every function: linked by the index the
    /// compiler writes when `isIndexed`, by names otherwise.
    func linkTests(isIndexed: Bool) async throws -> [LinkedFunction] {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let files = try requireFiles()
        return try await OwnThread.run { try Self.linkTests(package: package, files: files, isIndexed: isIndexed) }
    }
}
