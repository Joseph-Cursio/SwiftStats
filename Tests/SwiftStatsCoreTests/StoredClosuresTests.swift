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
        let text = opening + "\n" + member + "\n}"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        return StoredClosures.starts(in: file, module: "Lib").map(\.column).sorted()
    }

    @Test("one that is all of an initial value, or an argument of its type's own initialiser, is kept", arguments: [
        ("var a = { 1 }", [9]),
        ("static let a = Client(b: { 1 }, c: { 2 })", [26, 36]),
        ("static let a = Client { 1 } c: { 2 }", [23, 32]),
        ("static let a = Self(b: { 1 })", [24]),
        ("static let a: Client = .init(b: { 1 })", [33]),
        ("static let a = Client.init(b: { 1 })", [31]),
        ("static let a = Client<Int>(b: { 1 })", [31])
    ])
    func kept(member: String, columns: [Int]) throws {
        #expect(try Self.columns(member, in: "struct Client {") == columns)
        #expect(try Self.columns(member, in: "extension Client {") == columns)
        #expect(try Self.columns(member, in: "extension Kit.Client {") == columns)
    }

    @Test("one given to an initialiser isn't when the type has one taking a closure it can't keep", arguments: [
        ("init(_ b: () -> Int) { }", false),
        ("init(_ b: @Sendable () -> Int) { }", false),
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

    @Test("one that building may call isn't", arguments: [
        "var a = { 1 }()",
        "var a = [1].map { $0 }",
        "var a = Other(b: { 1 })",
        "var a = Other { 1 }",
        "var a = Client.make { 1 }",
        "var a = [{ 1 }]",
        "var a: [Int: [Int]] = .init(grouping: []) { $0 }",
        "var a: Other = .init { 1 }",
        "var a = b(.init { 1 })"
    ])
    func called(member: String) throws {
        #expect(try Self.columns(member, in: "struct Client {").isEmpty)
    }
}
