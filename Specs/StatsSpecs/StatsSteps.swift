import Gherkin

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md
/// lists. A new phrase goes in both. Each area's steps are in an extension of
/// their own.
enum StatsSteps {
    /// Every step of every area.
    static func registry() throws -> StepRegistry<StatsWorld> {
        var registry = StepRegistry<StatsWorld>()
        try defineKeySteps(in: &registry)
        try defineCommitSteps(in: &registry)
        try defineHistorySteps(in: &registry)
        try defineConfigurationSteps(in: &registry)
        try defineDiagnosticSteps(in: &registry)
        try defineBuildDirectorySteps(in: &registry)
        try defineCountSteps(in: &registry)
        try defineLinkedTestsSteps(in: &registry)
        try defineStartedProgramSteps(in: &registry)
        try defineFailedTestSteps(in: &registry)
        try definePropertyTestSteps(in: &registry)
        try defineCloneSteps(in: &registry)
        try defineMutationSteps(in: &registry)
        try defineMutationResumeSteps(in: &registry)
        try defineMutationCopySteps(in: &registry)
        try defineRiskMarkerSteps(in: &registry)
        try defineTestOnlySteps(in: &registry)
        try defineDeadButTestedSteps(in: &registry)
        try defineUnusedCodeSteps(in: &registry)
        try defineUnusedTableSteps(in: &registry)
        try defineCouplingSteps(in: &registry)
        try defineModuleDependencySteps(in: &registry)
        try defineWorkingTreeSteps(in: &registry)
        try defineKilledScanSteps(in: &registry)
        try defineLeftOutSteps(in: &registry)
        try defineSwiftLintSteps(in: &registry)
        try definePackageStorySteps(in: &registry)
        try defineTerminalSteps(in: &registry)
        return registry
    }

    /// The columns of a Then step's table. One that only names the rows would
    /// check nothing beyond how many there are, so it fails.
    static func checkedColumns<Column>(of table: DataTable, as type: Column.Type) throws -> [Column]
    where Column: CaseIterable & RawRepresentable & Equatable, Column.RawValue == String {
        let columns = try columns(of: table, as: type)
        try expect(columns.count > 1, "The table has no column that says anything about its rows.")
        return columns
    }

    /// The rows of an `include` step's table. A table with none would check
    /// nothing, so it fails.
    static func includedRows(of table: DataTable) throws -> [[String]] {
        let rows = Array(table.rows.dropFirst())
        try expect(rows.isEmpty == false, "The table has no rows, so it checks nothing.")
        return rows
    }

    /// The table's columns, each one of `Column`'s, the first naming the row.
    /// A column the step doesn't know, or one given twice, fails.
    static func columns<Column>(of table: DataTable, as _: Column.Type) throws -> [Column]
    where Column: CaseIterable & RawRepresentable & Equatable, Column.RawValue == String {
        let known = Column.allCases.map(\.rawValue)
        var columns: [Column] = []
        for name in table.header ?? [] {
            guard let column = Column(rawValue: name) else {
                throw StepFailure(
                    "The table has a column \"\(name)\". Its columns can be \(known.joined(separator: ", "))."
                )
            }
            guard columns.contains(column) == false else {
                throw StepFailure("The table has the column \"\(name)\" twice.")
            }
            columns.append(column)
        }
        try expect(columns.first == Column.allCases.first, "The table's first column is \"\(known.first ?? "")\".")
        return columns
    }

    /// The step's one text argument.
    static func text(_ context: StepContext) throws -> String {
        guard let argument = context.arguments.first else {
            throw StepFailure("\"\(context.step.text)\" needs a text.")
        }
        return argument.text
    }
}
