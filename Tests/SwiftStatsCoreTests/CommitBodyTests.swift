import Foundation
@testable import SwiftStatsCore
import Testing

/// Fix commits found by their bodies (PRD §7.13, §10.1): a commit is a fix
/// when its subject matches `history.fix_patterns` or its body matches
/// `history.fix_body_patterns`, unless its subject matches
/// `history.fix_exclude_patterns` or its body matches
/// `history.fix_body_exclude_patterns`, and it isn't a sweep. Body
/// patterns see the body as git gives it, `^` and `$` matching at each of
/// its lines. With the default options, which set no body patterns, a body
/// changes nothing.
@Suite("Fix commits by body")
struct CommitBodyTests {
    /// One commit of a fix label fixture, with what the default options
    /// made of it when it was labelled.
    private struct LabelledCommit: Decodable {
        let commit: String
        let subject: String
        let matched: Bool
        let excluded: String?
    }

    /// A fix label fixture's commits.
    private struct LabelledSample: Decodable {
        let commits: [LabelledCommit]
    }

    /// The facts of a commit with `subject` and `body` under the standard
    /// options with `body` and `bodyExclude` as the body patterns and body
    /// exclusions, and with `abcdef1` ignored.
    private static func facts(
        _ subject: String,
        _ body: String,
        body bodyPatterns: [String],
        bodyExclude: [String]
    ) -> CommitFacts {
        let standard = HistoryOptions.standard
        let options = HistoryOptionsRecordTests.options(
            fix: standard.fixPatterns,
            exclude: standard.fixExcludePatterns,
            ignore: [],
            body: bodyPatterns,
            bodyExclude: bodyExclude
        )
        return facts(subject, body, options: options, hash: "1111111")
    }

    /// The facts of a commit with `subject`, `body` and `hash` under
    /// `options`, with `abcdef1` ignored, changing one Swift file of the
    /// package.
    private static func facts(_ subject: String, _ body: String, options: HistoryOptions, hash: String) -> CommitFacts {
        facts(subject, body, options: options, hash: hash, files: 1)
    }

