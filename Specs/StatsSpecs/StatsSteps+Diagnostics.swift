import Foundation
import Gherkin
@testable import SwiftStatsCore

/// The compiler's diagnostics, read from the build's output (PRD §7.7).
extension StatsSteps {
    /// The columns `Then the diagnostics are:` can have.
    enum DiagnosticColumn: String, CaseIterable {
        /// Where the compiler put it, as it prints it.
        case place
        /// `error`, `warning`, `note` or `remark`.
        case severity
        /// Its message, continuation lines joined by line breaks.
        case message
        /// Its stable ID; empty when none was printed.
        case identifier = "ID"
        /// Its group; empty when it has none.
        case group
        /// Where the macro whose expansion it is in was written; empty when
        /// it isn't in one, or no note said.
        case origin
    }

    /// The columns `Then the compiler warnings are:` can have.
    enum WarningColumn: String, CaseIterable {
        /// Where the report places it: `<path in the package>:<line>:<column>`.
        case place
        /// Its ID, or `unidentified`.
        case rule
        /// Its group; empty when it has none.
        case group
        /// Its message.
        case message
    }

    /// The columns of `Then the type-check times go to:`.
    enum TimeColumn: String, CaseIterable {
        /// A function's key, a type, or a file's path.
        case owner
        /// The sum of its functions' times; empty when it has none.
        case milliseconds
    }

    /// Defines the steps about the build's output.
    static func defineDiagnosticSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the build's standard error:") { world, context in
            try world.keep(context.docString().content, at: \.standardError)
        }
        try registry.define("the build's task log:") { world, context in
            try world.keep(context.docString().content, at: \.taskLog)
        }
        try registry.define("SwiftStats reads the build's output") { world, _ in
            world.buildOutput = BuildOutputReader.read(
                stderr: Data((world.standardError ?? "").utf8),
                log: Data((world.taskLog ?? "").utf8)
            )
        }
        try defineDiagnosticChecks(in: &registry)
        try defineWarningChecks(in: &registry)
        try defineTimeChecks(in: &registry)
    }

    /// Defines the steps that check what the output held.
    private static func defineDiagnosticChecks(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the diagnostics are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: DiagnosticColumn.self)
            let actual = try world.require(world.buildOutput).diagnostics.map { diagnostic in
                columns.map { value(of: $0, in: diagnostic) }
            }
            try expectEqual(
                rows: shown(actual),
                shown(Array(table.rows.dropFirst())),
                what: "The diagnostics",
                header: table.header
            )
        }
        try registry.define("there are no diagnostics") { world, _ in
            let places = try world.require(world.buildOutput).diagnostics.map { place(of: $0.location) }
            try expectEqual(rows: places.map { [$0] }, [], what: "The diagnostics")
        }
        try registry.define("{int} other warning lines are counted") { world, context in
            let counted = try world.require(world.buildOutput).otherWarningLines
            try expectEqual(String(counted), try text(context), what: "The other warning lines")
        }
    }

    /// Defines the step that checks what the type-check times went to.
    private static func defineTimeChecks(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the type-check times go to:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: TimeColumn.self)
            let mapped = try world.typeCheckTimes()
            let owners = mapped.records.map { ($0.key, $0.milliseconds) }
                + mapped.attachments.map { ($0.owner, $0.milliseconds) }
            let actual = owners.map { owner, milliseconds in
                columns.map { column in
                    switch column {
                    case .owner:
                        owner

                    case .milliseconds:
                        milliseconds.map(String.init) ?? ""
                    }
                }
            }
            try expectEqual(
                rows: actual,
                Array(table.rows.dropFirst()),
                what: "What the type-check times went to",
                header: table.header
            )
        }
    }

    /// Defines the steps that check which warnings a report lists.
    private static func defineWarningChecks(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the compiler warnings are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: WarningColumn.self)
            let actual = try world.compilerWarnings().findings.map { finding in
                columns.map { value(of: $0, in: finding) }
            }
            try expectEqual(
                rows: shown(actual),
                shown(Array(table.rows.dropFirst())),
                what: "The compiler warnings",
                header: table.header
            )
        }
        try registry.define("{int} warnings are dropped and {int} are unmapped") { world, context in
            let warnings = try world.compilerWarnings()
            try expectEqual(
                [warnings.dropped, warnings.unmapped].map(String.init),
                context.arguments.map(\.text),
                what: "The warnings dropped, then unmapped"
            )
        }
    }

    /// `finding`'s value in `column`.
    private static func value(of column: WarningColumn, in finding: RawFinding) -> String {
        switch column {
        case .place:
            finding.places.map { "\($0.file):\($0.line ?? 0):\($0.column ?? 0)" }.joined(separator: ", ")

        case .rule:
            finding.rule

        case .group:
            finding.category ?? ""

        case .message:
            finding.message
        }
    }

    /// `diagnostic`'s value in `column`.
    private static func value(of column: DiagnosticColumn, in diagnostic: BuildDiagnostic) -> String {
        switch column {
        case .place:
            place(of: diagnostic.location)

        case .severity:
            diagnostic.severity.rawValue

        case .message:
            diagnostic.message

        case .identifier:
            diagnostic.identifier ?? ""

        case .group:
            diagnostic.group ?? ""

        case .origin:
            diagnostic.origin.map(text) ?? ""
        }
    }

    /// A location as the compiler prints it.
    private static func place(of location: BuildDiagnostic.Location) -> String {
        switch location {
        case .file(let place):
            text(place)

        case let .macro(name, line, column):
            "macro expansion \(name):\(line):\(column)"

        case .unknown(let line):
            "<unknown>:\(line)"
        }
    }

    /// `<path>:<line>:<column>`.
    private static func text(_ place: BuildPlace) -> String {
        "\(place.path):\(place.line):\(place.column)"
    }

    /// `rows` with each line break as `\n`, as a feature writes it, so a
    /// failure's table keeps one line per row.
    private static func shown(_ rows: [[String]]) -> [[String]] {
        rows.map { row in row.map { $0.replacingOccurrences(of: "\n", with: "\\n") } }
    }
}

