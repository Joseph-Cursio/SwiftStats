//
//  OwnCounterTests.swift
//  SwiftStatsCoreTests
//
//  Which crash markers lie in code with a counter of its own, which nothing
//  before that code can have skipped (PRD §7.8, issue 65), each as Swift
//  6.4.4's regions show it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Judging a marker by the code with a counter of its own that it is in.
@Suite("Own counter")
struct OwnCounterTests {
    /// How many of the last marker in `code`, a function's body in which the
    /// getter of a property called `bad` can throw, are `[unrun, unsure]`
    /// when all of it ran and the last `own` in it has a region of its own
    /// that ran `count` times.
    private static func judged(_ code: String, own: String?, count: Int64 = 1) throws -> [Int] {
        let text = "func f() { " + code + " }"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        let marker = try #require(CrashMarkerPositions.markers(of: file, module: "Lib", getters: ["bad": []]).last)
        var regions = [RegionFixture.region(10..<text.count + 1, 1)]
        if let own {
            let range = try #require(text.range(of: own, options: .backwards))
            let start = text.distance(from: text.startIndex, to: range.lowerBound) + 1
            regions.append(RegionFixture.region(start..<start + own.count, count))
        }
        let lines = CoverageMarkerLines.lines(
            of: [marker],
            regions: CoverageFileRegions(regions.map { CoverageFileRegions.Entry(name: "$s3Lib", region: $0) }),
            lines: [CoverageLineIterator.Line(line: 1, executionCount: 1, partlyRun: true)]
        )
        return lines.flatMap { [$0.unrun, $0.unsure] }
    }

    @Test("a marker in the first side of a ?:, an autoclosure or an async let's value is judged by it", arguments: [
        ("_ = try a.bad; b ? c! : d", "c!"),
        ("_ = try a.bad; b ? 1 + c! : d", "1 + c!"),
        ("_ = try a.bad; b ? c : d ? e! : f", "e!"),
        ("_ = try a.bad; b ?? c!", "c!"),
        ("_ = try a.bad; b ?? c + d!", "c + d!"),
        ("_ = try a.bad; b ?? c ?? d * e!", "d * e!"),
        ("_ = try a.bad; b ?? c as! D", "c as! D"),
        ("_ = try a.bad; b ?? (c + d!)", "(c + d!)"),
        ("_ = try a.bad; b ?? c(d!)", "c(d!)"),
        ("_ = try a.bad; b && c == d!", "c == d!"),
        ("_ = try a.bad; b || c && d!", "d!"),
        ("_ = try a.bad; b || c == d + e!", "c == d + e!"),
        ("_ = try a.bad; let b = c ? d : e ?? f!", "f!"),
        // The package may declare an operator with an autoclosure.
        ("_ = try a.bad; b <+> c + d!", "c + d!"),
        ("_ = try a.bad; assert(b!)", "b!"),
        ("_ = try a.bad; assert(b, c: d + e!)", "d + e!"),
        ("_ = try a.bad; async let b = c + d!", "c + d!"),
        ("try a.bad ? b() + 1 - d(2)! : 0", "b() + 1 - d(2)!"),
        ("try a.bad + (b ?? c()!)", "c()!"),
        ("for try await a in b { }; c ?? d!", "d!"),
        // The code around it can be skipped for other reasons.
        ("if a, b || c! { }", "c!"),
        ("a?.b = c ?? d!", "d!"),
        ("switch a { case b where c && d!: 1; default: 2 }", "d!")
    ])
    func own(code: String, own: String) throws {
        #expect(try Self.judged(code, own: own) == [0, 0])
        #expect(try Self.judged(code, own: own, count: 0) == [1, 0])
        // Where the compiler starts no region, as in a `defer`, or for an
        // operator without an autoclosure.
        #expect(try Self.judged(code, own: nil) == [0, 1])
    }

    @Test("what an error that a do caught adds to the count before that code doesn't matter to it", arguments: [
        "do { _ = try a.bad } catch { }; if b { return }; c ?? d!",
        "do { _ = try a.bad } catch { }; if b { return }; c ? d! : e"
    ])
    func caught(_ code: String) throws {
        #expect(try Self.judged(code, own: "d!") == [0, 0])
        #expect(try Self.judged(code, own: "d!", count: 0) == [1, 0])
    }