    /// The facts of a commit with `subject`, `body` and `hash` under
    /// `options`, with `abcdef1` ignored, changing `files` Swift files of
    /// the package.
    private static func facts(
        _ subject: String,
        _ body: String,
        options: HistoryOptions,
        hash: String,
        files: Int
    ) -> CommitFacts {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: options, ignored: ["abcdef1"], windowStart: 0, modules: modules)
        let changes = (0..<files).map { index in
            let path = "Sources/Lib/File\(index).swift"
            return FileChange(status: "M", oldPath: path, newPath: path, oldBlob: "a", newBlob: "b")
        }
        return classifier.facts(of: HistoryCommit(hash: hash, time: 1, subject: subject, body: body, changes: changes))
    }

    @Test("a body that matches a body pattern makes a fix of a subject that matches none")
    func bodyMatchCounts() {
        let subject = "Follow a precondition one hop through a helper call"
        let body = "The checker missed it.\n\nFixes: #12\n"

        let found = Self.facts(subject, body, body: ["^fixes:"], bodyExclude: [])
        #expect(found.isFix)
        #expect(found.subjectMatchesFix == false)
        #expect(found.bodyMatchesFix)
        #expect(found.matchesFix)
        #expect(found.exclusion == nil)
        // Without body patterns the same commit is no fix.
        let standard = Self.facts(subject, body, body: [], bodyExclude: [])
        #expect(standard.isFix == false)
        #expect(standard.matchesFix == false)
        // The subject patterns never read the body, which says "fix".
        let subjectOnly = Self.facts(subject, "Fix the checker.\n", body: [], bodyExclude: [])
        #expect(subjectOnly.subjectMatchesFix == false)
        // A body pattern never reads the subject.
        let other = Self.facts("Tidy the parser", "Nothing to add.\n", body: ["^nothing\\b"], bodyExclude: [])
        #expect(other.subjectMatchesFix == false)
        #expect(other.bodyMatchesFix)
        let missed = Self.facts("Nothing to add", "Fixes: #3\n", body: ["^nothing\\b"], bodyExclude: [])
        #expect(missed.bodyMatchesFix == false)
    }

    @Test("a body that matches a body exclusion vetoes a subject that matches a fix pattern")
    func bodyExclusionVetoesSubject() {
        let vetoed = Self.facts("Fix the parser", "Only the lint changes.\n", body: [], bodyExclude: ["\\blint\\b"])

        #expect(vetoed.subjectMatchesFix)
        #expect(vetoed.excludedBody)
        #expect(vetoed.excludedSubject == false)
        #expect(vetoed.isFix == false)
        // Still listed among the matches, with why it doesn't count.
        #expect(vetoed.matchesFix)
        #expect(vetoed.exclusion == "excluded-body")
        // A body exclusion vetoes a body match too.
        let both = Self.facts("Tidy", "Fixes: #4, lint only\n", body: ["^fixes:"], bodyExclude: ["\\blint\\b"])
        #expect(both.isFix == false)
        #expect(both.exclusion == "excluded-body")
        // A body the exclusion doesn't match leaves the fix.
        let kept = Self.facts("Fix the parser", "The lexer dropped a token.\n", body: [], bodyExclude: ["\\blint\\b"])
        #expect(kept.isFix)
    }

    @Test("a subject that matches a subject exclusion vetoes a body that matches a body pattern")
    func subjectExclusionVetoesBody() {
        let vetoed = Self.facts("Clear the SwiftLint warnings", "Fixes: #3\n", body: ["^fixes:"], bodyExclude: [])

        #expect(vetoed.bodyMatchesFix)
        #expect(vetoed.excludedSubject)
        #expect(vetoed.isFix == false)
        #expect(vetoed.exclusion == "excluded-subject")
        // Both exclusions: the subject's is named first.
        let both = Self.facts("Clear the lint warnings", "Fixes: #3, lint\n", body: ["^fixes:"], bodyExclude: ["lint"])
        #expect(both.isExcluded)
        #expect(both.exclusion == "excluded-subject")
        // A sweep is named before either, and never counts.
        let options = HistoryOptionsRecordTests.options(
            fix: [],
            exclude: [],
            ignore: [],
            body: ["^fixes:"],
            bodyExclude: ["lint"]
        )
        let sweep = Self.facts("Reformat", "Fixes: #5, lint\n", options: options, hash: "abcdef1234")
        #expect(sweep.bodyMatchesFix)
        #expect(sweep.isFix == false)
        #expect(sweep.exclusion == "ignored")
    }

    @Test("in a body, ^ and $ match at each line's start and end, and \\A and \\z at the body's")
    func anchorsMatchLines() {
        let trailer = "Say what changed.\nFixes: #4\n\nCo-Authored-By: Someone <someone@example.com>\n"
        let midLine = "It says Fixes: #4 in the middle of a line.\n"

        #expect(Self.facts("Tidy", trailer, body: ["^fixes:"], bodyExclude: []).isFix)
        #expect(Self.facts("Tidy", midLine, body: ["^fixes:"], bodyExclude: []).isFix == false)
        #expect(Self.facts("Tidy", "It hit a crash\nthen stopped.\n", body: ["crash$"], bodyExclude: []).isFix)
        #expect(Self.facts("Tidy", "A crash here.\n", body: ["crash$"], bodyExclude: []).isFix == false)
        #expect(Self.facts("Tidy", trailer, body: ["\\Afixes:"], bodyExclude: []).isFix == false)
        #expect(Self.facts("Tidy", "Fixes: #4\n", body: ["\\Afixes:"], bodyExclude: []).isFix)
        #expect(Self.facts("Tidy", trailer, body: ["#4\\z"], bodyExclude: []).isFix == false)
        // Trailers are part of the body as git gives it.
        let vetoed = Self.facts("Fix the parser", trailer, body: [], bodyExclude: ["^co-authored-by:"])
        #expect(vetoed.exclusion == "excluded-body")
    }

    @Test("an empty body, a message that is only a subject, is matched like any text")
    func emptyBody() {
        let bodyPatterns = ["\\bfix", "^fixes:", "crash$"]
        let exclusions = ["\\blint\\b", "^co-authored-by:"]

        let plain = Self.facts("Add a view", "", body: bodyPatterns, bodyExclude: exclusions)
        #expect(plain.bodyMatchesFix == false)
        #expect(plain.isFix == false)
        let fix = Self.facts("Fix the parser", "", body: bodyPatterns, bodyExclude: exclusions)
        #expect(fix.excludedBody == false)
        #expect(fix.isFix)
        #expect(fix.exclusion == nil)
        // An empty body is matched like any text: a pattern that matches
        // empty text matches it, so every commit is a fix.
        let everything = Self.facts("Add a view", "", body: ["\\A"], bodyExclude: [])
        #expect(everything.bodyMatchesFix)
        #expect(everything.isFix)
        #expect(Self.facts("Fix the parser", "", body: [], bodyExclude: [".*"]).exclusion == "excluded-body")
    }

    @Test("a scan's history counts a fix found by its body, and lists one a body exclusion vetoes")
    func scanned() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area()])
        try repository.commit("Add the shape", day: 0)
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 1\n        ")])
        try repository.commit("Follow the area through a helper\n\nThe area was wrong.\n\nFixes: #12", day: 10)
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 2\n        ")])
        try repository.commit("Fix the area\n\nOnly the lint changes.\n\nCo-Authored-By: A <a@example.com>", day: 12)

        // Without body lists only the subjects count.
        try repository.write([".swiftstats.yml": "history:\n  fix_body_patterns: []\n"])
        let standard = try repository.history()
        #expect(try #require(standard.family("func area()")).allFixes == 1)
        #expect(standard.fixCommits.map(\.subject) == ["Fix the area"])
        #expect(standard.commitLog.map(\.fix) == [true, false, false])

        let configuration = """
            history:
              fix_body_patterns: ['^fixes:']
              fix_body_exclude_patterns: ['^only the lint']

            """
        try repository.write([".swiftstats.yml": configuration])
        let history = try repository.history()
        let area = try #require(history.family("func area()"))
        #expect(area.allFixes == 1)
        #expect(area.fixes == 1)
        let notes = history.fixCommits.map { "\($0.subject): \($0.excluded ?? "counted")" }
        #expect(notes == ["Fix the area: excluded-body", "Follow the area through a helper: counted"])
        #expect(history.commitLog.map(\.fix) == [false, true, false])
    }

    @Test("by default a body says fix by a line that starts with Fixes and an issue, not by closing one", arguments: [
        ("Fixes #12", true),
        ("The total was off.\n\nfixes: #12\nCo-Authored-By: A <a@example.com>", true),
        ("Fixed owner/repo#12", true),
        ("Fix https://github.com/owner/repo/issues/12", true),
        ("Closes #12", false),
        ("Resolves #12", false),
        ("This also fixes #12", false),
        ("Fixes the total of #12", false),
        ("Fixes 12 totals", false),
        ("Prefixes #12", false),
        ("", false)
    ])
    func defaultBody(body: String, isFix: Bool) {
        #expect(Self.facts("Round to the penny", body, options: .standard, hash: "1111111").isFix == isFix)
    }

    @Test("a revert a body exclusion matches is listed as counting, since it counts as a revert")
    func revertNotExcluded() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            ".swiftstats.yml": "history:\n  fix_body_exclude_patterns: ['^this reverts']\n",
            "Sources/Lib/Shape.swift": HistorySources.area()
        ])
        try repository.commit("Add the shape", day: 0)
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 1\n        ")])
        try repository.commit("Tidy the area", day: 10)
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area()])
        try repository.commit("Revert \"Tidy the area\"\n\nThis reverts commit 1234567.", day: 12)

        let history = try repository.history()
        #expect(try #require(history.family("func area()")).reverts == 1)
        let notes = history.revertCommits.map { "\($0.subject): \($0.excluded ?? "counted")" }
        #expect(notes == ["Revert \"Tidy the area\": counted"])
    }

    @Test(
        "with the default subject lists each labelled commit classifies as it did when labelled, whatever its body",
        arguments: ["SwiftInferProperties", "SwiftProjectLintRules"]
    )
    func defaultsUnchanged(_ name: String) throws {
        let sample: LabelledSample = try LabelFixtureTests.load("FixLabels", name)
        let standard = HistoryOptions.standard
        let options = HistoryOptionsRecordTests.options(
            fix: standard.fixPatterns, exclude: standard.fixExcludePatterns, ignore: []
        )
        let bodies = ["", "Fix a bug.\nFixes: #1\n\nThe lint warnings.\nCo-Authored-By: A <a@example.com>\n"]

        #expect(sample.commits.count == 30)
        #expect(sample.commits.filter(\.matched).count == 3)
        // The fixture holds no file counts; its one sweep (SwiftInferProperties'
        // 3477f68c38) is given one file over the threshold, the rest one file.
        #expect(sample.commits.filter { $0.excluded == "sweep" }.count == (name == "SwiftInferProperties" ? 1 : 0))
        for labelled in sample.commits {
            let files = labelled.excluded == "sweep" ? HistoryOptions.standard.bulkFiles + 1 : 1
            for body in bodies + [labelled.subject + "\n"] {
                let found = Self.facts(labelled.subject, body, options: options, hash: labelled.commit, files: files)
                let context = Comment(rawValue: labelled.commit)
                #expect(found.subjectMatchesFix == labelled.matched, context)
                #expect(found.matchesFix == labelled.matched, context)
                #expect(found.bodyMatchesFix == false, context)
                #expect(found.excludedBody == false, context)
                #expect(found.isFix == (labelled.matched && labelled.excluded == nil), context)
                if labelled.matched {
                    #expect(found.exclusion == labelled.excluded, context)
                }
            }
        }
    }
}
