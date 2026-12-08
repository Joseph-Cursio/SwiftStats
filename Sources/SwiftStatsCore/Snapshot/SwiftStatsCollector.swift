//
//  SwiftStatsCollector.swift
//  SwiftStatsCore
//
//  SwiftStats as a collector in its own snapshots (PRD §6.2): its name and
//  the options that change what it measures. Its globs are listed in NFC
//  by their bytes (`NFC.precedes`, decided 2026-12-08): `diff` compares
//  the options with `String ==`, which reads NFC, so a glob's spelling
//  never moves it and two runs of one configuration list it alike.
//

/// SwiftStats' own collector.
public enum SwiftStatsCollector {
    /// Its name in snapshots and diffs.
    public static let name = "swiftstats"

    /// The effective `excluded` and `generated` globs, each list sorted in
    /// NFC by its bytes, and whether SwiftLint-compatible complexity skips
    /// `case` statements, since each changes what SwiftStats measures.
    static func options(configuration: SwiftStatsConfiguration, metrics: MetricsInfo) -> [String] {
        configuration.excluded.sorted(by: NFC.precedes).map { "excluded: \($0)" }
            + configuration.generated.sorted(by: NFC.precedes).map { "generated: \($0)" }
            + ["swiftlint ignores case statements: \(metrics.swiftLintIgnoresCaseStatements)"]
    }
}
