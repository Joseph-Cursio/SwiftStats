import Gherkin
@testable import SwiftStatsCore

/// Steps about local packages a scan leaves out (PRD §7.14).
extension StatsSteps {
    /// The columns of `Given the packages:`.
    private enum LocalFolderColumn: String, CaseIterable {
        /// Its folder.
        case folder
        /// The packages it depends on, by path, with commas between them.
        case dependsOn = "depends on"
        /// How many lines its source file has.
        case lines
    }

    /// The columns of `Then the report says these packages weren't
    /// scanned:`.
    private enum UnscannedColumn: String, CaseIterable {
        /// Its folder, from the scanned package's.
        case folder
        /// How many source files it has.
        case files
        /// How many lines those have.
        case lines

        /// The column of the report's table.
        var heading: String {
            switch self {
            case .folder:
                "Folder"

            case .files:
                "Source files"

            case .lines:
                "Lines"
            }
        }
    }

    /// Defines the steps about local packages a scan leaves out.
    static func defineLeftOutSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the packages:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LocalFolderColumn.self)
            let packages = try includedRows(of: table).map { row in
                try package(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            }
            try world.expectFirst(world.leftOutStory == nil)
            world.leftOutStory = try LeftOutStory(packages)
        }
        try registry.define("SwiftStats scans the package {word}") { world, context in
            guard let story = world.leftOutStory else {
                throw StepFailure("No package yet: \"Given the packages:\" comes first.")
            }
            world.scanned = try story.scan(try text(context), configuration: world.configurationText)
        }
        try registry.define("the report says these packages weren't scanned:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: UnscannedColumn.self)
            let actual = try world.require(world.scanned).table.map { row in
                columns.map { row[$0.heading] ?? "" }
            }
            try expectEqual(rows: actual, try includedRows(of: table), what: "The packages", header: table.header)
        }
        try registry.define("the scan says {string}") { world, context in
            let lines = try world.require(world.scanned).notes
            try expectEqual(lines.joined(separator: "\n"), try text(context), what: "What the scan prints")
        }
        try registry.define("the report doesn't say that a package wasn't scanned") { world, _ in
            let printed = try world.require(world.scanned)
            let said = printed.notes + printed.top.filter { $0.contains("Not in this report") }
            try expect(said.isEmpty, "It says: \(said.joined(separator: "\n"))")
        }
    }

    /// The package a row of `Given the packages:` describes.
    private static func package(_ cells: [LocalFolderColumn: String]) throws -> LeftOutStory.Package {
        guard let lines = Int(cells[.lines] ?? "") else {
            throw StepFailure("\"lines\" is how many lines the package's source file has, a number.")
        }
        let others = (cells[.dependsOn] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return LeftOutStory.Package(folder: cells[.folder] ?? "", dependencies: others, lines: lines)
    }
}
