import Foundation
@testable import SwiftStatsCore
import Testing

/// Null values in `.swiftstats.yml` (PRD §10.1): a key given null, a
/// plain value that is empty, `~`, `null`, `Null` or `NULL`, whatever its
/// tag, reads exactly as if it were missing, at every level, so
/// `generated: ~` keeps the default globs, a duration, a floor, a list or
/// a threshold given null keeps its default, a collector named with no
/// value has no settings and no warning, and `arguments` or `path` given
/// null under a collector that takes neither is no error. An unknown key
/// is still refused, whatever its value, and a quoted `'null'` is text.
@Suite("Configuration null values")
struct ConfigurationNullTests {
    /// The configuration `text` holds.
    static func parsed(_ text: String) throws -> SwiftStatsConfiguration {
        try SwiftStatsConfiguration.parse(text, path: "c.yml")
    }

    @Test(
        """
        a key given no value, ~, null, Null or NULL, after a tag or not, reads exactly as the configuration \
        without it, at every level
        """,
        arguments: [
            ("generated: ~\n", ""), ("generated:\nexcluded: [a]\n", "excluded: [a]\n"),
            ("excluded: null\nstore: ~\n", ""), ("excluded: NULL\nstore: Null\n", ""),
            ("store: !!str null\ngenerated: !!str\nhistory: !t ~\n", ""),
            ("history:\n  window:\n  repeat_window: ~\n  half_life: null\n  bulk_files: ~\n", ""),
            (
                "history: {fix_patterns: ~, fix_exclude_patterns: ~, ignore_revs: ~, coupling: {min_support: ~}}\n",
                ""
            ),
            ("history:\n  fix_body_patterns: ~\n  fix_body_exclude_patterns: !!seq\n", ""),
            ("history: {fix_body_patterns: null, fix_patterns: [a]}\n", "history: {fix_patterns: [a]}\n"),
            ("history: {coupling: ~}\nsignals: ~\ncollectors: ~\n", ""),
            ("signals:\n  hotspot: {threshold: ~}\n  bug-prone: ~\n  weak-tests: {coverage: ~, mutants: null}\n", ""),
            (
                "collectors:\n  swiftlint:\n    enabled: ~\n    path: ~\n    options: ~\n    arguments: ~\n",
                "collectors:\n  swiftlint: {}\n"
            ),
            ("collectors:\n  index: {path: ~}\n  build: {path: null}\n", "collectors: {index: {}, build: {}}\n"),
            ("collectors:\n  jazzy:\n  dependencies: ~\n  coverage: {arguments: ~}\n", "collectors: {coverage: {}}\n"),
            ("collectors: {swiftmutator: {options: {workers: ~, timeout: null}}}\n", "collectors: {swiftmutator: {}}\n")
        ]
    )
    func nullReadsAsMissing(withNull: String, without: String) throws {
        let missing = try Self.parsed(without)

        #expect(try Self.parsed(withNull) == missing)
    }

    @Test("""
        an unknown key given null is still refused, generated given null keeps the default globs, and a null \
        document is the default configuration
        """)
    func unknownNullRefused() throws {
        #expect(throws: ScanError.configurationInvalid("c.yml", "unknown key(s): bogus")) {
            try Self.parsed("bogus: ~\n")
        }
        #expect(throws: ScanError.configurationInvalid("c.yml", "unknown key(s) under `history`: windows")) {
            try Self.parsed("history: {windows: ~}\n")
        }
        #expect(try Self.parsed("generated:\n").generated == GeneratedCode.defaultGlobs)
        #expect(try Self.parsed("collectors:\n  jazzy:\n").unusedKeys.isEmpty)
        for document in ["~\n", "null\n", "--- ~\n"] {
            #expect(try Self.parsed(document) == Self.parsed(""), "\(document.debugDescription)")
        }
    }

    @Test("a quoted null is the text, where a plain one after a tag is still null")
    func quotedNullIsText() throws {
        #expect(try Self.parsed("store: 'null'\n").store == "null")
        #expect(try Self.parsed("store: \"~\"\n").store == "~")
        #expect(try Self.parsed("store: !!str null\n").store == nil)
    }

    @Test(
        "a null item of a list is an error, as it isn't text, where a quoted one is the text",
        arguments: [
            ("excluded: [~]", "`excluded` must be a list of path globs"),
            ("excluded:\n  -\n  - a", "`excluded` must be a list of path globs"),
            ("generated: [a, NULL]", "`generated` must be a list of path globs"),
            ("history: {fix_patterns: [null]}", "`history.fix_patterns` holds an invalid regular expression"),
            (
                "history: {fix_exclude_patterns: [!!str ~]}",
                "`history.fix_exclude_patterns` holds an invalid regular expression"
            ),
            (
                "history: {fix_body_patterns: [a, Null]}",
                "`history.fix_body_patterns` holds an invalid regular expression"
            ),
            (
                "history: {fix_body_exclude_patterns: [~]}",
                "`history.fix_body_exclude_patterns` holds an invalid regular expression"
            ),
            ("history: {ignore_revs: [~]}", "`history.ignore_revs` must be a list of commit hashes"),
            (
                "collectors: {coverage: {arguments: [--skip, ~]}}",
                "`collectors.coverage.arguments` must be a list of strings; only `--skip <regex>` pairs are allowed"
            )
        ]
    )
    func nullItemRefused(text: String, reason: String) {
        #expect(throws: ScanError.configurationInvalid("c.yml", reason)) {
            try Self.parsed(text + "\n")
        }
    }

    @Test("a quoted null in a list is the text")
    func quotedNullItem() throws {
        #expect(try Self.parsed("excluded: ['~', \"null\"]\n").excluded == ["~", "null"])
        #expect(try Self.parsed("history: {fix_patterns: ['null']}\n").history.fixPatterns == ["null"])
    }
}
