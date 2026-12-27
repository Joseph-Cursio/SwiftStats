//
//  MarkdownSignals+Coverage.swift
//  SwiftStatsCore
//
//  The input columns of M5's signal tables (PRD §8): the markers and
//  coverage of a risky + untested item, and the copies of an uneven clone
//  testing item with their line coverage. A cell whose payload is absent
//  shows a dash.
//

extension MarkdownSignals {
    /// What a cell of line coverage adds for code a program the tests
    /// started ran, beside the lines the tests themselves ran.
    static let ranInProgram = "ran in a started program or loaded library"

    /// Risky + untested: the markers no test ran, by rule, and the
    /// subject's coverage.
    static var riskyUntestedColumns: [Column] {
        [
            ("Untested by rule", markers(untestedByRule)),
            ("Unsure", markers { String($0.onPartlyRunLines) }),
            ("Lines", linesCovered),
            ("Regions", coverage { tally($0.regions) })
        ]
    }

    /// Uneven clone testing: each copy's line coverage, and the class.
    static var unevenCloneTestingColumns: [Column] {
        [
            ("Copies covered", cloneCoverage { $0.copies.map(coveredCopy).joined(separator: "; ") }),
            ("Kind", clone(kind)),
            ("Folded", cloneCoverage { $0.folded.isEmpty ? "—" : $0.folded.map { "#\($0)" }.joined(separator: ", ") })
        ]
    }

    /// A function's covered lines, or a type's, and that a program the
    /// tests started ran it, when the tests didn't run every line.
    static var linesCovered: (SignalItem) -> String {
        coverage { coverage in
            let isWhole = coverage.lines.map { $0.covered == $0.total } ?? false
            let isNoted = coverage.inStartedPrograms == .ran && isWhole == false
            return tally(coverage.lines) + (isNoted ? ", \(ranInProgram)" : "")
        }
    }

    /// Each rule's untested markers of its markers, by rule name.
    private static func untestedByRule(_ markers: SignalItem.Markers) -> String {
        markers.byRule.sorted { $0.key < $1.key }
            .map { rule, counts in "\(rule) \(counts.first ?? 0)/\(counts.last ?? 0)" }
            .joined(separator: ", ")
    }

    /// Covered of total, with the percentage; a dash without data.
    static func tally(_ tally: CoverageTally?) -> String {
        guard let tally else {
            return "—"
        }
        let percent = CoverageRollup.Share.percent(covered: tally.covered, total: tally.total)
        return "\(tally.covered)/\(tally.total)" + (percent.map { " (\(MarkdownNumber.value($0))%)" } ?? "")
    }

    /// A copy: its family and its covered of mapped lines, and whether a
    /// program the tests started ran its function, when they didn't run
    /// every line. Which lines the program ran isn't known.
    private static func coveredCopy(_ copy: SignalItem.CoveredCopy) -> String {
        "\(display(copy.family, file: copy.file, line: copy.line)): \(copy.covered)/\(copy.mapped)"
            + (copy.inStartedPrograms == .ran && copy.covered < copy.mapped ? " (its function \(ranInProgram))" : "")
    }

    /// A cell reading an item's markers with `cell`.
    private static func markers(_ cell: @escaping (SignalItem.Markers) -> String) -> (SignalItem) -> String {
        { item in item.markers.map(cell) ?? "—" }
    }

    /// A cell reading an item's coverage with `cell`.
    static func coverage(_ cell: @escaping (SignalItem.Coverage) -> String) -> (SignalItem) -> String {
        { item in item.coverage.map(cell) ?? "—" }
    }

    /// A cell reading an item's clone coverage with `cell`.
    private static func cloneCoverage(
        _ cell: @escaping (SignalItem.CloneCoverage) -> String
    ) -> (SignalItem) -> String {
        { item in item.clone?.coverage.map(cell) ?? "—" }
    }
}
