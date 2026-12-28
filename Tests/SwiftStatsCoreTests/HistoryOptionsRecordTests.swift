import Foundation
@testable import SwiftStatsCore
import Testing

/// How the history collector records its list-valued options (PRD §6.2,
/// §10.1; `YAMLFlowList`): each list as a one-line YAML flow sequence of
/// quoted texts, so two different lists never record the same line (the
/// ` | ` join this replaced recorded `["a | b"]` and `["a", "b"]` alike),
/// and every recorded line, pasted back into `.swiftstats.yml`, reads as
/// the options that recorded it.
@Suite("History options as recorded")
struct HistoryOptionsRecordTests {
    /// The standard options with `fix` as the fix patterns.
    static func options(fix: [String]) -> HistoryOptions {
        options(fix: fix, exclude: HistoryOptions.defaultFixExcludePatterns, ignore: [])
    }

    /// The standard options with `ignore` as the commits to ignore.
    static func options(ignore: [String]) -> HistoryOptions {
        let standard = HistoryOptions.standard
        return options(fix: standard.fixPatterns, exclude: standard.fixExcludePatterns, ignore: ignore)
    }

    /// The standard options with `fix`, `exclude` and `ignore` as the fix
    /// patterns, the exclusion patterns and the commits to ignore, and no
    /// body patterns.
    static func options(fix: [String], exclude: [String], ignore: [String]) -> HistoryOptions {
        options(fix: fix, exclude: exclude, ignore: ignore, body: [], bodyExclude: [])
    }

    /// The standard options with `fix`, `exclude` and `ignore` as the fix
    /// patterns, the exclusion patterns and the commits to ignore, and
    /// `body` and `bodyExclude` as the body patterns and body exclusion
    /// patterns.
    static func options(
        fix: [String],
        exclude: [String],
        ignore: [String],
        body: [String],
        bodyExclude: [String]
    ) -> HistoryOptions {
        let standard = HistoryOptions.standard
        return HistoryOptions(
            windowDays: standard.windowDays,
            fixPatterns: fix,
            fixExcludePatterns: exclude,
            fixBodyPatterns: body,
            fixBodyExcludePatterns: bodyExclude,
            fixBranchPatterns: standard.fixBranchPatterns,
            repeatWindowDays: standard.repeatWindowDays,
            halfLifeDays: standard.halfLifeDays,
            bulkFiles: standard.bulkFiles,
            ignoreRevs: ignore,
            couplingMinSupport: standard.couplingMinSupport
        )
    }

    /// `recorded` as the `history:` section of a `.swiftstats.yml`: each
    /// line indented under it, the dotted `coupling.min_support` as the
    /// nested mapping the file spells it with.
    static func configurationText(_ recorded: [String]) -> String {
        let nested = "coupling.min_support: "
        let lines = recorded.map { line in
            line.hasPrefix(nested) ? "coupling: {min_support: \(line.dropFirst(nested.count))}" : line
        }
        return "history:\n" + lines.map { "  \($0)\n" }.joined()
    }

    /// The line `options` records for `key`, or nil when it records none.
    /// Lines are found by key, not position, so a change in their shape
    /// fails an expectation instead of trapping the whole test run.
    static func line(_ key: String, of options: HistoryOptions) -> String? {
        options.recorded.first { $0.hasPrefix("\(key): ") }
    }

    /// The lines `options` records for its five fix pattern lists, in the
    /// order it records them.
    static func fixLines(of options: HistoryOptions) -> [String] {
        options.recorded.filter { $0.hasPrefix("fix_") }
    }

    /// `texts` as their Unicode scalars, to compare them scalar for scalar
    /// where `String`'s `==` would take canonical equivalents as equal.
    static func scalars(_ texts: [String]) -> [[Unicode.Scalar]] {
        texts.map { Array($0.unicodeScalars) }
    }

    /// The history options `recorded`, read back as a configuration.
    static func readBack(_ recorded: [String]) throws -> HistoryOptions {
        try SwiftStatsConfiguration.parse(configurationText(recorded), path: "c.yml").history
    }

