//
//  CopyCodeCountTests.swift
//  SwiftStatsCoreTests
//
//  When divergent clones (PRD §8) takes a function to hold a copy still:
//  it counts how often the function holds the copy's tokens, so writing
//  the copy once more isn't an edit, and editing one of two is.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Copy code counts")
struct CopyCodeCountTests {
    /// The file the function is in.
    static let file = CopyCodeTests.file
    /// The function, whose loop is the copy.
    static let source = CopyCodeTests.source
    /// The copy.
    static let loop = "    for value in values {\n        total += value * 2\n    }\n"
    /// The copy as a sweep left it.
    static let sweptLoop = loop.replacingOccurrences(of: "value * 2", with: "value.doubled")

    /// The function with `loops` where its copy is.
    static func holding(_ loops: String) -> String {
        source.replacingOccurrences(of: loop, with: loops)
    }

    /// Whether lines `lines` of the function in `old` read as edited once
    /// the file holds `now`, with no sweep.
    static func isEdited(_ old: String, _ now: String, lines: ClosedRange<Int>) throws -> Bool {
        let family = try #require(CodeFixture.families(old, file: file).first)
        let code = CopyCode(
            earlier: [file: try #require(CodeFixture.code(old, file: file))],
            now: [file: try #require(CodeFixture.code(now, file: file))],
            between: [:]
        )
        let unit = CodeFixture.fragment(family, lines: lines)
        return code.isEdited(unit, now: family, by: [CopyCodeTests.commit], swept: false)
    }

    @Test("a copy written once more isn't edited, by any commit or by one after a sweep")
    func writtenOnceMore() throws {
        let (swept, twice) = (Self.holding(Self.sweptLoop), Self.holding(Self.sweptLoop + Self.sweptLoop))

        #expect(try Self.isEdited(Self.source, Self.holding(Self.loop + Self.loop), lines: 3...5) == false)
        #expect(try CopyCodeTests.isEdited(now: twice, swept: true, step: (swept, twice), earlier: true) == false)
    }

    @Test("a commit that edits one of two copies a sweep left in the function edited it")
    func oneOfTwo() throws {
        let tripled = Self.sweptLoop.replacingOccurrences(of: "doubled", with: "tripled")
        let (twice, edited) = (Self.holding(Self.sweptLoop + Self.sweptLoop), Self.holding(Self.sweptLoop + tripled))

        #expect(try CopyCodeTests.isEdited(now: edited, swept: true, step: (twice, edited), earlier: true))
    }

    @Test("the tokens of a copy that repeats itself count once each")
    func repeating() throws {
        let calls = { (count: Int) in "func f() {\n\(String(repeating: "run()\n", count: count))}\n" }

        #expect(try Self.isEdited(calls(3), calls(2), lines: 2...3) == false)
        #expect(try Self.isEdited(calls(3), calls(1), lines: 2...3))
    }

    @Test("a whole function given an attribute is edited, though it holds all the tokens it did")
    func wholeWithAnAttribute() throws {
        let now = "@discardableResult\n" + Self.source
        let family = try #require(CodeFixture.families(Self.source, file: Self.file).first)
        let code = CopyCode(
            earlier: [Self.file: try #require(CodeFixture.code(Self.source, file: Self.file))],
            now: [Self.file: try #require(CodeFixture.code(now, file: Self.file))],
            between: [:]
        )

        #expect(code.isEdited(CodeFixture.whole(family), now: family, by: [CopyCodeTests.commit], swept: false))
        #expect(try Self.isEdited(Self.source, now, lines: 3...5) == false)

        // The same by a commit after a sweep that edited the function.
        let swept = Self.holding(Self.sweptLoop)
        let step = CommitStep(
            before: [Self.file: try #require(CodeFixture.code(swept, file: Self.file))],
            after: [Self.file: try #require(CodeFixture.code("@discardableResult\n" + swept, file: Self.file))]
        )
        let after = CopyCode(earlier: code.earlier, now: step.after, between: [CopyCodeTests.commit.hash: step])
        #expect(after.isEdited(CodeFixture.whole(family), now: family, by: [CopyCodeTests.commit], swept: true))
    }

    @Test("a copy a sweep left exactly half of is still followed")
    func exactlyHalfLeft() throws {
        // The copy is 12 tokens, and the sweep left six of them.
        let old = "func f() {\n    for value in values { total += -value * 2 }\n    done()\n}\n"
        let swept = "func f() {\n    for value in values { }\n    done()\n}\n"
        let now = swept.replacingOccurrences(of: "done()", with: "done(1)")
        let code = { (text: String) in [Self.file: try #require(CodeFixture.code(text, file: Self.file))] }
        let family = try #require(CodeFixture.families(old, file: Self.file).first)
        let files = CopyCode(
            earlier: try code(old),
            now: try code(now),
            between: [CopyCodeTests.commit.hash: CommitStep(before: try code(swept), after: try code(now))]
        )
        let unit = CodeFixture.fragment(family, lines: 2...2)

        #expect(files.isEdited(unit, now: family, by: [CopyCodeTests.commit], swept: true) == false)
    }

    @Test("a trailing comma isn't an edit")
    func trailingComma() throws {
        let calling = Self.source.replacingOccurrences(of: "value * 2", with: "twice(value, 2)")
        let now = calling.replacingOccurrences(of: "(value, 2)", with: "(value, 2,)")

        #expect(now != calling)
        #expect(try Self.isEdited(calling, now, lines: 3...5) == false)
    }

    @Test("a renamed function is asked by its new name first, should another have its old one")
    func oldNameTaken() throws {
        let swept = Self.holding(Self.sweptLoop)
        let after = swept.replacingOccurrences(of: "func sum(", with: "func total(")
            + "func sum(_ values: [Int]) -> Int { 0 }\n"

        #expect(try CopyCodeTests.isEdited(now: after, swept: true, step: (swept, after), earlier: true) == false)
    }

    @Test("a commit made after the function was renamed and before it was moved is asked about it")
    func renamedThenMoved() throws {
        let moved = "Total.swift"
        let swept = Self.holding(Self.sweptLoop).replacingOccurrences(of: "func sum(", with: "func total(")
        for (edit, isEdited) in [("return total", false), ("doubled", true)] {
            let after = swept.replacingOccurrences(of: edit, with: "\(edit) + 1")
            let family = try #require(CodeFixture.families(after, file: moved).first)
            let step = CommitStep(
                before: [Self.file: try #require(CodeFixture.code(swept, file: Self.file))],
                after: [Self.file: try #require(CodeFixture.code(after, file: Self.file))]
            )
            let code = CopyCode(
                earlier: [Self.file: try #require(CodeFixture.code(Self.source, file: Self.file))],
                now: [moved: try #require(CodeFixture.code(after, file: moved))],
                between: [CopyCodeTests.commit.hash: step]
            )
            let earlier = try #require(CodeFixture.families(Self.source, file: Self.file).first)
            let unit = CodeFixture.fragment(earlier, lines: 3...5)
            #expect(code.isEdited(unit, now: family, by: [CopyCodeTests.commit], swept: true) == isEdited)
        }
    }

    @Test("a copy a sweep moved past other statements of its function is found there")
    func reordered() throws {
        let other = "    let first = values.first ?? 0\n    print(first, separator: \"-\")\n    log(first)\n"
        let original = Self.holding(Self.loop + other)
        let swept = Self.holding(other + Self.loop)
        let step = (before: swept, after: swept.replacingOccurrences(of: "return total", with: "return total + 1"))
        let code = { (text: String) in [Self.file: try #require(CodeFixture.code(text, file: Self.file))] }
        // A later sweep edited the copy, so the commit is asked.
        let now = step.after.replacingOccurrences(of: "value * 2", with: "value.doubled")
        let family = try #require(CodeFixture.families(original, file: Self.file).first)
        let files = CopyCode(
            earlier: try code(original),
            now: try code(now),
            between: [CopyCodeTests.commit.hash: CommitStep(before: try code(step.before), after: try code(step.after))]
        )
        let unit = CodeFixture.fragment(family, lines: 3...5)

        #expect(files.isEdited(unit, now: family, by: [CopyCodeTests.commit], swept: true) == false)
    }

    @Test("a function that isn't where it should be counts as edited, as does a copy of no tokens")
    func notFound() throws {
        let other = "func other() {}\n"
        let family = try #require(CodeFixture.families(Self.source, file: Self.file).first)
        let (held, without) = (CodeFixture.code(Self.source, file: Self.file), CodeFixture.code(other, file: Self.file))
        let unit = CodeFixture.fragment(family, lines: 3...5)
        for (earlier, now) in [(held, without), (without, held)] {
            let files = CopyCode(
                earlier: [Self.file: try #require(earlier)],
                now: [Self.file: try #require(now)],
                between: [:]
            )
            #expect(files.isEdited(unit, now: family, by: [CopyCodeTests.commit], swept: false))
        }
        let around = Self.source.replacingOccurrences(of: "return total", with: "return total + 1")
        #expect(try Self.isEdited(Self.source, around, lines: 90...91))
    }
}