extension StatsWorld {
    /// Where the scenario's package is.
    static let packageRoot = "/pkg"

    /// The warnings a report lists of what the build's output held, for a
    /// package whose files the build names under `/pkg` and hold what the
    /// scenario wrote.
    func compilerWarnings() throws -> WarningReader.Read {
        let measured = PackageScanner.measure(
            [],
            root: URL(fileURLWithPath: Self.packageRoot),
            configuration: SwiftStatsConfiguration(),
            moduleNames: ModuleNames(targets: []),
            platformTable: .candidates([])
        )
        var reader = WarningReader(
            measured: measured,
            targets: [],
            root: Self.packageRoot,
            build: Self.packageRoot + "/.swiftstats/index-build",
            changedFiles: []
        )
        reader.parsed = files.compactMap { SourceDecoding.parsedFile(Data($0.source.utf8), path: $0.path) }
        return reader.read(try require(buildOutput).diagnostics)
    }

    /// What the times the build's output held go to, for a package of the
    /// scenario's files, whose root the build names `/pkg`.
    func typeCheckTimes() throws -> TimingMapper.Mapped {
        let entries = try require(buildOutput).entries
        let targets = try describedTargets()
        let folder = try CompiledFiles(
            package: DescribedPackage(name: "Package", targets: targets),
            files: try requireFiles(),
            dependencies: []
        )
        defer { folder.remove() }
        let measured = PackageScanner.measure(
            TargetResolver.resolve(DescribedPackage(name: "Package", targets: targets)),
            root: folder.root,
            configuration: SwiftStatsConfiguration(),
            moduleNames: ModuleNames(targets: targets),
            platformTable: .candidates([])
        )
        return TimingMapper(
            measured: measured,
            root: Self.packageRoot,
            build: Self.packageRoot + "/.swiftstats/index-build",
            changedFiles: []
        ).map(entries)
    }
}