    @Test("one pattern holding ' | ' and two patterns record different lines, as do one hash and two")
    func listsStayApart() {
        let joined = Self.options(
            fix: ["a | b"], exclude: ["c | d"], ignore: [], body: ["e | f"], bodyExclude: ["g | h"]
        )
        let split = Self.options(
            fix: ["a", "b"], exclude: ["c", "d"], ignore: [], body: ["e", "f"], bodyExclude: ["g", "h"]
        )

        #expect(Self.fixLines(of: joined) == [
            "fix_patterns: ['a | b']", "fix_exclude_patterns: ['c | d']", "fix_body_patterns: ['e | f']",
            "fix_body_exclude_patterns: ['g | h']", "fix_branch_patterns: ['^(fix|bugfix|hotfix)[/_-]']"
        ])
        #expect(Self.fixLines(of: split) == [
            "fix_patterns: ['a', 'b']", "fix_exclude_patterns: ['c', 'd']", "fix_body_patterns: ['e', 'f']",
            "fix_body_exclude_patterns: ['g', 'h']", "fix_branch_patterns: ['^(fix|bugfix|hotfix)[/_-]']"
        ])
        let oneHash = Self.options(ignore: ["abcdef0 1234567"])
        let twoHashes = Self.options(ignore: ["abcdef0", "1234567"])
        #expect(Self.line("ignore_revs", of: oneHash) == "ignore_revs: ['abcdef0 1234567']")
        #expect(Self.line("ignore_revs", of: twoHashes) == "ignore_revs: ['abcdef0', '1234567']")
    }

    /// The body lists are recorded even when empty, as `ignore_revs` is,
    /// and each list has its own line, so moving a pattern between the
    /// subject's and the body's lists changes what is recorded.
    @Test("the body pattern lists are recorded empty, and a pattern moved between subject and body lists shows")
    func bodyListsRecorded() throws {
        let empty = Self.options(fix: [], exclude: [], ignore: [])
        #expect(Self.line("fix_body_patterns", of: empty) == "fix_body_patterns: []")
        #expect(Self.line("fix_body_exclude_patterns", of: empty) == "fix_body_exclude_patterns: []")
        let subject = Self.options(fix: ["a"], exclude: ["b"], ignore: [])
        let body = Self.options(fix: [], exclude: [], ignore: [], body: ["a"], bodyExclude: ["b"])
        #expect(subject.recorded != body.recorded)
        #expect(Self.fixLines(of: body) == [
            "fix_patterns: []", "fix_exclude_patterns: []", "fix_body_patterns: ['a']",
            "fix_body_exclude_patterns: ['b']", "fix_branch_patterns: ['^(fix|bugfix|hotfix)[/_-]']"
        ])
        let read = try Self.readBack(body.recorded)
        #expect(read == body)
        #expect(read.fixBodyPatterns == ["a"])
        #expect(read.fixBodyExcludePatterns == ["b"])
    }

    @Test(
        "an item is single-quoted, its quotes doubled, unless it holds a tab, a line break or a control",
        arguments: [
            ([], "[]"),
            ([""], "['']"),
            (["it's"], "['it''s']"),
            (["a, b", "]", "[c]", "#d", "e: f"], "['a, b', ']', '[c]', '#d', 'e: f']"),
            (["~", "null", "1", "true"], "['~', 'null', '1', 'true']"),
            ([#"\bfix\b"#, #"say "fix""#], #"['\bfix\b', 'say "fix"']"#),
            (["é \u{1F469}\u{200D}\u{1F4BB}"], "['é \u{1F469}\u{200D}\u{1F4BB}']"),
            (["a\tb"], #"["a\tb"]"#),
            ([#"\b"x"\#n"#], #"["\\b\"x\"\u000A"]"#),
            (["\u{FEFF}'\u{2028}\u{0}", "\u{85}"], #"["\uFEFF'\u2028\u0000", "\u0085"]"#)
        ]
    )
    func quoting(items: [String], line: String) {
        #expect(YAMLFlowList.text(items) == line)
        #expect(Self.line("fix_patterns", of: Self.options(fix: items)) == "fix_patterns: \(line)")
    }

    @Test("the default options' recorded text, pasted into .swiftstats.yml, reads back as the defaults")
    func defaultsRoundTrip() throws {
        let text = Self.configurationText(HistoryOptions.standard.recorded)

        #expect(text == #"""
        history:
          window: 90d
          fix_patterns: ['^(fix|fixes|fixed)\b', '^hotfix\b']
          fix_exclude_patterns: ['(?<![^\W_])(swiftlint|lint|violations?|warnings?)(?![^\W_])', \#
        '^(style|chore|revert)(\(.*\))?!?:', '^revert "']
          fix_body_patterns: ['^fix(es|ed)?:? \S*(#|/issues/)\d+']
          fix_body_exclude_patterns: []
          fix_branch_patterns: ['^(fix|bugfix|hotfix)[/_-]']
          repeat_window: 14d
          half_life: 90d
          bulk_files: 30
          ignore_revs: []
          coupling: {min_support: 3}

        """#)
        #expect(try Self.readBack(HistoryOptions.standard.recorded) == HistoryOptions.standard)
    }

    @Test("lists that need quoting or escapes, and hashes all digits, read back as recorded")
    func awkwardRoundTrip() throws {
        let options = Self.options(
            fix: [
                "a | b", "it's", "x, y", "a\tb", "line\nbreak", #"\"quoted\""#, "b\u{FEFF}om", "fix\u{2028}",
                "nul\u{0}", "del\u{7F}", "nel\u{85}"
            ],
            exclude: [],
            ignore: ["abcdef0", "1234567", "0000000e1"],
            body: ["^fixes: ", "it's\n"],
            bodyExclude: ["co-authored-by", "a | b"]
        )

        let read = try Self.readBack(options.recorded)
        #expect(read == options)
        #expect(Self.scalars(read.fixPatterns) == Self.scalars(options.fixPatterns))
    }

    /// A pattern's scalars are kept as written: `NSRegularExpression`
    /// matches scalars, so a precomposed `é` and `e` with a combining acute
    /// are different patterns, though `String`'s `==` takes them as equal.
    @Test("precomposed and decomposed spellings of one text record different lines, each read back as written")
    func spellingsStayApart() throws {
        let composed = Self.options(fix: ["caf\u{E9}"])
        let decomposed = Self.options(fix: ["cafe\u{301}"])

        let composedLine = Self.line("fix_patterns", of: composed).map { Array($0.utf8) }
        let decomposedLine = Self.line("fix_patterns", of: decomposed).map { Array($0.utf8) }
        #expect(composedLine == Array("fix_patterns: ['caf\u{E9}']".utf8))
        #expect(decomposedLine == Array("fix_patterns: ['cafe\u{301}']".utf8))
        let composedRead = try Self.readBack(composed.recorded).fixPatterns
        let decomposedRead = try Self.readBack(decomposed.recorded).fixPatterns
        #expect(Self.scalars(composedRead) == Self.scalars(composed.fixPatterns))
        #expect(Self.scalars(decomposedRead) == Self.scalars(decomposed.fixPatterns))
    }

    /// The configuration drops a scalar's leading byte order mark as it
    /// reads the file (Foundation's UTF-8 decoding, under Yams), so no
    /// configured pattern starts with one; such a list, made in code, still
    /// records a line of its own, but reads back without the mark.
    @Test("a leading byte order mark is escaped, and is the one thing reading the line back drops")
    func leadingByteOrderMark() throws {
        let options = Self.options(fix: ["\u{FEFF}bom"])

        #expect(Self.line("fix_patterns", of: options) == #"fix_patterns: ["\uFEFFbom"]"#)
        #expect(options.recorded != Self.options(fix: ["bom"]).recorded)
        #expect(try Self.readBack(options.recorded).fixPatterns == ["bom"])
    }
}
