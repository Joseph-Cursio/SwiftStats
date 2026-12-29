//
//  UnusedKeyNotice.swift
//  SwiftStatsCore
//
//  What a scan says about a key of `.swiftstats.yml` that it accepts but no
//  collector reads (PRD §10.1): the name of a collector SwiftStats doesn't
//  have, such as a misspelt one, or an `.options` it doesn't read yet. The
//  scan JSON holds a warning for each, and `scan` prints the same words on
//  standard error (issue 206): in the JSON alone, a setting that does
//  nothing looked as if it worked.
//

/// The warnings for the keys of `.swiftstats.yml` no collector reads.
public enum UnusedKeyNotice {
    /// What each warning ends with, after the key.
    private static let ending = " is accepted but not used yet; it has no effect on this scan"

    /// A warning for each key of `configuration` no collector reads yet.
    static func warnings(_ configuration: SwiftStatsConfiguration) -> [ScanWarning] {
        configuration.unusedKeys.map { key in
            ScanWarning(file: configuration.source, message: "`\(key)`" + ending)
        }
    }

    /// The lines `scan` prints about `report`, one for each such warning it
    /// holds, in the report's order, each naming the configuration file.
    public static func lines(for report: ScanReport) -> [String] {
        report.warnings.filter { $0.message.hasSuffix(ending) }.map { warning in
            UnrunNotice.lead + (warning.file.map { "\($0): " } ?? "") + warning.message
        }
    }
}
