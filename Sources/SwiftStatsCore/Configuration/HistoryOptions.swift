//
//  HistoryOptions.swift
//  SwiftStatsCore
//
//  `history:` in `.swiftstats.yml` (PRD §7.13, §10.1): the churn window,
//  how fix commits (by subject, and by body when body patterns are set)
//  and revert commits are recognised, which commits are sweeps, and the
//  change-coupling floor. Every value is recorded in the history
//  collector's options, so two runs with different settings never compare.
//

import Foundation

/// How the history collector reads git history.
public struct HistoryOptions: Hashable, Sendable {
    /// The default subject patterns of a fix commit.
    public static let defaultFixPatterns = [#"^(fix|fixes|fixed)\b"#, #"\bbug\b"#, #"\bregression\b"#, #"^hotfix\b"#]
    /// The default subject patterns that stop a matching commit counting as
    /// a fix. A subject that quotes the commit it undoes, as `git revert`
    /// writes it, says nothing of its own; a revert's own words may. A `!`
    /// before the colon marks a breaking change and says no more of a fix.
    public static let defaultFixExcludePatterns = [
        #"\b(swiftlint|lint|violations?|warnings?)\b"#,
        #"^(style|chore|revert)(\(.*\))?!?:"#,
        #"^revert ""#
    ]
    /// The default churn window, in days.
    private static let defaultWindowDays = 90
    /// The default repeated-fix window, in days.
    private static let defaultRepeatWindowDays = 14
    /// The default fix half-life, in days.
    private static let defaultHalfLifeDays = 90
    /// The default sweep threshold, in Swift files changed by one commit.
    private static let defaultBulkFiles = 30
    /// The default change-coupling support floor.
    private static let defaultCouplingMinSupport = 3
    /// The defaults.
    public static let standard = Self(
        windowDays: defaultWindowDays,
        fixPatterns: defaultFixPatterns,
        fixExcludePatterns: defaultFixExcludePatterns,
        fixBodyPatterns: [],
        fixBodyExcludePatterns: [],
        repeatWindowDays: defaultRepeatWindowDays,
        halfLifeDays: defaultHalfLifeDays,
        bulkFiles: defaultBulkFiles,
        ignoreRevs: [],
        couplingMinSupport: defaultCouplingMinSupport
    )

    /// Days before the analysed commit whose commits count as recent churn.
    public let windowDays: Int
    /// Case-insensitive regular expressions; a commit whose subject matches
    /// one is a fix, unless it is excluded.
    public let fixPatterns: [String]
    /// Case-insensitive regular expressions; a matching subject is never a fix.
    public let fixExcludePatterns: [String]
    /// Case-insensitive regular expressions matched against a commit's
    /// body: a commit whose body matches one is a fix too, unless it is
    /// excluded. `^` and `$` match at each of the body's lines. None by
    /// default.
    public let fixBodyPatterns: [String]
    /// Case-insensitive regular expressions matched against a commit's
    /// body: a commit whose body matches one is never a fix. `^` and `$`
    /// match at each of the body's lines. None by default.
    public let fixBodyExcludePatterns: [String]
    /// A fix within this many days after another fix to the same function
    /// is a repeated fix.
    public let repeatWindowDays: Int
    /// The age in days at which a fix counts half toward the fix score.
    public let halfLifeDays: Int
    /// A commit changing more of the package's Swift files than this is a
    /// sweep: it is left out of churn, fixes and coupling.
    public let bulkFiles: Int
    /// Commits (full or abbreviated hashes) treated as sweeps, besides those
    /// in the repository's `.git-blame-ignore-revs`.
    public let ignoreRevs: [String]
    /// Pairs of functions changed together in fewer commits than this are
    /// not reported as coupled.
    public let couplingMinSupport: Int

    /// The options as the history collector's run records them, in a fixed
    /// order, one line per setting. A list is written as a YAML flow
    /// sequence of quoted texts (`YAMLFlowList`), so two different lists
    /// never record the same line; snapshots stored before kept their lists
    /// joined by ` | ` (patterns) or a space (`ignore_revs`). The body
    /// pattern lines are recorded even when empty, as `ignore_revs` is, so
    /// every setting has its line; the default options' text gains
    /// `fix_body_patterns: []` and `fix_body_exclude_patterns: []`.
    var recorded: [String] {
        [
            "window: \(windowDays)d",
            "fix_patterns: \(YAMLFlowList.text(fixPatterns))",
            "fix_exclude_patterns: \(YAMLFlowList.text(fixExcludePatterns))",
            "fix_body_patterns: \(YAMLFlowList.text(fixBodyPatterns))",
            "fix_body_exclude_patterns: \(YAMLFlowList.text(fixBodyExcludePatterns))",
            "repeat_window: \(repeatWindowDays)d",
            "half_life: \(halfLifeDays)d",
            "bulk_files: \(bulkFiles)",
            "ignore_revs: \(YAMLFlowList.text(ignoreRevs))",
            "coupling.min_support: \(couplingMinSupport)"
        ]
    }

    /// Options. Fields are documented on their properties.
    public init(
        windowDays: Int,
        fixPatterns: [String],
        fixExcludePatterns: [String],
        fixBodyPatterns: [String],
        fixBodyExcludePatterns: [String],
        repeatWindowDays: Int,
        halfLifeDays: Int,
        bulkFiles: Int,
        ignoreRevs: [String],
        couplingMinSupport: Int
    ) {
        self.windowDays = windowDays
        self.fixPatterns = fixPatterns
        self.fixExcludePatterns = fixExcludePatterns
        self.fixBodyPatterns = fixBodyPatterns
        self.fixBodyExcludePatterns = fixBodyExcludePatterns
        self.repeatWindowDays = repeatWindowDays
        self.halfLifeDays = halfLifeDays
        self.bulkFiles = bulkFiles
        self.ignoreRevs = ignoreRevs
        self.couplingMinSupport = couplingMinSupport
    }
}
