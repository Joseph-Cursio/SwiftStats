import Foundation
@testable import SwiftStatsCore
import Testing

/// Which closures in initial values a type keeps, so that one that ran shows
/// the type in use and not only built (issue 65).
@Suite("Stored closures")
struct StoredClosuresTests {
    /// The columns of the closures kept in `member`, a member on line 2 of a
    /// type that `opening` starts.
    private static func columns(_ member: String, in opening: String) throws -> [Int] {
        try columns(member, in: opening, beside: "")
    }

    /// The columns of the closures kept in `member`, a member on line 2 of a
    /// type that `opening` starts, in a module that also has a file holding
    /// `other`.
    private static func columns(_ member: String, in opening: String, beside other: String) throws -> [Int] {
        let files = try [opening + "\n" + member + "\n}", other].enumerated().map { index, text in
            try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Kit/\(index).swift"))
        }
        let callers = ClosureCallers(files: files.map { ("Kit", $0) })
        return StoredClosures.starts(in: files[0], module: "Kit", callers: callers).map(\.column).sorted()
    }

    @Test("one that is all of an initial value, or an argument of its type's own initialiser, is kept", arguments: [
        ("var a = { 1 }", [9]),
        ("static let a = Client(b: { 1 }, c: { 2 })", [26, 36]),
        ("static let a = Client { 1 } c: { 2 }", [23, 32]),
        ("static let a = Self(b: { 1 })", [24]),
        ("static let a: Client = .init(b: { 1 })", [33]),
        ("static let a = Client.init(b: { 1 })", [31]),
        ("static let a = Client<Int>(b: { 1 })", [31]),
        ("static let a = Kit.Client(b: { 1 })", [30]),
        ("static let a = `Client`(b: { 1 })", [28]),
        ("static let a: Client? = .init(b: { 1 })", [34]),
        ("static let a: Client! = .init(b: { 1 })", [34]),
        ("static let a: Kit.Client = .init(b: { 1 })", [37]),
        ("static let a: Self? = .init(b: { 1 })", [32]),
        ("static let a: Client = (.init(b: { 1 }))", [34]),
        ("var a = ({ 1 })", [10]),
        ("var a = (({ 1 }))", [11]),
        ("static let a = Client(b: ({ 1 }))", [27])
    ])
    func kept(member: String, columns: [Int]) throws {
        #expect(try Self.columns(member, in: "struct Client {") == columns)
        #expect(try Self.columns(member, in: "extension Client {") == columns)
        #expect(try Self.columns(member, in: "extension Kit.Client {") == columns)
    }

    @Test("one given to an initialiser isn't when the type has one taking a closure it can't keep", arguments: [
        ("init(_ b: () -> Int) { }", false),
        ("init(_ b: @Sendable () -> Int) { }", false),
        ("init(_ b: (() -> Int)) { }", false),
        ("init(_ b: ((@Sendable () -> Int))) { }", false),
        ("init(_ b: @escaping (() -> Int)) { }", true),
        ("init(_ b: (() -> Int)...) { }", true),
        ("typealias B = () -> Int; init(_ b: B) { }", false),
        ("typealias B = @Sendable () -> Int; init(_ b: Client.B) { }", false),
        ("typealias B = () -> Int; init(_ b: @escaping B) { }", true),
        ("typealias B = () -> Int; init(_ b: B?) { }", true),
        ("typealias B = (() -> Int)?; init(_ b: B) { }", true),
        ("enum C { typealias B = () -> Int }; init(_ b: B) { }", true),
        ("init(_ b: @escaping () -> Int) { }", true),
        ("init(_ b: (() -> Int)?) { }", true),
        ("init(_ b: Int) { }", true),
        ("func c(_ b: () -> Int) { }", true)
    ])
    func initialiser(declared: String, isKept: Bool) throws {
        let member = "static let a = Client { 1 }; " + declared

        #expect(try Self.columns(member, in: "struct Client {").isEmpty != isKept)
        #expect(try Self.columns("var a = { 1 }; " + declared, in: "struct Client {") == [9])
    }

    @Test("one given for a label isn't when another initialiser takes one it can't keep for the same", arguments: [
        ("init(c: () -> Int) { }", [26, 33]),
        ("init(c: B) { }", [26, 33]),
        ("init(b: () -> Int) { }", [33]),
        ("init(b: B) { }", [33]),
        ("init(`b`: () -> Int) { }", [33]),
        ("init(_ a: Int, b c: () -> Int) { }", [33]),
        ("init(b: @escaping () -> Int) { }; init(b: () -> String) { }", [33]),
        ("init(_ b: () -> Int) { }", [26]),
        ("init(b: () -> Int, _ c: () -> Int) { }", []),
        ("init(b: () -> Int) { }; init(_ c: () -> Int) { }", []),
        ("init(b: @autoclosure () -> Int) { }", [26, 33]),
        ("init(_ b: @autoclosure () -> Int) { }", [26, 33])
    ])
    func labelled(declared: String, columns: [Int]) throws {
        let member = "static let a = Client(b: { 1 }, { 2 })"
        let other = "typealias B = () -> Int; extension Client { \(declared) }"

        #expect(try Self.columns(member, in: "struct Client {", beside: other) == columns)
        #expect(try Self.columns(member + "; " + declared, in: "struct Client {", beside: other) == columns)
    }

