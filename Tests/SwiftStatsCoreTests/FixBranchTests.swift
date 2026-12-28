import Foundation
@testable import SwiftStatsCore
import Testing

/// Fixes known by the merge that brought them in, and what they count for
/// in a function's history (PRD §7.13, issue 179).
@Suite("Fixes from a merged branch")
struct FixBranchTests {
    /// The function's file.
    private static let file = "Sources/Lib/Shape.swift"

    /// The body of `area()` with `line` in it.
    private static func area(_ line: String) -> [String: String] {
        [file: HistorySources.area(extra: "\(line)\n        ")]
    }

    /// A repository whose first commit adds `area()`.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        try repository.write([file: HistorySources.area()])
        try repository.commit("Add the shape", day: 0)
        return repository
    }

    /// The facts of a commit with `subject` that `merge` brought in.
    private static func facts(
        _ subject: String,
        merge: MergeCommit?,
        options: HistoryOptions = .standard
    ) -> CommitFacts {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: options, ignored: [], windowStart: 0, modules: modules)
        var commit = HistoryCommit(hash: "1111111", time: 1, subject: subject, body: "", changes: [])
        commit.merge = merge
        return classifier.facts(of: commit)
    }

    /// A merge with `subject` and no body.
    private static func merge(_ subject: String) -> MergeCommit {
        MergeCommit(hash: "2", subject: subject, body: "")
    }

    @Test("a merge says fix by its branch or its title, unless either is excluded", arguments: [
        ("fix/total", "", true),
        ("fix-total", "", true),
        ("fix_total", "", true),
        ("Fix/Total", "", true),
        ("bugfix/total", "", true),
        ("hotfix/total", "", true),
        ("total", "Fix the total", true),
        ("fixtures/total", "", false),
        ("fixed-point", "", false),
        ("feature/fix-total", "", false),
        ("total", "Round to the penny", false),
        ("fix/swiftlint-warnings", "", false),
        ("fix_lint_errors", "", false),
        ("fix/total", "Fix the lint violations", false),
        ("fix/total", "chore: tidy the till", false)
    ])
    func mergeNames(branch: String, title: String, isFix: Bool) {
        let message = "Merge pull request #1 from owner/\(branch)"
        let facts = Self.facts("Round it", merge: MergeCommit(hash: "2", subject: message, body: title))

        #expect(facts.isFix == isFix)
        #expect(facts.matchesFix == isFix)
        #expect(facts.saysFix == false)
    }

    @Test("a pattern that matches empty text says nothing of a branch or title that isn't there")
    func missingNames() throws {
        let options = try SwiftStatsConfiguration.parse(
            """
            history:
              fix_branch_patterns: ['^(?!feature/)']
              fix_exclude_patterns: ['^$']
            """,
            path: ".swiftstats.yml"
        ).history

        #expect(Self.facts("Round it", merge: Self.merge("Add receipts (#12)"), options: options).isFix == false)
        #expect(Self.facts("Round it", merge: Self.merge("Merge branch 'total'"), options: options).isFix)
    }

    @Test("a commit's own exclusion beats what its merge is called")
    func excludedCommit() {
        let merge = MergeCommit(hash: "2", subject: "Merge branch 'fix/total'", body: "")

        #expect(Self.facts("Wrap the lines SwiftLint finds too long", merge: merge).exclusion == "excluded-subject")
        #expect(Self.facts("chore: bump the version", merge: merge).isFix == false)
        #expect(Self.facts("Round it", merge: nil).isFix == false)
    }

    @Test("commits only their merge calls fixes count once, and those that say so themselves each count")
    func oneBranchOneFix() throws {
        for (subjects, fixes) in [
            (["Count the corners", "Count them once", "Skip the empty ones"], 1),
            (["Count the corners", "Fix the count", "Skip the empty ones"], 1),
            (["Fix the corners", "Fix the count", "Skip the empty ones"], 2)
        ] {
            let repository = try Self.repository()
            defer { repository.remove() }
            try repository.merge(
                branch: "fix/corners",
                commits: subjects,
                message: "Merge branch 'fix/corners'",
                day: 10
            ) { try repository.write(Self.area("_ = \($0)")) }

            let history = try repository.history()
            let area = try #require(history.family("func area()"))

            #expect(area.changes == 4)
            #expect(area.fixes == fixes, "\(subjects)")
            #expect(area.allFixes == fixes, "\(subjects)")
            // They change the same line, but as one piece of work.
            #expect(area.repeatedFixes == 0, "\(subjects)")
            #expect(history.fixCommits.count == 3)
            #expect(history.commitLog.map(\.fix) == [true, true, true, false])
        }
    }

    @Test("the commit that adds a function is no fix of it, though it is one of what it changes")
    func addedByAFix() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        var files = Self.area("_ = corner()")
        files["Sources/Lib/Corner.swift"] = "func corner() -> Int {\n    4\n}\n"
        try repository.write(files)
        try repository.commit("Fix the area", day: 10)

        let history = try repository.history()
        let corner = try #require(history.family("func corner()"))

        #expect(try #require(history.family("func area()")).fixes == 1)
        #expect(corner.changes == 1)
        #expect(corner.fixes == 0)
        #expect(corner.allFixes == 0)
        #expect(corner.fixScore == 0)
        #expect(corner.fixRate == 0)
    }

    @Test("a function its fix branch added and went on writing has no fix, unless a commit says so", arguments: [
        ("Address the review", 0), ("Fix the corner", 1)
    ])
    func addedByABranch(second: String, fixes: Int) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.merge(
            branch: "fix/corner",
            commits: ["Fix the crash", second],
            message: "Merge branch 'fix/corner'",
            day: 10
        ) { number in
            try repository.write(["Sources/Lib/Corner.swift": "func corner() -> Int {\n    \(number)\n}\n"])
        }

        let corner = try #require(try repository.history().family("func corner()"))

        #expect(corner.changes == 2)
        #expect(corner.fixes == fixes)
        #expect(corner.repeatedFixes == 0)
    }

    @Test("a branch's one fix is dated by its newest commit")
    func branchDate() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.git(["checkout", "-q", "-b", "fix/corners"])
        for (day, line) in [(1, "_ = 1"), (100, "_ = 2")] {
            try repository.write(Self.area(line))
            try repository.commit("Count the corners", day: day)
        }
        try repository.git(["checkout", "-q", "main"])
        try repository.git(
            ["merge", "-q", "--no-ff", "-m", "Merge branch 'fix/corners'", "fix/corners"],
            environment: HistoryRepository.dated(101)
        )

        let area = try #require(try repository.history().family("func area()"))

        // The window starts on day 11, between the two.
        #expect(area.fixes == 1)
        #expect(area.allFixes == 1)
        #expect(try #require(area.fixScore) > 0.99)
    }

    /// Each case is what `area()` holds after its first fix and after its
    /// second, two days later.
    @Test("a fix is repeated when it changes a line an earlier one wrote", arguments: [
        ("_ = 1", "_ = 2", 1),
        // The second puts back what the first took out.
        ("", "_ = 0", 1),
        // It adds a line and leaves the first one's alone.
        ("_ = 1\n        _ = 0", "_ = 1\n        _ = 0\n        _ = 3", 0),
        // It changes a comment the first one wrote, and another line.
        ("// Once.\n        _ = 1", "// Twice.\n        _ = 1\n        _ = 3", 0),
        // It takes out a line any place in the function might have.
        ("do {\n        _ = 1\n        }", "_ = 1", 0),
        // It moves the first one's line in a space.
        ("_ = 1\n        _ = 0", "  _ = 1\n        _ = 0\n        _ = 3", 0)
    ])
    func repeatedLines(first: String, second: String, repeated: Int) throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        for (day, line) in [(0, "_ = 0"), (10, first), (12, second)] {
            try repository.write(Self.area(line))
            try repository.commit(day == 0 ? "Add the shape" : "Fix the area", day: day)
        }

        let area = try #require(try repository.history().family("func area()"))

        #expect(area.fixes == 2)
        #expect(area.repeatedFixes == repeated)
    }

    @Test("a fix is compared with every earlier one in the repeat window, not only the last", arguments: [
        (12, 1), (24, 1), (25, 0)
    ])
    func earlierFixes(day: Int, repeated: Int) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        for (fixed, lines) in [(10, "_ = 1"), (11, "_ = 1\n        _ = 5"), (day, "_ = 2\n        _ = 5")] {
            try repository.write(Self.area(lines))
            try repository.commit("Fix the area", day: fixed)
        }

        #expect(try #require(try repository.history().family("func area()")).repeatedFixes == repeated)
    }

    @Test("a second branch that fixes the first one's lines is one repeated fix, however many commits it has")
    func repeatedBranch() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        for (offset, branch) in ["fix/corners", "fix/corners-again"].enumerated() {
            try repository.merge(
                branch: branch,
                commits: ["Count the corners", "Count the sides"],
                message: "Merge branch '\(branch)'",
                day: 10 + offset
            ) { number in
                // Each commit writes one of the two lines.
                let sides = number == 0 ? offset : offset + 1
                try repository.write(Self.area("let corners = \(offset + 1)\n        let sides = \(sides)"))
            }
        }

        let area = try #require(try repository.history().family("func area()"))

        #expect(area.fixes == 2)
        #expect(area.repeatedFixes == 1)
    }

    @Test("a one-line function's fixes are compared too")
    func oneLine() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        for day in 0...2 {
            try repository.write([Self.file: "func total() -> Int { \(day) }\n"])
            try repository.commit("Fix the total", day: day)
        }

        let total = try #require(try repository.history().family("func total()"))

        #expect(total.fixes == 2)
        #expect(total.repeatedFixes == 1)
    }
}
