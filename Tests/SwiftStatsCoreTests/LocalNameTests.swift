//
//  LocalNameTests.swift
//  SwiftStatsCoreTests
//
//  When a bare name is a property whose getter can throw, and when something
//  local hides it (PRD §7.8, issue 65).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Telling what a bare name read under a `try` is.
@Suite("Local names")
struct LocalNameTests {
    /// What may have skipped the last marker in `code`, a file, unless a
    /// region shows it. A property called `bad` has a getter that can throw.
    private static func causes(_ code: String) throws -> [UncountedErrors.Cause] {
        let file = try #require(SourceDecoding.parsedFile(Data(code.utf8), path: "Sources/Lib/Lib.swift"))
        let markers = CrashMarkerPositions.markers(of: file, module: "Lib", getters: ["bad": []])
        guard case .afterReads(let causes) = try #require(markers.last).basis else {
            return []
        }
        return causes
    }

    /// The columns where a region would show that the getters read by bare
    /// name before the last marker in `code` threw; none when none is taken
    /// to throw.
    private static func reads(_ code: String) throws -> [Int] {
        try causes(code).compactMap { cause in
            var error = cause
            while true {
                switch error {
                case .caught(let inner, _), .through(let inner, _):
                    error = inner

                case .getter(let ends):
                    return ends.first?.column

                default:
                    return nil
                }
            }
        }
    }

    @Test("a bare name is the property, whatever is called beside it, unless something hides it", arguments: [
        ("func f() { let a = try b(bad); c! }", [29]),
        ("func f() { let a = try b(`bad`); c! }", [31]),
        ("func f() { let a = try b(bad.d + bad); c! }", [29, 37]),
        ("func f() { do { _ = try b(bad) } catch { }; if a { return }; c! }", [30]),
        ("func f() { let bad = try b(bad); c! }", [31]),
        ("func f() { if let bad = try b(bad) { c! } }", []),
        ("func f() { if let bad { }; let a = try b(bad); c! }", [45]),
        ("func f() { if let bad { } else { let a = try b(bad); c! } }", [51]),
        ("func f() { guard let bad else { let a = try b(bad); c! } }", [50]),
        ("func f() { for bad in try b(bad) { }; c! }", [32]),
        ("func f() { do { let bad = 1 }; let a = try b(bad); c! }", [49]),
        ("func f() { let a = try b(bad); c!; let bad = 1 }", [29]),
        ("func f() { { bad in 1 }; let a = try b(bad); c! }", [43]),
        ("func f(bad a: Int) { let a = try b(bad); c! }", [39]),
        ("func f() { var bad: Int { get throws { 1 } }; let a = try b(bad); c! }", [64]),
        ("let bad = 1\nfunc f() { let a = try b(bad); c! }", [29]),
        ("func f() { let bad = 1; struct A { func g() { let a = try b(bad); c! } } }", [64]),
        // One whose value is called at once, and a member of that kind.
        ("func f() { let a = try bad(); c! }", [27]),
        ("func f() { let a = try b(bad()); c! }", [29]),
        ("func f() { let a = try d.bad(); c! }", [29]),
        ("func f() { let a = try b(self.bad()); c! }", [34])
    ] as [(String, [Int])])
    func property(code: String, columns: [Int]) throws {
        #expect(try Self.reads(code) == columns)
    }

    @Test("a variable, a parameter, a pattern's binding and a capture hide it", arguments: [
        "func f() { let bad = 1; let a = try b(bad); c! }",
        "func f() { let `bad` = 1; let a = try b(bad); c! }",
        "func f() { let (a, bad) = d; let a = try b(bad); c! }",
        "func f() { let bad = 1, a = try b(bad); c! }",
        "func f() { let bad = 1; do { let a = try b(bad); c! } }",
        "func f() { let bad = 1; func g() { let a = try b(bad); c! } }",
        "func f(bad: Int) { let a = try b(bad); c! }",
        "func f(a bad: Int) { let a = try b(bad); c! }",
        "struct A { init(bad: Int) { let a = try b(bad); c! } }",
        "struct A { subscript(bad: Int) -> Int { let a = try b(bad); return c! } }",
        "struct A { var a: Int { get { 1 } set(bad) { let a = try b(bad); c! } } }",
        "func f() { { bad in let a = try b(bad); c! } }",
        "func f() { { (bad: Int) in let a = try b(bad); c! } }",
        "func f() { { [bad] in let a = try b(bad); c! } }",
        "func f() { { [bad = 1] in let a = try b(bad); c! } }",
        "func f() { if let bad { let a = try b(bad); c! } }",
        "func f() { if let bad, let a = try b(bad) { c! } }",
        "func f() { while let bad = d { let a = try b(bad); c! } }",
        "func f() { guard let bad else { return }; let a = try b(bad); c! }",
        "func f() { guard case .d(let bad) = e else { return }; let a = try b(bad); c! }",
        "func f() { for bad in d { let a = try b(bad); c! } }",
        "func f() { for case let (e, bad) in d { let a = try b(bad); c! } }",
        "func f() { switch d { case let .e(bad): let a = try b(bad); c!\ndefault: break } }",
        "func f() { do { } catch let bad { let a = try b(bad); c! } }",
        "let bad = 1\nlet a = try b(bad); c!",
        "func f(bad: () -> Int) { let a = try b(bad()); c! }",
        "func f() { #if A\nlet bad = 1\n#else\nlet bad = 2\n#endif\nlet a = try b(bad); c! }"
    ])
    func hidden(_ code: String) throws {
        #expect(try Self.reads(code).isEmpty)
    }

    @Test("one that not every branch of an #if declares may be the property", arguments: [
        "func f() {\n#if A\nlet bad = 1\n#endif\nlet a = try b(bad); c! }",
        "func f() {\n#if A\nlet bad = 1\n#else\nlet e = 2\n#endif\nlet a = try b(bad); c! }"
    ])
    func conditional(_ code: String) throws {
        #expect(try Self.reads(code) == [18])
    }

    @Test("a region where the call ends shows that the name is a function's")
    func called() throws {
        let cause = try #require(try Self.causes("func f() { let a = try d.bad(1); c! }").first)
        let regions = { (columns: [Range<Int>]) in
            CoverageFileRegions(columns.map { range in
                CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(range, 1))
            })
        }
        let place = SourcePosition(line: 1, column: 35)

        #expect(regions([1..<40, 32..<40]).rulesOut(cause, at: place))
        #expect(regions([1..<40, 34..<40]).rulesOut(cause, at: place) == false)
    }

    @Test("a local variable alone can't be what threw, but an async let that is awaited is")
    func locals() throws {
        #expect(try MarkerBasisTests.bases("let a = 1; let b = try c(a, d()!)") == [.region])
        #expect(try MarkerBasisTests.bases("let b = try c(a, d()!)") != [.region])
        #expect(try MarkerBasisTests.bases("async let a = 1; let b = try await c(a, d()!)") == [.part])
        #expect(try MarkerBasisTests.bases("async let a = 1; let a = 2; let b = try await c(a, d()!)") == [.region])
        #expect(try MarkerBasisTests.bases("do { } catch { let a = try b(error, c()!) }") == [.region])
        #expect(try MarkerBasisTests.bases("let a = try b(\\.bad, c()!)") == [.region])
    }

    @Test("a region where the name ends shows that the getter was counted")
    func counted() throws {
        let cause = try #require(try Self.causes("func f() { let a = try b(bad); c! }").first)
        let place = SourcePosition(line: 1, column: 35)
        let regions = { (columns: [Range<Int>]) in
            CoverageFileRegions(columns.map { range in
                CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(range, 1))
            })
        }

        #expect(regions([1..<40, 29..<40]).rulesOut(cause, at: place))
        #expect(regions([1..<40, 30..<40]).rulesOut(cause, at: place) == false)
        // One that ends there says nothing: no region starts after it.
        #expect(regions([1..<40, 20..<29]).rulesOut(cause, at: place) == false)
    }
}
