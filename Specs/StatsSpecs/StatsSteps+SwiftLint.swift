import Gherkin
@testable import SwiftStatsCore

/// SwiftLint's findings (PRD §7.7).
extension StatsSteps {
    /// The columns of `Then SwiftLint's findings are:`.
    private enum LintColumn: String, CaseIterable {
        /// The finding's file and line.
        case place
        /// Its rule.
        case rule
    }

    /// Defines the steps about SwiftLint's findings.
    static func defineSwiftLintSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the file {word} of no target:") { world, context in
            let path = try text(context)
            try world.expectFirst(world.untargetedFiles[path] == nil)
            world.untargetedFiles[path] = try context.docString().content + "\n"
        }
        try registry.define("SwiftLint's configuration:") { world, context in
            try world.keep(try context.docString().content + "\n", at: \.lintConfiguration)
        }
        try registry.define("SwiftStats runs SwiftLint") { world, _ in
            let files = try world.requireFiles().map { ($0.path, $0.source) }
            guard let configuration = world.lintConfiguration else {
                throw StepFailure("No configuration yet: \"Given SwiftLint's configuration:\" comes first.")
            }
            let story = try SwiftLintStory(
                files: Dictionary(files) { first, _ in first },
                others: world.untargetedFiles,
                configuration: configuration
            )
            defer { story.remove() }
            world.lintFindings = StatsWorld.LintFindings(findings: try story.findings())
        }
        try registry.define("SwiftLint's findings are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LintColumn.self)
            let actual = try world.require(world.lintFindings).findings.map { finding in
                columns.map { $0 == .place ? finding.place : finding.rule }
            }
            try expectEqual(rows: actual, try includedRows(of: table), what: "The findings", header: table.header)
        }
    }
}

extension StatsWorld {
    /// What a When step's scan listed of SwiftLint's findings.
    struct LintFindings {
        /// Each finding, by place.
        let findings: [SwiftLintStory.Finding]
    }
}