    @Test("one that an operator binding more loosely keeps out, or in a ?:'s second side, isn't", arguments: [
        ("_ = try a.bad; b ?? c == d!", "c"),
        ("_ = try a.bad; b || c <+> d!", "c"),
        ("_ = try a.bad; b && c ? d : e!", "c"),
        ("_ = try a.bad; b ? c : d!", "d!"),
        ("_ = try a.bad; b ? c : d + e!", "d + e!"),
        ("_ = try a.bad; b! ?? c", "c")
    ])
    func notOwn(code: String, own: String) throws {
        #expect(try Self.judged(code, own: own) == [0, 1])
    }

    @Test("an error in that code before the marker still makes it unsure", arguments: [
        ("try a ? b.bad + c! : 0", "b.bad + c!"),
        ("try a ?? (b.bad + c!)", "(b.bad + c!)"),
        ("a ?? (try b.bad) + c!", "(try b.bad) + c!"),
        ("try assert(a.bad + b!)", "a.bad + b!"),
        ("async let a = try b.bad + c!", "try b.bad + c!"),
        // Its `try` and `await` can be left out.
        ("async let a = b.bad + c!", "b.bad + c!"),
        ("async let a = b.value + c!", "b.value + c!"),
        ("async let a = bad + c!", "bad + c!")
    ])
    func inside(code: String, own: String) throws {
        #expect(try Self.judged(code, own: own) == [0, 1])
    }

    // No region starts after a call there.
    @Test("in a defer, a call or operator that could throw before the marker makes it unsure", arguments: [
        "let a = b(1); defer { _ = try? a.c(1) + d! }",
        "let a = b(1); defer { _ = try? a.c(1).e(d!) }",
        "defer { e((try? a.c(1) + d!) ?? 0) }",
        "defer { if let b = try? a.c(1) + d! { } }",
        "defer { _ = try? (try a.c(1)) + d! }",
        "defer { _ = try? a.c()! }",
        "defer { defer { _ = try? a.c(1) + d! } }",
        "let a = 1; defer { _ = try? a %%% a + d! }",
        "let a = 1; defer { _ = try? %%%a + d! }",
        "let a = 1; defer { _ = try? a%%% + d! }"
    ])
    func deferred(_ code: String) throws {
        #expect(try Self.judged(code, own: nil) == [0, 1])
    }

    @Test("it doesn't after the marker, under another try?, before the defer or in an autoclosure", arguments: [
        ("defer { let a = 1; _ = try? a + d! + c(1) }", nil),
        ("let a = 1, d = 2; defer { _ = try? a + d! %%% a }", nil),
        ("defer { _ = try? a.c(1); e(d!) }", nil),
        ("defer { _ = (try? a.c(1)) ?? 0 == d! }", nil),
        ("_ = try c(1); defer { d! }", nil),
        ("let d = 1; defer { e { _ = try? c(1) + d! } }", nil),
        ("let d = 1; defer { func e() { _ = try? c(1) + d! } }", nil),
        ("let d = 1; defer { _ = try? c(1) + (b() ?? d!) }", "d!")
    ] as [(String, String?)])
    func calmInDefer(code: String, own: String?) throws {
        #expect(try Self.judged(code, own: own) == [0, 0])
    }

    @Test("an error in the first side of a ?: can't have skipped its second", arguments: [
        "a ? (try b.bad) : d!",
        "let a = 1, d = 2; try a ? b.bad : d!",
        "let a = 1, b = 2, d = 3; try a ? 1 : b ? c.bad : d!"
    ])
    func otherSide(_ code: String) throws {
        #expect(try Self.judged(code, own: nil) == [0, 0])
        #expect(try Self.judged("_ = try a(b.bad == 1 ? 1 : d!)", own: nil) == [0, 1])
    }

    @Test("the compiler's wrong counts before that code don't matter to it")
    func miscounted() throws {
        let code = "repeat { if a { break } } while b; c && d!"
        #expect(try Self.judged(code, own: "d!", count: 0) == [1, 0])
    }
}
