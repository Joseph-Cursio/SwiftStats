import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Property tests of functions (PRD §7.11).
extension StatsSteps {
    /// The columns of a table of the functions' property tests.
    enum PropertyTestsColumn: String, CaseIterable {
        /// The function's key.
        case function
        /// The names of the property tests that check it.
        case tests = "property tests"
    }

    /// Defines the steps about the property tests of each function.
    static func definePropertyTestSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats looks for the property tests of the functions") { world, _ in
            world.propertyTests = try world.findPropertyTests()
        }
        try registry.define("the property tests are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: PropertyTestsColumn.self)
            let actual = world.propertyTests.map { function in
                columns.map { column in
                    switch column {
                    case .function:
                        function.key

                    case .tests:
                        function.tests.isEmpty ? "none" : function.tests.joined(separator: ", ")
                    }
                }
            }
            try expectEqual(
                rows: actual,
                Array(table.rows.dropFirst()),
                what: "The functions' property tests",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// A function and the property tests that check it.
    struct PropertyCheckedFunction {
        /// Its key.
        let key: String
        /// The tests' names, sorted.
        let tests: [String]
    }

    /// The property tests of each function of the scenario's files that is
    /// outside the test targets, by key.
    func findPropertyTests() throws -> [PropertyCheckedFunction] {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let folder = try CompiledFiles(package: package, files: try requireFiles(), dependencies: [])
        defer { folder.remove() }
        let targets = TargetResolver.resolve(package)
        let measured = PackageScanner.measure(
            targets,
            root: folder.root,
            configuration: SwiftStatsConfiguration(),
            moduleNames: ModuleNames(targets: package.targets),
            platformTable: .located
        )
        let names = Dictionary(measured.records.map { ($0.key, $0.name) }) { first, _ in first }
        let links = PropertyTestLinks(measured: measured, findings: [], targets: targets)
        return measured.records.filter { $0.role == .production }.sorted { $0.key < $1.key }.map { record in
            let tests = links.handwrittenTests(checkingAnyOf: [record], in: record.module)
            return PropertyCheckedFunction(key: record.key, tests: tests.map { names[$0] ?? $0 }.sorted())
        }
    }
}
