import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Risky + untested (PRD §8).
extension StatsSteps {
    /// The columns of `Given SwiftProjectLint finds:`.
    enum FindingColumn: String, CaseIterable {
        /// The rule.
        case rule
        /// Its file and line, as `Sources/Kit/Kit.swift:3`.
        case place
    }

    /// The columns of `Then the risk markers are:`.
    enum MarkerColumn: String, CaseIterable {
        /// The marker's file and line.
        case place
        /// Its rule.
        case rule
        /// What the coverage says of it.
        case verdict
    }

    /// Defines the steps about risk markers.
    static func defineRiskMarkerSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftProjectLint finds:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: FindingColumn.self)
            try world.expectFirst(world.riskFindings.isEmpty)
            world.riskFindings = try includedRows(of: table).map { row in
                try StatsWorld.finding(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            }
        }
        try registry.define("SwiftStats judges the risk markers once tests have run:") { world, context in
            world.riskMarkers = try world.judgeMarkers(running: try context.docString().content)
        }
        try registry.define("the risk markers are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: MarkerColumn.self)
            let actual = try world.require(world.riskMarkers).markers.map { marker in
                columns.map { column in
                    switch column {
                    case .place:
                        marker.place

                    case .rule:
                        marker.rule

                    case .verdict:
                        marker.verdict
                    }
                }
            }
            try expectEqual(
                rows: actual,
                try includedRows(of: table),
                what: "The risk markers",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// What a When step found of the risk markers.
    struct JudgedMarkers {
        /// Those in production code outside generated files, by file, then
        /// line.
        let markers: [JudgedMarker]
    }

    /// A risk marker and what the coverage says of it.
    struct JudgedMarker {
        /// Its file and line.
        let place: String
        /// Its rule.
        let rule: String
        /// `tested`, `tested, unsure`, `untested` or `no coverage data`.
        let verdict: String
    }

    /// The finding a row of the table describes.
    static func finding(_ cells: [StatsSteps.FindingColumn: String]) throws -> CoveredRun.Finding {
        let place = cells[.place] ?? ""
        guard let match = place.firstMatch(of: /^(.+):(\d+)$/), let line = Int(match.2) else {
            throw StepFailure("\"\(place)\" isn't a file and a line, such as Sources/Kit/Kit.swift:3.")
        }
        return CoveredRun.Finding(rule: cells[.rule] ?? "", file: String(match.1), line: line)
    }

    /// The scenario's risk markers, judged by the coverage of a run of
    /// `code`.
    func judgeMarkers(running code: String) throws -> JudgedMarkers {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let run = try CoveredRun(package: package, files: try requireFiles(), running: code, starting: nil)
        defer { run.remove() }
        return JudgedMarkers(markers: try run.judged(riskFindings).map { marker, verdict in
            let said = switch verdict {
            case .noData:
                "no coverage data"

            case .tested(let isUnsure):
                isUnsure ? "tested, unsure" : "tested"

            case .untested:
                "untested"
            }
            return JudgedMarker(place: "\(marker.file):\(marker.line ?? 0)", rule: marker.rule, verdict: said)
        })
    }
}
