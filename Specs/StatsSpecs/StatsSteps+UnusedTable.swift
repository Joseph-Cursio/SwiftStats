import Foundation
import Gherkin
@testable import SwiftStatsCore

/// The report's table of unused declarations (PRD §7.6a).
extension StatsSteps {
    /// The columns of a table of what outskirts finds.
    enum FoundUnusedColumn: String, CaseIterable {
        /// The function's name.
        case function
        /// Whether outskirts finds it unused even when tests count as
        /// users.
        case withTests = "also when tests count as users"
    }

    /// The columns of a table of what the report lists.
    enum ListedUnusedColumn: String, CaseIterable {
        /// The declaration's name.
        case name
        /// Whether tests use it.
        case usedByTests = "used by tests"
    }

    /// Defines the steps about the table of unused declarations.
    static func defineUnusedTableSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("outskirts finds these functions unused:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: FoundUnusedColumn.self)
            let functions = try includedRows(of: table).map { row in
                let cells = Dictionary(uniqueKeysWithValues: zip(columns, row))
                let answer = cells[.withTests] ?? ""
                try expect(["no", "yes"].contains(answer), "\"\(answer)\" is neither yes nor no.")
                return (name: cells[.function] ?? "", withTests: answer == "yes")
            }
            world.unusedDeclarations = try StatsWorld.listedDeclarations(functions)
        }
        try registry.define("the report lists these unused declarations:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: ListedUnusedColumn.self)
            let listed = try world.require(world.unusedDeclarations).rows
            try expectEqual(
                rows: listed.map { row in columns.map { $0 == .name ? row.name : row.usedByTests } },
                Array(table.rows.dropFirst()),
                what: "The unused declarations",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// The table of unused declarations the report has.
    struct ListedDeclarations {
        /// Each row's name and whether tests use it, as printed.
        let rows: [(name: String, usedByTests: String)]
    }

    /// An unused function of `Sources/Kit/Kit.swift` as `run` lists it.
    private static func unused(_ name: String, line: Int, in run: DeadCodeRun) -> DeadCodeDeclaration {
        DeadCodeDeclaration(
            run: run,
            ordinal: line,
            hint: DeadCodeMapper.unusedHint,
            hintText: nil,
            kind: "function.free",
            name: name,
            accessibility: "internal",
            attributes: [],
            modifiers: [],
            ids: [],
            modules: ["Kit"],
            entryClass: .production,
            file: "Sources/Kit/Kit.swift",
            line: line,
            column: "func ".count + 1,
            place: .file,
            owner: nil,
            module: "Kit",
            strippedLines: nil
        )
    }

    /// The unused declarations the report lists when outskirts finds
    /// `functions` unused, those `withTests` even when tests count as
    /// users.
    static func listedDeclarations(_ functions: [(name: String, withTests: Bool)]) throws -> ListedDeclarations {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("UnusedCode-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("// swift-tools-version: 6.0\n".utf8).write(to: root.appendingPathComponent("Package.swift"))
        let scanner = PackageScanner(
            describer: CoveredRun.Describer(package: DescribedPackage(name: "Package", targets: [])),
            tools: ToolLocator { _ in nil }
        )
        var scan = try scanner.scan(packageAt: root)
        let places = zip(1..., functions)
        scan.deadCode = DeadCodeReport(
            version: PeripheryAdapter.checkedVersion,
            runs: [],
            declarations: places.filter(\.1.withTests).map { unused($1.name, line: $0, in: .roots) }
                + places.map { unused($1.name, line: $0, in: .production) },
            records: [],
            dropped: [:],
            deadLines: [:]
        )
        let lines = MarkdownDeadCode.render(scan, runs: []).filter { $0.hasPrefix("| ") }
        let tables = lines.map { $0.dropFirst("| ".count).dropLast(" |".count).components(separatedBy: " | ") }
        guard let start = tables.firstIndex(where: { $0.contains("Used by tests") }),
              let name = tables[start].firstIndex(of: "Name"),
              let users = tables[start].firstIndex(of: "Used by tests") else {
            throw StepFailure("The report has no table of unused declarations.")
        }
        // The row under the header holds dashes.
        let rows = tables[start...].dropFirst().dropFirst().prefix { $0.count == tables[start].count }
        return ListedDeclarations(rows: rows.map { row in
            (name: row[name].replacingOccurrences(of: "`", with: ""), usedByTests: row[users])
        })
    }
}
