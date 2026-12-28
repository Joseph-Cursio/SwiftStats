//
//  MarkdownFunctionNameTests.swift
//  SwiftStatsCoreTests
//
//  Long function names in the Markdown reports (PRD §10, issue 183): which
//  names are shortened, at 120 characters and at five labels, what a
//  shortened name keeps of each form a key can have, and which names stay
//  whole however long they are.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Markdown function names")
struct MarkdownFunctionNameTests {
    /// A type long enough that a function taking one has a long name.
    private static let long = "Dictionary<String, Array<" + String(repeating: "Word", count: 30) + ">>"

    /// Names with `L` for a long type, and how each is shown.
    private static let shortened = [
        ("T.U::init?(a: L)", "T.U::init?(a:) …"),
        ("T::static func ==(_: L, _: L) -> Bool", "T::static func ==(_:_:) …"),
        ("T::prefix func -(_: L) -> T", "T::prefix func -(_:) …"),
        ("func f<A, B>(_: A, b: L...) async throws(E) -> B where A: Hashable", "func f(_:b:) …"),
        ("func `default`(`in`: L)", "func `default`(`in`:) …"),
        ("Array where Element == (Int, Int)::func f(_: L)", "Array where Element == (Int, Int)::func f(_:) …"),
        ("M::T::class func f(_: L) -> Int", "M::T::class func f(_:) …"),
        ("T::subscript(_: L) -> Int / { set }", "T::subscript(_:) / { set } …"),
        ("func f(_: L) #2", "func f(_:) #2 …"),
        ("func f(_: L) #if os(macOS)", "func f(_:) #if os(macOS) …"),
        ("func f(_: L) / func g(b: L) -> Int", "func f(_:) / func g(b:) …"),
        ("func f(_: L) / var x: Int { get }", "func f(_:) / var x: Int { get } …")
    ]

    /// Long names of anything else.
    private static let kept = [
        "T::var x: \(long)",
        "T::var x: \(long) { get }",
        "T::func \(String(repeating: "aTestOfSomething", count: 9))()",
        "T::init() where A == \(long)",
        "Sources/Lib/\(String(repeating: "Folder/", count: 20))File.swift",
        "T::func `\(String(repeating: "reads ", count: 20))and / or`()",
        "func f(_: \(long)",
        "deinit \(long)"
    ]

    @Test("a name of 120 characters is whole, and one of 121 is shortened")
    func limit() {
        let name = { (length: Int) in "T::func f(_: \(String(repeating: "A", count: length - 14)))" }

        #expect(name(120).count == 120)
        #expect(MarkdownFunctionName.short(name(120)) == name(120))
        #expect(name(121).count == 121)
        #expect(MarkdownFunctionName.short(name(121)) == "T::func f(_:) …")
    }

    @Test("five labels are all shown, and of six the first three and how many more there are")
    func labels() {
        #expect(MarkdownFunctionName.short("init(a: \(Self.long), b: Int, _: Int, d: Int, e: Int)")
            == "init(a:b:_:d:e:) …")
        #expect(MarkdownFunctionName.short("init(a: \(Self.long), b: Int, _: Int, d: Int, e: Int, f: Int)")
            == "init(a:b:_:+3 more) …")
    }

    @Test(
        "a shortened name keeps its path, modifiers and labels, and drops generics, types, effects and constraints",
        arguments: shortened
    )
    func forms(form: String, expected: String) {
        let name = form.replacingOccurrences(of: "L", with: Self.long)

        #expect(MarkdownFunctionName.short(name) == expected)
    }

    @Test("names that aren't functions with parameters are whole", arguments: kept)
    func whole(name: String) {
        #expect(name.count > MarkdownFunctionName.limit)
        #expect(MarkdownFunctionName.short(name) == name)
    }

    @Test("the note is there when a code span ends in a shortened name, and only then")
    func note() {
        let short = MarkdownFunctionName.short("func f(_: \(Self.long))")
        let escaped = MarkdownFunctionName.short("`T`::func f(_: \(Self.long))")

        #expect(MarkdownFunctionName.note(for: ["| \(MarkdownCode.span(short)) |"]).count == 2)
        #expect(MarkdownFunctionName.note(for: ["| \(MarkdownCode.span(escaped)) |"]).count == 2)
        #expect(MarkdownFunctionName.note(for: ["| `func f()` | and so on … |", ""]).isEmpty)
    }
}
