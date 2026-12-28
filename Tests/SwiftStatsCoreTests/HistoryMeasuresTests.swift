import Foundation
@testable import SwiftStatsCore
import Testing

/// What history measures from a lineage: test matching, test changes,
/// change coupling and commit classification (PRD §7.13).
@Suite("History measures")
struct HistoryMeasuresTests {
    @Test("tests are found by file name: exact, then topical, then the enclosing type")
    func testNames() {
        let matcher = TestNameMatcher(testFiles: [
            "Tests/LibTests/FunctionScannerBodyTests.swift",
            "Tests/LibTests/FunctionScannerHeaderTests.swift",
            "Tests/LibTests/InteractiveTriageAcceptTests.swift",
            "Tests/LibTests/ShapeTests.swift",
            "Tests/LibTests/ParserSpec.swift"
        ])

        #expect(matcher.matches(file: "Sources/Lib/Shape.swift", typeName: nil) == ["Shape"])
        #expect(matcher.matches(file: "Sources/Lib/FunctionScanner.swift", typeName: nil)
            == ["FunctionScannerBody", "FunctionScannerHeader"])
        #expect(matcher.matches(file: "Sources/Lib/InteractiveTriage+Accept.swift", typeName: nil)
            == ["InteractiveTriageAccept"])
        #expect(matcher.matches(file: "Sources/Lib/Grammar.swift", typeName: "Parser") == ["Parser"])
        #expect(matcher.matches(file: "Sources/Lib/Unrelated.swift", typeName: "Nothing").isEmpty)
        #expect(TestNameMatcher.typeName(of: "Lib::Outer.Inner::func f()") == "Inner")
        #expect(TestNameMatcher.typeName(of: "Lib::func f()") == nil)
    }

    @Test("a change that also touches a test counts as a test change, and apart when the test matches by name")
    func testChanges() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            "Sources/Lib/Shape.swift": HistorySources.area(),
            "Tests/LibTests/ShapeTests.swift": "func testArea() {}\n"
        ])
        try repository.commit("Add the shape and its test", day: 0)
        try repository.write([
            "Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 1\n        "),
            "Tests/LibTests/ShapeTests.swift": "func testArea() { _ = 1 }\n"
        ])
        try repository.commit("Change both", day: 1)
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 2\n        ")])
        try repository.commit("Change the shape only", day: 2)
        try repository.write([
            "Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 3\n        "),
            "Tests/LibTests/DrawingTests.swift": "func testDrawing() {}\n"
        ])
        try repository.commit("Change the shape and a test named for a feature", day: 3)
        try repository.write([
            "Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 4\n        "),
            "Tests/LibTests/Fixture.txt": "4\n"
        ])
        try repository.commit("Change the shape and a file that isn't Swift", day: 4)

        let area = try #require(try repository.history().family("func area()"))

        #expect(area.hasTests)
        #expect(area.changes == 5)
        #expect(area.testChanges == 2)
        #expect(area.anyTestChanges == 3)
    }

    @Test("families changed together often enough are coupled")
    func coupling() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            "Sources/Lib/Shape.swift": HistorySources.area(),
            "Sources/Lib/Other.swift": "func other() -> Int {\n    0\n}\n"
        ])
        try repository.commit("Add", day: 0)
        for step in 1...2 {
            try repository.write([
                "Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = \(step)\n        "),
                "Sources/Lib/Other.swift": "func other() -> Int {\n    \(step)\n}\n"
            ])
            try repository.commit("Change both, \(step)", day: step)
        }

        let pairs = try repository.history().coupling

        #expect(pairs.count == 1)
        #expect(pairs.first?.support == 3)
        let namesAreCoupled = pairs.first.map { pair in
            [pair.familyA, pair.familyB].allSatisfy { family in family.contains("area") || family.contains("other") }
        }
        #expect(namesAreCoupled == true)
    }

    @Test("fix and revert subjects, and .git-blame-ignore-revs lines, are recognised")
    func classification() {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: .standard, ignored: ["abcdef1"], windowStart: 0, modules: modules)
        let commit = { (subject: String, hash: String) in
            classifier.facts(of: HistoryCommit(hash: hash, time: 1, subject: subject, body: "", changes: []))
        }

        #expect(commit("Fix the parser", "1111111").isFix)
        #expect(commit("fixes #12", "1111111").isFix)
        #expect(commit("Resolve the protocols as a fixed point", "1111111").isFix == false)
        #expect(commit("hotfix: the lexer", "1111111").isFix)
        // Naming a bug or a regression says nothing of what a commit did.
        #expect(commit("Send bug reports to the owner", "1111111").matchesFix == false)
        #expect(commit("Add a regression test for the lexer", "1111111").matchesFix == false)
        #expect(commit("Fix the mechanical SwiftLint warnings", "1111111").isFix == false)
        #expect(commit("Fix the parser", "abcdef1234").isFix == false)
        #expect(commit("Revert \"Add it\"", "1111111").isRevert)
        let quoting = commit("Revert \"Fix the parser\"", "1111111")
        #expect(quoting.isRevert && quoting.matchesFix == false && quoting.isFix == false)
        #expect(quoting.exclusion == "excluded-subject")
    }

    /// Each body says the commit fixes an issue, so only the subject's type
    /// can stop it counting.
    @Test("by default a style:, chore: or revert: subject is no fix, with a scope, a ! or neither", arguments: [
        ("revert!: work around a bug", true),
        ("revert(core)!: work around a bug", true),
        ("Revert!: work around a bug", true),
        ("chore!: drop the bug workaround", true),
        ("style(core)!: tidy up after the bug", true),
        ("chore: drop the bug workaround", true),
        ("revert !: work around a bug", false),
        ("revert!!: work around a bug", false),
        ("fix!: round to the penny", false),
        ("fix(core)!: round to the penny", false)
    ])
    func excludedTypes(subject: String, isExcluded: Bool) {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: .standard, ignored: [], windowStart: 0, modules: modules)
        let commit = HistoryCommit(hash: "1111111", time: 1, subject: subject, body: "Fixes #12\n", changes: [])
        let facts = classifier.facts(of: commit)

        #expect(facts.matchesFix)
        #expect(facts.isFix != isExcluded)
        #expect(facts.exclusion == (isExcluded ? "excluded-subject" : nil))
    }

    @Test("revert: starts a revert's subject in any letter case; a sentence is one only as Revert …", arguments: [
        ("revert: fix: the total", true),
        ("Revert: the cache", true),
        ("REVERT: the cache", true),
        ("revert(core): the total had a bug", true),
        ("Revert(core)!: the cache", true),
        ("revert!: the cache", true),
        ("Revert the cache", true),
        ("Revert \"Add the cache\"", true),
        ("Reverted the cache", false),
        ("Reverted: the cache", false),
        ("revert \"fix: the total\"", false),
        ("revert number of tries: back from 2 to 5", false),
        ("fix: revert: the cache", false),
        ("reverts: count them", false)
    ])
    func revertSubjects(subject: String, isRevert: Bool) {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: .standard, ignored: [], windowStart: 0, modules: modules)
        let commit = { (body: String) in
            classifier.facts(of: HistoryCommit(hash: "1111111", time: 1, subject: subject, body: body, changes: []))
        }

        #expect(commit("").isRevert == isRevert)
        // The body's test is only for what git revert writes there.
        #expect(commit("revert: the cache\n").isRevert == isRevert)
        #expect(commit("This reverts commit 1234567.\n").isRevert)
    }

    @Test("every hash in .git-blame-ignore-revs is read, whatever its comments and line ends are")
    func ignoreRevs() {
        let written = Data("# sweeps\nABCDEF1234 # format\n\nnot-a-hash\n".utf8)
        #expect(CommitClassifier.ignoreRevs(in: written) == ["abcdef1234"])

        // Comments in Latin-1; 0x85 would be a line break if it were read so.
        let latin1 = Data("# caf".utf8) + [0xE9] + Data("\nabcdef1 # ".utf8) + [0x85] + Data("2222222\n3333333".utf8)
        #expect(CommitClassifier.ignoreRevs(in: latin1) == ["abcdef1", "3333333"])
        // A line that isn't a comment and isn't UTF-8 names nothing.
        #expect(CommitClassifier.ignoreRevs(in: Data([0xE9]) + Data("abcdef1\n2222222".utf8)) == ["2222222"])
        #expect(CommitClassifier.ignoreRevs(in: Data("\u{FEFF}abcdef1\r\n2222222\r3333333 ".utf8))
            == ["abcdef1", "2222222", "3333333"])
        #expect(CommitClassifier.ignoreRevs(in: Data()).isEmpty)
    }

    @Test("the fix rate keeps four places, and some but not all fixes never read 0 or 1")
    func fixRateHeld() {
        #expect(HistoryMeasures.fixRate(1, of: 20_001) == 0.0001)
        #expect(HistoryMeasures.fixRate(20_000, of: 20_001) == 0.9999)
        #expect(HistoryMeasures.fixRate(1, of: 200_001) == 0.0001)
        #expect(HistoryMeasures.fixRate(199_999, of: 200_000) == 0.9999)
        #expect(HistoryMeasures.fixRate(7, of: 7) == 1)
        #expect(HistoryMeasures.fixRate(0, of: 7) == 0)
        #expect(HistoryMeasures.fixRate(0, of: 0) == nil)
        // Ordinary rates are unchanged.
        #expect(HistoryMeasures.fixRate(1, of: 3) == 0.3333)
        #expect(HistoryMeasures.fixRate(29, of: 100) == 0.29)
        #expect(HistoryMeasures.fixRate(9_998, of: 10_000) == 0.9998)
    }

    @Test("the Jaccard similarity of two sorted lists")
    func jaccard() {
        #expect(HistoryMatcher.jaccard([1, 2, 3], [2, 3, 4]) == 0.5)
        #expect(HistoryMatcher.jaccard([], []) == 0)
        #expect(HistoryMatcher.jaccard([1], [1]) == 1)
    }
}
