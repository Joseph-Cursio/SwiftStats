import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The property of the history collector's recorded list options (PRD
/// §6.2, §10.1; `YAMLFlowList`), over drawn pattern lists: a recorded
/// `fix_patterns` line, pasted as the key's value in `.swiftstats.yml`,
/// reads back as the list that recorded it, so two different lists never
/// record the same line. The patterns are drawn texts of every Unicode
/// class `UnicodeGen` weights (quotes, controls, line breaks, a tab, a
/// byte order mark inside), escaped as regular expressions so the
/// configuration accepts them. `HistoryOptionsRecordTests` holds the fixed examples;
/// meta-tests here feed planted defects' lines to the shared check.
@Suite("History options as recorded: properties", .tags(.pbt))
struct HistoryRecordPBT {
    /// The property's base runs: the engine's default.
    static let runs = 100
    /// How many patterns a drawn list holds.
    static let listCount = 0...3
    /// How many text fragments a drawn pattern is made of (one at least:
    /// an empty pattern is no regular expression).
    static let fragmentCount = 1...4

    /// A drawn pattern: fragments of text, escaped as a regular expression,
    /// with `a` before a leading byte order mark, which the configuration
    /// drops as it reads the file, so no configured pattern starts with one
    /// (`HistoryOptionsRecordTests` pins that drop).
    static let pattern = UnicodeGen.fragment.array(of: fragmentCount).map { fragments in
        let escaped = NSRegularExpression.escapedPattern(for: fragments.joined())
        return escaped.unicodeScalars.first == "\u{FEFF}" ? "a" + escaped : escaped
    }
    /// A drawn list of patterns.
    static let patterns = pattern.array(of: listCount)

    /// Whether `line`, recorded for `items`, reads back as `items` once
    /// pasted into a configuration's `history:` section: it starts with
    /// `fix_patterns: `, the configuration holding it reads, and its
    /// patterns are `items`, scalar for scalar (`String`'s `==` would let a
    /// round trip that normalized them pass, and `NSRegularExpression`
    /// matches scalars, not canonical equivalents). Records an issue for
    /// each law that fails.
    static func checkRoundTrip(_ items: [String], line: String) -> Bool {
        let lead = "fix_patterns: "
        guard line.hasPrefix(lead) else {
            Issue.record("the line \(line.debugDescription) doesn't start with \(lead.debugDescription)")
            return false
        }
        do {
            let read = try SwiftStatsConfiguration.parse("history:\n  \(line)\n", path: "c.yml").history.fixPatterns
            guard HistoryOptionsRecordTests.scalars(read) == HistoryOptionsRecordTests.scalars(items) else {
                Issue.record("\(line.debugDescription) reads back as \(read), not \(items)")
                return false
            }
            return true
        } catch {
            Issue.record("\(line.debugDescription) doesn't read back: \(error)")
            return false
        }
    }

    /// Tier: Strict (stop-ship).
    @Test(
        "a recorded fix_patterns line, pasted into .swiftstats.yml, reads back as the list that recorded it",
        .timeLimit(PBTBudget.timeLimit)
    )
    func recordedListsReadBack() async {
        let latch = FirstFailureLatch()
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: Self.patterns) { items in
            PBTTrace.note(items)
            let options = HistoryOptionsRecordTests.options(fix: items)
            let line = HistoryOptionsRecordTests.line("fix_patterns", of: options) ?? ""
            if Self.checkRoundTrip(items, line: line) == false {
                PBTTrace.firstFailure(items, latch: latch)
            }
        }
    }

    @Test(
        "a planted defect's line fails the check",
        arguments: [
            (["a | b", "c"], "fix_patterns: a | b | c"),
            (["a, b"], "fix_patterns: [a, b]"),
            (["it's"], "fix_patterns: ['it's']"),
            (["a\nb"], "fix_patterns: ['a\nb']"),
            (["a\u{7F}"], "fix_patterns: ['a\u{7F}']"),
            (["cafe\u{301}"], "fix_patterns: ['caf\u{E9}']"),
            (["a"], "fix_exclude_patterns: ['a']")
        ]
    )
    func defectsDetected(items: [String], line: String) {
        let defect = "recording \(items) as \(line.debugDescription)"
        PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(items, line: line)
        }
    }
}
