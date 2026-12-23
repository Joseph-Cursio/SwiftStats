//
//  AlikeFunctionsTests.swift
//  SwiftStatsCoreTests
//
//  Which functions are alike enough for divergent clones (PRD §8) to set
//  one against the other when only their signatures pair them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Alike functions")
struct AlikeFunctionsTests {
    /// Seven runs of three tokens.
    static let short = "func f() { a() }"

    /// Whether the functions `first` and `second`, in a file each, are alike.
    static func alike(_ first: String, _ second: String) throws -> Bool {
        let files = ["First.swift": first, "Second.swift": second]
        let units = try files.sorted { $0.key < $1.key }.map { file, source in
            CodeFixture.whole(try #require(CodeFixture.families(source, file: file).first))
        }
        let code = CopyCode(
            earlier: files.reduce(into: [:]) { $0[$1.key] = CodeFixture.code($1.value, file: $1.key) },
            now: [:],
            between: [:]
        )
        return code.areAlike(units[0], units[1])
    }

    @Test("two functions are alike when they share three fifths of their code, whichever is first")
    func threshold() throws {
        // Each call after a line break adds three runs.
        let longer = { (calls: Int) in "func f() { a()\(String(repeating: "\n b()", count: calls)) }" }

        #expect(try Self.alike(Self.short, "func g() { \"text\".b() }") == false)
        // 7 runs of each shared: 14 of 7 + 7 + 3n.
        #expect(try Self.alike(Self.short, longer(3)))
        #expect(try Self.alike(Self.short, longer(4)) == false)
        #expect(try Self.alike(longer(4), Self.short) == false)
        // 12 of 10 + 10: three fifths exactly.
        #expect(try Self.alike("func f() { a(1).b }", "func f() { a(1, 2) }"))
        // 26 of 13 + 31: a little over 59%.
        #expect(try Self.alike(longer(2), longer(8)) == false)
    }

    @Test("names, numbers, regexes and text don't tell functions apart", arguments: [
        ("a(1)", "b(2.5)"),
        ("a([\"s\", \"t\", \"u\", \"v\"])", "b([\"w\", \"x\", \"y\", \"y z\"])"),
        ("a([1, 2, 3, 4])", "b([1.5, 2.5, 3.5, 4.5])"),
        ("a([/a/, /b/, /c/])", "b([/d/, /e/, /f/])"),
        ("a { $0 + $1 + $2 }", "b { c + d + e }")
    ])
    func names(first: String, second: String) throws {
        #expect(try Self.alike("func f() { \(first) }", "func g() { \(second) }"))
    }

    @Test("functions whose code isn't known are alike")
    func unknown() throws {
        let family = try #require(CodeFixture.families(Self.short, file: "First.swift").first)

        #expect(CopyCode.unread.areAlike(CodeFixture.whole(family), CodeFixture.whole(family)))
    }
}
