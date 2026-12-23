//
//  CopyCodeTests.swift
//  SwiftStatsCoreTests
//
//  What the code of a copy settles for divergent clones (PRD §8), and what
//  it leaves as history and the diff have it when it can't be read.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Copy code")
struct CopyCodeTests {
    /// The file the function is in.
    static let file = "Sum.swift"
    /// A function whose lines 3 to 5 are a copy.
    static let source = """
    func sum(_ values: [Int]) -> Int {
        var total = 0
        for value in values {
            total += value * 2
        }
        return total
    }

    """
    /// The commit that changed the function and isn't a sweep.
    static let commit = HistoryLogEntry(hash: "c1", date: "2026-01-02T00:00:00Z", sweep: false, fix: false)

    /// Whether `commit` edited the copy, for a function that was `source`,
    /// is `now`, was changed by a sweep too when `swept`, and that `step`
    /// says the commit turned from one version into another.
    static func isEdited(
        now: String,
        swept: Bool,
        step: (before: String, after: String)?,
        earlier: Bool
    ) throws -> Bool {
        let before = try #require(CodeFixture.families(source, file: file).first)
        let after = try #require(CodeFixture.families(now, file: file).first)
        let change = try step.map { step in
            CommitStep(
                before: [file: try #require(CodeFixture.code(step.before, file: file))],
                after: [file: try #require(CodeFixture.code(step.after, file: file))]
            )
        }
        let code = CopyCode(
            earlier: earlier ? [file: try #require(CodeFixture.code(source, file: file))] : [:],
            now: [file: try #require(CodeFixture.code(now, file: file))],
            between: change.map { [commit.hash: $0] } ?? [:]
        )
        return code.isEdited(
            CodeFixture.fragment(before, lines: 3...5),
            now: after,
            by: [commit],
            swept: swept
        )
    }

    @Test("a copy whose code can't be read counts as edited, at any of the commits")
    func unread() throws {
        let around = Self.source.replacingOccurrences(of: "return total", with: "return total + 1")
        let swept = Self.source.replacingOccurrences(of: "value * 2", with: "value.doubled")
        let step = (before: swept, after: swept.replacingOccurrences(of: "return total", with: "return total + 1"))

        #expect(try Self.isEdited(now: around, swept: false, step: nil, earlier: true) == false)
        #expect(try Self.isEdited(now: around, swept: false, step: nil, earlier: false))
        #expect(try Self.isEdited(now: step.after, swept: true, step: step, earlier: true) == false)
        #expect(try Self.isEdited(now: step.after, swept: true, step: nil, earlier: true))
        // Without a sweep the commit made the difference, whatever its step says.
        #expect(try Self.isEdited(now: step.after, swept: false, step: step, earlier: true))
        let gone = "func other() {}\n"
        #expect(try Self.isEdited(now: step.after, swept: true, step: (before: gone, after: gone), earlier: true))
    }

    @Test("a commit that renamed the function is asked by both of its names")
    func renamed() throws {
        let swept = Self.source.replacingOccurrences(of: "value * 2", with: "value.doubled")
        let renamed = swept.replacingOccurrences(of: "func sum(", with: "func total(")
        let edited = renamed.replacingOccurrences(of: ".doubled", with: ".tripled")

        #expect(try Self.isEdited(
            now: renamed,
            swept: true,
            step: (before: swept, after: renamed),
            earlier: true
        ) == false)
        #expect(try Self.isEdited(now: edited, swept: true, step: (before: swept, after: edited), earlier: true))
    }

    @Test("a copy a sweep left less than half of counts as edited by a later commit")
    func lessThanHalfLeft() throws {
        let rewrite = { (loop: String) in
            Self.source.replacingOccurrences(
                of: "for value in values {\n        total += value * 2\n    }",
                with: loop
            )
        }
        let around = { (text: String) in text.replacingOccurrences(of: "return total", with: "return total + 1") }
        // The copy is 11 tokens: the first is five edits from it, the second six.
        let half = rewrite("for value in values { run() }")
        let less = rewrite("for value in list { run() }")

        #expect(try Self.isEdited(now: around(half), swept: true, step: (half, around(half)), earlier: true) == false)
        #expect(try Self.isEdited(now: around(less), swept: true, step: (less, around(less)), earlier: true))
    }
}
