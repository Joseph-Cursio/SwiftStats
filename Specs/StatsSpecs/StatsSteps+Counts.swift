import Gherkin
@testable import SwiftStatsCore

/// The Sitrep-compatible counts (PRD §7.1).
extension StatsSteps {
    /// The columns of a table of counts.
    enum CountColumn: String, CaseIterable {
        /// The count, by its name in the report's `sitrep` block.
        case count
        /// Its value; a longest file or type as `<name>: <lines>`.
        case value
    }

    /// The columns of a table of imports.
    enum ImportColumn: String, CaseIterable {
        /// The module, as the import names it.
        case module
        /// How many imports name it.
        case count
    }

    /// Defines the steps about the counts.
    static func defineCountSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats counts as Sitrep does") { world, _ in
            world.counts = try world.countAsSitrep()
        }
        try registry.define("the counts include:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: CountColumn.self)
            let rows = try includedRows(of: table)
            let counts = named(try world.require(world.counts))
            let actual = try rows.map { row in
                guard let value = counts[row[0]] else {
                    let known = counts.keys.sorted().joined(separator: ", ")
                    throw StepFailure("There is no count \"\(row[0])\". The counts are \(known).")
                }
                return columns.map { $0 == .count ? row[0] : value }
            }
            try expectEqual(rows: actual, rows, what: "The counts", header: table.header)
        }
        try registry.define("the imports are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: ImportColumn.self)
            let actual = try world.require(world.counts).imports.map { stat in
                columns.map { $0 == .module ? stat.name : String(stat.value) }
            }
            try expectEqual(rows: actual, Array(table.rows.dropFirst()), what: "The imports", header: table.header)
        }
    }

    /// Every count of `report` but its imports, by its name in the report.
    private static func named(_ report: SitrepReport) -> [String: String] {
        let stats = report.scanStats
        var counts = [
            "scannedFiles": String(stats.scannedFiles),
            "totalLinesOfCode": String(stats.totalLinesOfCode),
            "totalStrippedLinesOfCode": String(stats.totalStrippedLinesOfCode),
            "longestFile": text(stats.longestFile),
            "longestType": text(stats.longestType),
            "uiKitLinesOfCode": String(stats.uiKitLinesOfCode),
            "swiftUILinesOfCode": String(stats.swiftUILinesOfCode),
            "structs": String(report.objects.structs),
            "classes": String(report.objects.classes),
            "enums": String(report.objects.enums),
            "protocols": String(report.objects.protocols),
            "extensions": String(report.objects.extensions)
        ]
        for inheritance in report.inheritances {
            counts[inheritance.name] = String(inheritance.value)
        }
        return counts
    }

    /// A longest file or type: `<name>: <lines>`, or `none`.
    private static func text(_ stat: SitrepStat?) -> String {
        stat.map { "\($0.name): \($0.value)" } ?? "none"
    }
}

extension StatsWorld {
    /// The counts of the scenario's files, in path order, as a scan takes
    /// them.
    func countAsSitrep() throws -> SitrepReport {
        let facts = try requireFiles()
            .sorted { NFC.precedes($0.path, $1.path) }
            .map { file in
                SitrepFileVisitor.facts(for: SourceDecoding.parse(file.source), source: file.source, path: file.path)
            }
        return SitrepCounter.report(for: facts)
    }
}
