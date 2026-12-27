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
    /// The bases of the crash markers in `code`, a function's body, in a
    /// package where the getter of a property called `bad` can throw.
    static func bases(_ code: String) throws -> [MarkerBasis] {
        let text = "func f() {\n" + code + "\n}"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        return CrashMarkerPositions.markers(of: file, module: "Lib", getters: ["bad": []]).map(\.basis)
    }

    /// Whether a marker on `basis` ran in code whose `regions` are these
    /// columns of line 1, all of which ran.
    private static func ran(_ basis: MarkerBasis, in regions: [Range<Int>]) -> Bool {
        let marker = CrashMarkerPositions.Marker(
            rule: "forceUnwrap",
            line: 1,
            position: SourcePosition(line: 1, column: 12),
            basis: basis,
            own: [],
            path: .unknown,
            value: nil,
            isInClosure: false
        )
        let entries = regions.map { columns in
            CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(columns, 1))
        }
        let line = CoverageLineIterator.Line(line: 1, executionCount: 1, partlyRun: true)
        return CoverageMarkerLines.lines(of: [marker], regions: CoverageFileRegions(entries), lines: [line])
            .contains { $0.unsure == 0 }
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
        "defer { if a! { b } else if c { d } }",
        "if a { b } else if c! { d }",
        "defer { a.forEach { if b { c! } } }",
        "defer { func g() { if b { c! } } }",
        "defer { do { a!; throw b } catch { } }",
        "a?.b == c!",
        "a?.b >= c!",
        "a += b!",
        "if case a! = b { }",
        "if case (a!) = b { }",
        "if case a(b!) = c { }",
        "if case .a(let b) = c! { }",
        "while case a!...b! = c { }",
        "for case .a(let b) in c! { }",
        "repeat { if a { break } } while b!",
        "_ = try! a.bad + b!",
        "_ = try! a + 1 + (try b.bad); c!"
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
        "for case a! in b { }",
        "for case .a(b!) in c { }",
        "if case .a(b!) = c { }",
        "if case let .a(b!, c) = d { }",
        "if case A.b(c!) = d { }",
        "if case (a, b!) = c { }",
        "if case a!? = b { }",
        "guard case .a(b!) = c else { return }",
        "while case .a(b!) = c { }",
        "repeat { if a { return } } while b!",
        "repeat { try a() } while b!",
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
        "defer { if a { b } else if c! { d } }",
        "defer { do { if a { b } else if c! { d } } }",
        "defer { for a in b { c! } }",
        "defer { a ? b! : 0 }",
        "defer { a ? 0 : b! }",
        "defer { do { throw a; b! } catch { } }",
        "defer { do { do { throw a } catch { }; b! } }",
        "defer { do { try a(); b! } catch { } }",
        "defer { do { if a { b! } } }",
        "defer { do { do { throw a } catch { throw b }; c! } catch { } }",
        "defer { do { } catch { a! } }",
        "defer { a: do { if b { break a }; c! } }"
    ])
    func part(_ code: String) throws {
        #expect(try Self.bases(code) == [.part])
    }

    @Test("a marker after a getter that can throw isn't: the compiler counts it anyway", arguments: [
        "let a = try await b.value; d!",
        "let a = try await Task { try c() }.value; d!",
        "try await b.value!",
        "for try await a in b { }; d!",
        "async let a = b(); let c = try? await d(a, e!)",
        "async let (a, b) = c(); if let d = try? await e(b, f!) { }",
        "async let a = b(); return try await d(a, e!)",
        "async let a = b(); if c { _ = try await d(a) }; e!",
        "let a = try b.bad; c!",
        "let a = try b(c.bad); d!",
        "return try a(b.bad, c!)",
        "return try a.bad + b!",
        "(try? a.bad + b!) ?? 1",
        "try? a(b.bad, c!)",
        "try? a((try b.bad + 1) + 2) + c!",
        "do { _ = try a.bad; c! } catch { }",
        "do { _ = try a.bad } catch is A { }; c!",
        "do { _ = try a.bad } catch let b where b.c { }; d!",
        "do { } catch { _ = try a.bad }; c!",
        "if try a.bad { return }; c!",
        "if a { _ = try b.bad }; d!",
        "guard try a.bad else { return }; c!",
        "if a { } else { _ = try b.bad; d! }",
        "_ = try a.bad; defer { b! }"
    ])
    func uncountedError(_ code: String) throws {
        #expect(try Self.bases(code) == [.part])
    }

    @Test("one after anything else read under a try is unless a region shows that a call there threw", arguments: [
        ("let a = try b.c; d!", [[9, 16]]),
        ("let a = try await b; d!", [[9, 20]]),
        ("return try b.c + d!", [[8, 20]]),
        ("return try await b + c!", [[8, 24]]),
        ("_ = try b.c + d!", [[5, 17]]),
        ("_ = try a.b + c(d!)", [[5, 20, 20]]),
        ("let a = try b(c.d); e!", [[9, 19, 19]]),
        ("let a = try b[c]; d!", [[9, 17, 17]]),
        ("let a = try b(try? c.d, try e.f()); g!", [[25, 34, 34]]),
        ("try a(b!, c.bad)", [[1, 17, 17]]),
        ("let a = try b(c); let d = try e.f; g!", [[27, 34], [9, 17, 17]]),
        ("let a = try? b(c!) + 1", [[9, 19, 23]]),
        ("let a = try? b(c!).d", [[9, 19, 21]]),
        ("try? a.b + c!", [[1, 14]]),
        ("let a = try? b(c!)", []),
        ("(try? a(b!)) ?? 0", []),
        ("if let a = try? b(c.d!) { }", []),
        ("try? a(b, c: d(e!))", []),
        ("try? 1 + a[b!]", []),
        ("try? await a(b!)", []),
        ("return try a(b.c, d!)", []),
        ("throw try a(b.c, d!)", [])
    ] as [(String, [[Int]])])
    func reads(code: String, tries: [[Int]]) throws {
        let bases = try Self.bases(code).map { basis -> [[Int]] in
            guard case .afterReads(let causes) = basis else {
                return basis == .region ? [] : [[]]
            }
            return causes.map { cause in
                guard case let .read(start, calls, end) = cause else {
                    return []
                }
                return ([start] + calls + [end]).map(\.column)
            }
        }
        #expect(bases == [tries])
    }

    @Test("a call threw when a region starts where it ends, or could have when one around the try ends there")
    func threw() {
        let place = { SourcePosition(line: 1, column: $0) }
        let basis = MarkerBasis.afterReads([.read(start: place(4), calls: [place(8)], end: place(10))])

        #expect(Self.ran(basis, in: [1..<40]) == false)
        #expect(Self.ran(basis, in: [1..<40, 9..<30]) == false)
        #expect(Self.ran(basis, in: [1..<40, 8..<30]))
        #expect(Self.ran(basis, in: [1..<40, 10..<30]))
        #expect(Self.ran(basis, in: [1..<40, 4..<8]))
        #expect(Self.ran(basis, in: [1..<40, 5..<8]) == false)
        #expect(Self.ran(basis, in: [1..<40, 4..<10]) == false)
        // Each `try` must be shown to throw otherwise.
        let two = MarkerBasis.afterReads([
            .read(start: place(4), calls: [place(8)], end: place(9)),
            .read(start: place(4), calls: [place(9)], end: place(9))
        ])
        #expect(Self.ran(two, in: [1..<40, 8..<30]) == false)
        #expect(Self.ran(two, in: [1..<40, 8..<30, 9..<30]))
    }

    @Test("one after a call that can throw is, as is one that no error skipped", arguments: [
        "let a = try b(); c!",
        "let a = try #require(b.c); d!",
        "let a = try? b.bad; d!",
        "(try? a.bad) ?? b!",
        "let a = try? b(try c.bad); d!",
        "let a = b!; try c.bad",
        "_ = try? a.c + (try b.bad); d!",
        "_ = try? a() ?? try b.bad; c!",
        "do { _ = try a.bad } catch { }; c!",
        "do { _ = try a.bad } catch let b { }; c!",
        "do { _ = try a.bad } catch is A { } catch { b() }; c!",
        "do { _ = try a.bad } catch { while b { break } }; c!",
        "while a { do { _ = try b.bad } catch { break } }; c!",
        "do { _ = try a.bad } catch { c! }",
        "do { _ = try a.bad } catch { }; if b { c! }",
        "if a { return }; do { _ = try b.bad } catch { }; c!",
        "for await a in b { }; c!",
        "for try await a in b { c! }",
        "_ = try a.bad; if c { d! }",
        "_ = try a.bad; for c in d { e! }",
        "_ = try a.bad; while c { d! }",
        "_ = try a.bad; repeat { d! } while c",
        "_ = try a.bad; switch c { case 1: d!\ndefault: break }",
        "_ = try a.bad; c { d! }",
        "if a { _ = try b.bad } else { d! }",
        "let a = { try b.bad }; d!",
        "func a() throws { _ = try b.bad }; d!",
        "var a: Int { get throws { try b.bad } }; d!",
        "struct A { func b() throws { _ = try c.bad } }; e!"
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
