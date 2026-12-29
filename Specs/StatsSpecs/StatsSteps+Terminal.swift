import Gherkin
@testable import SwiftStatsCore

/// What the built `swiftstats` prints when it is run in a terminal, and how
/// it exits.
extension StatsSteps {
    /// The columns of `Then the JSON it prints holds:`.
    private static let valueColumns = ["path", "value"]
    /// What starts a line of a list in an error.
    private static let listMark = "- "

    /// Defines the steps about running `swiftstats`.
    static func defineTerminalSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("{string} is run in a terminal") { world, context in
            world.run = try world.requirePackageStory().run(try text(context), world)
        }
        try registry.define("the exit code is {int}") { world, context in
            let run = try world.require(world.run)
            let code = String(run.exitCode)
            try expect(
                code == context.arguments[0].text,
                "The exit code is \(code), not \(context.arguments[0].text). It said:\n\(run.errors)"
            )
        }
        try registry.define("the error is {string}") { world, context in
            let first = try saidLines(world).first ?? ""
            try expectEqual(first, "Error: \(try text(context))", what: "The first line of the errors")
        }
        try registry.define("the error lists:") { world, context in
            let listed = try saidLines(world)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix(listMark) }
                .map { [String($0.dropFirst(listMark.count))] }
            let expected = try context.dataTable().singleColumn().map { [$0] }
            try expectEqual(rows: listed.sorted { $0[0] < $1[0] }, expected.sorted { $0[0] < $1[0] }, what: "The list")
        }
        try registry.define("it says {string}") { world, context in
            let lines = try saidLines(world)
            let expected = try text(context)
            try expect(
                lines.contains(expected),
                "It doesn't say \"\(expected)\". It says:\n\(lines.joined(separator: "\n"))"
            )
        }
        try registry.define("it warns of {string}") { world, context in
            let warnings = try saidLines(world).filter { $0.hasPrefix("Warning: ") }
            let expected = try text(context)
            try expect(
                warnings.contains { $0.contains(expected) },
                "No warning mentions \"\(expected)\". It warns:\n\(warnings.joined(separator: "\n"))"
            )
        }
        try definePrintedSteps(in: &registry)
    }

    /// Defines the steps about what it prints on standard output.
    private static func definePrintedSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the first section is {string}") { world, context in
            // The title is the only heading of the first level.
            let first = try printed(world).sections.first { $0.level > 1 }?.title ?? "none"
            try expectEqual(first, try text(context), what: "The first section")
        }
        try registry.define("under {string} it says {string}") { world, context in
            let section = try printed(world).section(context.arguments[0].text)
            let expected = context.arguments[1].text
            try expect(
                section.text.contains(expected),
                "Under \"\(section.title)\" it says:\n\(section.text.joined(separator: "\n"))"
            )
        }
        try registry.define("the table under {string} is:") { world, context in
            let expected = try context.dataTable()
            let actual = try table(world, context).cells(of: expected.header ?? [], functionsOnly: false)
            try expectEqual(rows: actual, try includedRows(of: expected), what: "The table", header: expected.header)
        }
        try registry.define("the rows about functions under {string} are:") { world, context in
            let expected = try context.dataTable()
            let actual = try table(world, context).cells(of: expected.header ?? [], functionsOnly: true)
            try expectEqual(rows: actual, try includedRows(of: expected), what: "The rows", header: expected.header)
        }
        try registry.define("the table under {string} includes:") { world, context in
            let expected = try context.dataTable()
            let rows = try includedRows(of: expected)
            let named = Set(rows.map { $0[0] })
            let cells = try table(world, context).cells(of: expected.header ?? [], functionsOnly: false)
            let actual = cells.filter { named.contains($0[0]) }
            try expectEqual(rows: actual, rows, what: "The rows of those names", header: expected.header)
        }
        try registry.define("the table under {string} has {int} rows") { world, context in
            let rows = try table(world, context).cells(of: [], functionsOnly: false)
            try expectEqual(String(rows.count), context.arguments[1].text, what: "How many rows it has")
        }
        try registry.define("the JSON it prints holds:") { world, context in
            let table = try context.dataTable()
            try expect(table.header == valueColumns, "The table's columns are \(valueColumns.joined(separator: ", ")).")
            let values = try JSONValues(try world.require(world.run).output)
            let expected = try includedRows(of: table)
            let actual = try expected.map { [$0[0], try values.text(at: $0[0])] }
            try expectEqual(rows: actual, expected, what: "The values", header: valueColumns)
        }
    }

    /// The lines the last command wrote to standard error.
    private static func saidLines(_ world: StatsWorld) throws -> [String] {
        try world.require(world.run).errors.split(separator: "\n").map(String.init)
    }

    /// The Markdown it wrote to standard output.
    private static func printed(_ world: StatsWorld) throws -> PrintedReport {
        PrintedReport(try world.require(world.run).output)
    }

    /// The table under the heading the step's first argument names.
    private static func table(_ world: StatsWorld, _ context: StepContext) throws -> PrintedReport.Table {
        try printed(world).section(context.arguments[0].text).table()
    }
}