    @Test("a first trailing closure has no label, so it isn't when any label's may only be called", arguments: [
        ("Client { 1 } c: { 2 }", "init(d: () -> Int) { }", [32]),
        ("Client { 1 } c: { 2 }", "init(_ d: () -> Int) { }", [32]),
        ("Client { 1 } c: { 2 }", "init(c: () -> Int) { }", []),
        ("Client { 1 } c: { 2 }", "init(d: @autoclosure () -> Int) { }", [23, 32]),
        ("Client { 1 } _: { 2 }", "init(d: () -> Int) { }", [32]),
        ("Client { 1 } _: { 2 }", "init(_ d: () -> Int) { }", [])
    ])
    func trailing(call: String, declared: String, columns: [Int]) throws {
        let other = "extension Client { \(declared) }"

        #expect(try Self.columns("static let a = " + call, in: "struct Client {", beside: other) == columns)
    }

    @Test("one that building may call isn't", arguments: [
        "var a = { 1 }()",
        "var a = [1].map { $0 }",
        "var a = Other(b: { 1 })",
        "var a = Other { 1 }",
        "var a = Client.make { 1 }",
        "var a = [{ 1 }]",
        "var a: [Int: [Int]] = .init(grouping: []) { $0 }",
        "var a: Other = .init { 1 }",
        "var a = b(.init { 1 })",
        "var a = ({ 1 })()",
        "var a = ({ 1 }, 2)",
        "var a: Other? = .init { 1 }",
        "var a = Other.Client { 1 }",
        "var a = Client.Other { 1 }"
    ])
    func called(member: String) throws {
        #expect(try Self.columns(member, in: "struct Client {").isEmpty)
    }

    @Test("a nested type is named by the end of its path, its module's name included")
    func nested() throws {
        for called in ["Inner", "Outer.Inner", "Kit.Outer.Inner", "Outer<Int>.Inner", "Outer.Inner.init"] {
            #expect(try Self.columns("static let a = \(called) { 1 }", in: "extension Outer.Inner {").count == 1)
            #expect(try Self.columns("static let a = \(called) { 1 } }", in: "enum Outer { struct Inner {").count == 1)
        }
        #expect(try Self.columns("static let a = Outer { 1 }", in: "extension Outer.Inner {").isEmpty)
    }

    @Test("an initialiser that can only call a closure counts from any file, by its type's whole path", arguments: [
        ("extension Outer.Inner { init(b: () -> Int) { } }", false),
        ("extension Kit.Outer.Inner { init(b: () -> Int) { } }", false),
        ("extension Outer { struct Inner { init(b: () -> Int) { } } }", false),
        ("typealias B = () -> Int; extension Outer.Inner { init(b: B) { } }", false),
        ("extension Outer { typealias B = () -> Int }; extension Outer.Inner { init(b: Outer.B) { } }", false),
        ("extension Outer.Inner { init(b: @escaping () -> Int) { } }", true),
        ("extension Other.Inner { init(b: () -> Int) { } }", true),
        ("struct Inner { init(b: () -> Int) { } }", true),
        ("extension Other { typealias B = () -> Int }; extension Outer.Inner { init(b: B) { } }", true)
    ])
    func otherFile(other: String, isKept: Bool) throws {
        let member = "static let a = Inner { 1 }"

        #expect(try Self.columns(member, in: "extension Outer.Inner {", beside: other).isEmpty != isKept)
    }

    @Test("a typealias is found in a type named like its module, and by its module's name", arguments: [
        ("struct Kit { typealias B = () -> Int; struct Inner {", "B"),
        ("struct Kit { typealias B = () -> Int; struct Inner {", "Kit.B"),
        ("struct Other { typealias B = () -> Int; struct Inner {", "B"),
        ("struct Other { typealias B = () -> Int; struct Inner {", "Other.B"),
        ("struct Other { typealias B = () -> Int; struct Inner {", "Kit.Other.B"),
        ("typealias B = () -> Int; struct Other { struct Inner {", "Kit.B")
    ])
    func moduleName(opening: String, type: String) throws {
        let member = "static let a = Inner(b: { 1 }); init(b: "

        #expect(try Self.columns(member + type + ") { } }", in: opening).isEmpty)
        #expect(try Self.columns(member + "@escaping " + type + ") { } }", in: opening) == [25])
    }
}
