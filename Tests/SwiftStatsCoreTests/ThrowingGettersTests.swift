//
//  ThrowingGettersTests.swift
//  SwiftStatsCoreTests
//
//  Which of a package's properties can throw when read, what a call of
//  their value takes, and which regions show that something else threw
//  (PRD §7.8, issue 65).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Finding the properties whose getter can throw.
@Suite("Throwing getters")
struct ThrowingGettersTests {
    /// Where a region shows that no getter threw before each marker in
    /// `text`, by what may have: the columns.
    private static func ends(_ text: String) throws -> [[[Int]]] {
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        let getters: ThrowingGetters.Names = ["bad": [], "step": [.unlabelled(1)], "plan": [.any]]
        let bases = CrashMarkerPositions.markers(of: file, module: "Lib", getters: getters).map(\.basis)
        return bases.map { basis -> [[Int]] in
            guard case .afterReads(let causes) = basis else {
                return []
            }
            return causes.map { if case .getter(let ends) = $0 { ends.map(\.column) } else { [] } }
        }
    }

    @Test("a property's getter that can throw is found by its name, and nothing else that throws is")
    func throwingGetters() throws {
        let text = """
            struct A {
                var a: Int { get throws { 1 } }
                var `b`: Int { get async throws(C) { 1 } }
                var c: Int { get async { try! d() } }
                var e: Int { 1 }
                subscript(f: Int) -> Int { get throws { 1 } }
                func g() throws -> Int { 1 }
            }
            protocol H { var h: Int { get throws } }
            """
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))

        #expect(ThrowingGetters.names(in: [file]) == ["a": [], "b": [], "h": []])
    }

    @Test("what a call of a throwing getter's value takes is found when that can throw too, through typealiases")
    func thrownByValues() throws {
        let text = """
            typealias Step = @Sendable (Int, Int) throws -> Int
            typealias Next = Step
            typealias Loop = Loop
            struct Calm { func callAsFunction() -> Int { 1 } }
            struct A {
                var a: () throws -> Int { get throws { b } }
                var c: (() async throws -> Int)! { get throws { b } }
                var d: Next { get throws { b } }
                var e: (Int...) throws -> Int { get throws { b } }
                var f: (repeat each T) throws -> Int { get throws { b } }
                var g: () -> Int { get throws { b } }
                var h: Calm { get throws { b } }
                var i: Loop { get throws { b } }
                var j: () throws -> Int { b }
            }
            struct B { var a: (Int) throws -> Int { get throws { b } } }
            """
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))

        #expect(ThrowingGetters.names(in: [file]) == [
            "a": [.unlabelled(0), .unlabelled(1)],
            "c": [.unlabelled(0)],
            "d": [.unlabelled(2)],
            "e": [.any],
            "f": [.any],
            "g": [],
            "h": [],
            "i": []
        ])
    }

    @Test("where a type's value can throw when called, each property but a closure may have such a type", arguments: [
        ("extension Lib.Other { func callAsFunction() throws { } }", true),
        ("protocol Calls { func callAsFunction(at: Int) throws -> Int }", true),
        ("struct Calm { func callAsFunction() { }; func other() throws { } }", false)
    ])
    func callableValues(declared: String, isCallable: Bool) throws {
        let text = declared + """

            typealias Name = Other
            struct A {
                var a: Other { get throws { b } }
                var b: any Calls { get throws { b } }
                var c: Name { get throws { b } }
                var d: () -> Int { get throws { b } }
                var e: () throws -> Int { get throws { b } }
            }
            """
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        let any: Set<ThrowingGetters.Arguments> = isCallable ? [.any] : []

        #expect(ThrowingGetters.names(in: [file]) == ["a": any, "b": any, "c": any, "d": [], "e": [.unlabelled(0)]])
    }

    @Test("an optional's, a collection's or a known type's value is called only when any type's may be", arguments: [
        ("struct Fire { func callAsFunction() throws { } }", false, false),
        ("struct Fire { }; extension Lib.Fire { func callAsFunction() throws { } }", false, false),
        ("actor Fire { }; class Base { func callAsFunction() throws { } }", false, false),
        ("enum Fire { struct Data { func callAsFunction() throws { } } }", false, true),
        ("struct Fire<Data> { func callAsFunction() throws { } }", false, true),
        ("struct Fire { }; protocol Calls { func callAsFunction() throws }", true, true),
        ("struct Fire { }; protocol Calls { }; extension Calls { func callAsFunction() throws { } }", true, true),
        ("struct Fire { }; extension Array { func callAsFunction() throws { } }", true, true)
    ])
    func plainValues(declared: String, isAny: Bool, isDataCallable: Bool) throws {
        let types = [
            "list": "[Int]", "map": "[Int: Int]", "maybe": "Fire?", "pair": "(Int, Int)", "type": "Fire.Type",
            "names": "Names", "count": "Swift.Int", "data": "Data", "fire": "Fire", "reply": "Reply"
        ]
        let properties = types.map { "var \($0): \($1) { get throws { b } }" }.joined(separator: "\n")
        let text = declared + "\ntypealias Names = [String]\nstruct A {\n" + properties + "\n}"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        let found = ThrowingGetters.names(in: [file])

        #expect(found.count == types.count)
        for (name, arguments) in found {
            let isCallable = ["fire", "reply"].contains(name) || (name == "data" ? isDataCallable : isAny)
            #expect(arguments == (isCallable ? [.any] : []), "\(name)")
        }
    }

    @Test("a typealias's name that a type has too may be the type's")
    func namedLikeType() throws {
        let text = """
            struct Fire { func callAsFunction() throws { } }
            struct Out { typealias Fire = String; typealias Names = [String] }
            struct A { var fire: Fire { get throws { b } }; var names: Names { get throws { b } } }
            """
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))

        #expect(ThrowingGetters.names(in: [file]) == ["fire": [.any], "names": []])
    }

    // `step` and `plan` have a throwing getter, whose closure can throw too
    // when called with one argument.
    @Test("a region where a call ends shows a function's error unless a getter's closure can throw too", arguments: [
        ("_ = try step(1) + a!", [[13]]),
        ("_ = try b.step(1) + a!", [[15]]),
        ("_ = try step { } + a!", [[13]]),
        ("_ = try step() + a!", [[13, 15]]),
        ("_ = try step(at: 1) + a!", [[13, 20]]),
        ("_ = try step(1) { } + a!", [[13, 20]]),
        ("_ = try step { } b: { } + a!", [[13, 24]]),
        ("_ = try plan(at: 1) + a!", [[13]]),
        ("_ = try bad(1) + a!", [[12, 15]]),
        // The first is for what the outer `try` reads: `a`.
        ("_ = try b((try bad()) + 1) + a!", [[], [19, 21]])
    ] as [(String, [[Int]])])
    func calledValue(code: String, ends: [[Int]]) throws {
        #expect(try Self.ends("extension A { func f() {\n" + code + "\n} }") == [ends])
    }

    @Test("a function's name is told by a local one, one of the type around the call or no type there", arguments: [
        ("func f() {\n_ = try step(1) + a!\n}", [13, 16]),
        ("func f() {\n_ = try b.step(1) + a!\n}", [15]),
        ("struct A { func step(_ a: Int) { }; func f() {\n_ = try step(1) + a!\n} }", [13, 16]),
        ("struct A { func step(_ a: Int) { }; func f() {\n_ = try self.step(1) + a!\n} }", [18, 21]),
        ("struct A { func step(_ a: Int) { }; func f() {\n_ = try b.step(1) + a!\n} }", [15]),
        ("struct A { func step(_ a: Int) { }; var step: B { c }; func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("struct A { func step(_ a: Int) { }; struct B { func f() {\n_ = try step(1) + a!\n} } }", [13]),
        ("struct A { func f() { func step(_ a: Int) { }\n_ = try step(1) + a!\n} }", [13, 16]),
        ("struct A { func f() { func step(_ a: Int) { }\n_ = try self.step(1) + a!\n} }", [18]),
        ("func step(_ a: Int) { }; struct A { func f() {\n_ = try step(1) + a!\n} }", [13]),
        // One that doesn't take these arguments says nothing.
        ("struct A { func step() { }; func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("struct A { func step(at a: Int) { }; func f() {\n_ = try self.step(1) + a!\n} }", [18]),
        ("struct A { func step(_ a: Int, _ b: Int) { }; func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("struct A { func step(_ a: Int, b: Int = 1) { }; func f() {\n_ = try step(1) + a!\n} }", [13, 16]),
        ("struct A { func step(a: Int = 1, _ b: Int...) { }; func f() {\n_ = try step(1) + a!\n} }", [13, 16]),
        ("struct A { func step(_ a: Int..., b: Int) { }; func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("struct A { func step(run: () -> Int) { }; func f() {\n_ = try step { 1 } + a!\n} }", [13, 19]),
        // Nor does one that takes no closure, but one needed later is given it.
        ("struct A { func step(_ a: Int = 1) { }; func f() {\n_ = try step { 1 } + a!\n} }", [13]),
        ("struct A { func step(_ a: (Int)? = 1, _ b: [Int] = []) { }; func f() {\n_ = try step { 1 } + a!\n} }", [13]),
        ("struct A { func step(_ a: Int = 1, _ b: B = c) { }; func f() {\n_ = try step { 1 } + a!\n} }", [13, 19]),
        ("struct A { func step(_ a: B = c, _ b: () -> Int) { }; func f() {\n_ = try step { 1 } + a!\n} }", [13, 19]),
        ("struct A { func plan(_ a: B = c, b: C) { }; func f() {\n_ = try plan { 1 } b: { 2 } + a!\n} }", [13, 28]),
        ("struct A { func f() { func step() { }\n_ = try step(1) + a!\n} }", [13]),
        // Nor one of the type for a call in one of its values, or the other way round.
        ("struct A { static func step(_ a: Int) { }; func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("class A { func step(_ a: Int) { }; class func f() {\n_ = try step(1) + a!\n} }", [13]),
        ("class A { class func step(_ a: Int) { }; static func f() {\n_ = try step(1) + a!\n} }", [13, 16])
    ] as [(String, [Int])])
    func knownFunction(text: String, ends: [Int]) throws {
        #expect(try Self.ends(text) == [[ends]])
    }
}
