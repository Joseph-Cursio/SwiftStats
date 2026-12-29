//
//  SyntaxTypeGapTests.swift
//  SwiftStatsCoreTests
//
//  Types that SwiftCodeMetrics 0.3.2 misses or takes for another, so that
//  the syntax side has no edge where the index has one and the cross-check
//  calls that one `unclassified`. Each is a known issue: the test says so
//  when a version of the library reads it right. No generator draws these.
//  The library's own issues for them, in the order of the tests:
//  https://github.com/Joseph-Cursio/SwiftCodeMetrics/issues/37
//  https://github.com/Joseph-Cursio/SwiftCodeMetrics/issues/38
//  https://github.com/Joseph-Cursio/SwiftCodeMetrics/issues/39
//

@testable import SwiftStatsCore
import Testing

/// The gaps, and the same type written another way, which is read right.
@Suite("Types SwiftCodeMetrics misses")
struct SyntaxTypeGapTests {
    /// Two nested types, a static subscript and a top-level namesake.
    private static let declarations = """
        struct Record { var name = "" }
        enum Facts { struct Record { var text = "" } }
        enum Depot {
            static subscript(place: Int) -> Int { place }
            static func make() -> Int { 1 }
        }
        enum Odd {
            struct even { static let one = 1 }
            struct Even { static let one = 1 }
            struct `Odder` { static let one = 1 }
        }

        """

    /// The syntax side's type edges of the declarations and `source`, as
    /// "<source's path> -> <target's path>".
    private static func edges(_ source: String) throws -> [String] {
        try SyntaxCouplingHarness.single(declarations + source).built().report.typeEdges.map { edge in
            "\(edge.source.typePath) -> \(edge.target.typePath)"
        }
    }

    @Test("a name in an extension of a nested type is the top-level type's, which the compiler takes")
    func extensionOfNested() throws {
        // `Record` here isn't `Facts.Record`: an extension's scope is the
        // file's, not `Facts`'.
        let extended = try Self.edges("extension Facts.Record { init(_ record: Record) { text = record.name } }")
        let other = try Self.edges("extension Facts.Record { init(_ record: Lib::Record) { text = record.name } }")

        withKnownIssue("the extended type's own name is found first") {
            #expect(extended == ["Facts.Record -> Record"])
        }
        #expect(other == ["Facts.Record -> Record"])
    }

    @Test("a static subscript's base is a mention of its type")
    func staticSubscript() throws {
        let subscripted = try Self.edges("struct User { func run() -> Int { Depot[1] } }")
        let called = try Self.edges("struct User { func run() -> Int { Depot.make() } }")

        withKnownIssue("a subscript's base isn't read as a type") {
            #expect(subscripted == ["User -> Depot"])
        }
        #expect(called == ["User -> Depot"])
    }

    @Test("a nested type with a lower-case name is a type like any other in an expression")
    func lowerCaseType() throws {
        let lower = try Self.edges("struct User { func run() -> Int { Odd.even.one } }")
        let upper = try Self.edges("struct User { func run() -> Int { Odd.Even.one } }")
        let escaped = try Self.edges("struct User { func run() -> Int { Odd.`Odder`.one } }")

        withKnownIssue("the outer type is taken for it") {
            #expect(lower == ["User -> Odd.even"])
        }
        #expect(upper == ["User -> Odd.Even"])
        // The first letter tells, not the backticks.
        #expect(escaped == ["User -> Odd.`Odder`"])
    }
}
