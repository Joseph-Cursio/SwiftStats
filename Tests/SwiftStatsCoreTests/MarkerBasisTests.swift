//
//  MarkerBasisTests.swift
//  SwiftStatsCoreTests
//
//  Which crash markers the compiler counts with code that can run without
//  them (PRD §7.8, issue 65), each as Swift 6.4.4's regions show it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Telling what a marker's region says of it.
@Suite("Marker basis")
struct MarkerBasisTests {
    /// The bases of the crash markers in `code`, a function's body.
    private static func bases(_ code: String) throws -> [MarkerBasis] {
        let text = "func f() {\n" + code + "\n}"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        return CrashMarkerPositions.markers(of: file, module: "Lib").map(\.basis)
    }

    @Test("a marker is decided by its region where it runs whenever the region does", arguments: [
        "a!.b(c!)",
        "if a! > 0 { b! } else if c! > 0 { d! }",
        "guard a! else { return b! }",
        "while a! { b! }",
        "for a in b! { c! }",
        "switch a! { case 1: b!\ndefault: c! }",
        "do { try! a() } catch { b! }",
        "a ? b! : c!",
        "a ?? b!",
        "a?.b { c! }",
        "(a?.b)!",
        "a = b!",
        "a![b?.c ?? 1] = c!",
        "defer { a! }",
        "defer { a! ? 1 : 2 }",
        "defer { a.forEach { if b { c! } } }",
        "defer { func g() { if b { c! } } }",
        "a?.b == c!",
        "a?.b >= c!",
        "a += b!"
    ])
    func region(_ code: String) throws {
        let bases = try Self.bases(code)
        #expect(bases.isEmpty == false)
        #expect(bases.allSatisfy { $0 == .region }, "\(bases)")
    }

    @Test("a marker that code before it can skip, with no region of its own, isn't", arguments: [
        "if a, b! > 0 { }",
        "if let a, let b = c as! D? { }",
        "guard a, b! > 0 else { return }",
        "while let a, a < b! { }",
        "for a in b where a > c! { }",
        "do { } catch let a as A where a.b == c! { }",
        "do { } catch a! { }",
        "a?.b(c!)",
        "a?.b.c()[d!]",
        "a?.b!",
        "a?.b!.c",
        "a?.b = c!",
        "a?.b += c!",
        "a? &+= c!",
        "defer { if a { b! } }",
        "defer { for a in b { c! } }",
        "defer { a ? b! : 0 }",
        "defer { a ? 0 : b! }"
    ])
    func part(_ code: String) throws {
        #expect(try Self.bases(code) == [.part])
    }

    @Test("a marker after something that can throw with no call isn't: the compiler counts it anyway", arguments: [
        "let a = try b.c; d!",
        "let a = try await b; d!",
        "let a = try await b.value; d!",
        "let a = try await Task { try c() }.value; d!",
        "try await b.value!",
        "return try b.c + d!",
        "for try await a in b { }; d!",
        "do { _ = try a.b; c! } catch { }",
        "if try a.b { return }; c!",
        "if a { _ = try b.c }; d!",
        "guard try a.b else { return }; c!",
        "if a { } else { _ = try b.c; d! }"
    ])
    func uncountedError(_ code: String) throws {
        #expect(try Self.bases(code) == [.part])
    }

    @Test("one after a call that can throw is, as is one that no error skipped", arguments: [
        "let a = try b(); c!",
        "let a = try await b(c.d); e!",
        "let a = try await b(value); c!",
        "let a = try b(c.value); d!",
        "let a = try #require(b); c!",
        "let a = try b[c]; d!",
        "let a = try? b.c; d!",
        "let a = b!; try c.d",
        "do { _ = try a.b } catch { }; c!",
        "do { _ = try a.b } catch { c! }",
        "for await a in b { }; c!",
        "for try await a in b { c! }",
        "_ = try a.b; if c { d! }",
        "_ = try a.b; for c in d { e! }",
        "_ = try a.b; while c { d! }",
        "_ = try a.b; repeat { d! } while c",
        "_ = try a.b; switch c { case 1: d!\ndefault: break }",
        "_ = try a.b; c { d! }",
        "if a { _ = try b.c } else { d! }",
        "let a = { try b.c }; d!",
        "func a() throws { _ = try b.c }; d!",
        "var a: Int { get throws { try b.c } }; d!",
        "struct A { func b() throws { _ = try c.d } }; e!"
    ])
    func countedError(_ code: String) throws {
        #expect(try Self.bases(code) == [.region])
    }

    @Test("a marker in a case's label is decided by its own switch, wherever the label breaks")
    func label() throws {
        let code = """
            switch a {
            case b!: 1
            case 1 where c!,
                 d!: switch e { case f!: 2
                default: 3 }
            default: 4
            }
            """
        let outer = MarkerBasis.label(SourcePosition(line: 2, column: 1))

        #expect(try Self.bases(code) == [
            outer, outer, outer, .label(SourcePosition(line: 5, column: 10))
        ])
    }
}
