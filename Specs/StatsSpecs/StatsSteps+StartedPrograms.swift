import Gherkin
@testable import SwiftStatsCore

/// Code a program the tests started ran (PRD §7.8).
extension StatsSteps {
    /// The columns of `Then the functions were run so:`.
    enum StartedProgramColumn: String, CaseIterable {
        /// The function's key.
        case function
        /// Its lines the tests ran themselves, of all its lines.
        case lines
        /// Whether the report says a started program ran it.
        case started = "in a started program"
    }

    /// Defines the steps about the programs the tests start.
    static func defineStartedProgramSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the tests start a program that runs:") { world, context in
            try world.keep(try context.docString().content, at: \.startedProgram)
        }
        try registry.define("SwiftStats measures the coverage of tests that themselves run:") { world, context in
            world.coveredFunctions = try world.coverFunctions(running: try context.docString().content)
        }
        try registry.define("the functions were run so:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: StartedProgramColumn.self)
            let actual = try world.require(world.coveredFunctions).records.map { record in
                columns.map { column in
                    switch column {
                    case .function:
                        record.key

                    case .lines:
                        record.lines.map { "\($0.covered) of \($0.total)" } ?? "no data"

                    case .started:
                        record.inStartedPrograms == .ran ? "yes" : "not known"
                    }
                }
            }
            try expectEqual(
                rows: actual,
                Array(table.rows.dropFirst()),
                what: "What ran the functions",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// What a When step found of what ran the functions.
    struct CoveredFunctions {
        /// The functions' coverage, by key.
        let records: [CoverageRecord]
    }

    /// The coverage of the scenario's functions in a run of `code`, which
    /// starts the scenario's program when there is one.
    func coverFunctions(running code: String) throws -> CoveredFunctions {
        let run = try CoveredRun(
            package: DescribedPackage(name: "Package", targets: try describedTargets()),
            files: try requireFiles(),
            running: code,
            starting: startedProgram
        )
        defer { run.remove() }
        return CoveredFunctions(records: try run.coverage().records)
    }
}
