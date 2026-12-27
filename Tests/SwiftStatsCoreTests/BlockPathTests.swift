import Foundation
@testable import SwiftStatsCore
import Testing

/// The blocks around a crash marker whose statements must all run, by which
/// a result builder's wrong counts show (issue 65).
@Suite("Block paths")
struct BlockPathTests {
    /// The one crash marker in `code`, a function's body on line 2.
    private static func marker(_ code: String) throws -> CrashMarkerPositions.Marker {
        let text = "func f() {\n" + code + "\n}"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        let markers = CrashMarkerPositions.markers(of: file, module: "Lib", getters: [:])
        return try #require(markers.count == 1 ? markers.first : nil)
    }

    /// The path of the one crash marker in `code`, a function's body on line
    /// 2: each level as its block's and its statement's column, the
    /// function's own block (on line 1) as 0; and whether it is in an other
    /// side.
    private static func path(_ code: String) throws -> (levels: [[Int]], isOtherSide: Bool) {
        let path = try marker(code).path
        let levels = path.levels.map { level in
            [level.block, level.statement].map { $0.line == 1 ? 0 : $0.column }
        }
        return (levels, path.isOtherSide)
    }

    @Test("each block is listed out to the first with a counter of its own", arguments: [
        ("a; b!", [[0, 4]]),
        ("a { b; c! }", [[3, 8]]),
        ("if a { b; c! }", [[6, 11]]),
        ("switch a { case 1: b; c! }", [[12, 23]]),
        ("for a in b { c! }", [[12, 14]]),
        ("do { a! }", [[4, 6], [0, 1]]),
        ("if a { } else if b { c! }", [[20, 22]]),
        ("a; b ? c! : d", [])
    ] as [(String, [[Int]])])
    func levels(code: String, levels: [[Int]]) throws {
        let path = try Self.path(code)

        #expect(path.levels == levels)
        #expect(path.isOtherSide == false)
    }

    @Test("an else and the second side of a ?: are other sides", arguments: [
        ("if a { b } else { c; d! }", [[17, 22], [0, 1]]),
        ("if a { } else if b! { }", [[0, 1]]),
        ("a; b ? c : d!", [[0, 4]])
    ] as [(String, [[Int]])])
    func otherSides(code: String, levels: [[Int]]) throws {
        let path = try Self.path(code)

        #expect(path.levels == levels)
        #expect(path.isOtherSide)
    }

    @Test("each earlier statement that can leave the block is listed with where the next one starts", arguments: [
        ("if a { return }; b!", [[8, 18]]),
        ("if a { throw b }; c!", [[8, 19]]),
        ("guard a else { b() }; c!", [[14, 23]]),
        ("try a(); b; c!", [[1, 10]]),
        ("a; try b(); if c { return; return }; d!", [[4, 13], [20, 38]]),
        ("guard a else { b(); return }; c!", [[14, 31]]),
        ("for a in b { guard c else { break } }; d!", []),
        ("for a in b { guard c else { if d { return }; continue } }; e!", [[36, 60]]),
        ("for a in b { guard c else { d { break }; return } }; e!", [[27, 54]]),
        ("switch a { case 1: if b { fallthrough }; c!\ndefault: d }", [[27, 42]]),
        ("switch a { case 1: guard b else { fallthrough }; c!\ndefault: d }", [[33, 50]]),
        ("switch a { case 1: guard b else { fallthrough }\ndefault: d }; c!", []),
        ("try a(try b()) + (try c()); d!", [[1, 29]]),
        ("try a(); return try b(); c!", [[1, 10], [10, 26]]),
        ("do { try b(); return; try c() }; d!", [[6, 15, 34]]),
        ("if a { return }; let b = c!", [[8, 26]]),
        ("if a { return }; let b: C, d = { }; e!", [[8, 18]]),
        ("if a { return }; async let b = c; d!", [[8, 18]]),
        ("switch a { case 1: try b(); c!\ndefault: d }", [[20, 29]]),
        // A `case`'s region starts at the `case`.
        ("switch a { case 1: throw b\ndefault: c }; d!", [[12, 15]]),
        ("switch a { case 1: b; throw c\ndefault: d }; e!", [[23, 15]]),
        ("a: do { if b { break a }; c! }", [[16, 27]]),
        ("while a { if b { continue }; c! }", [[18, 30]]),
        // What leaves something in the statement, or comes after it, doesn't.
        ("while a { break }; b!", []),
        ("a: for b in c { while d { continue a } }; e!", []),
        ("switch a { default: break }; b!", []),
        ("if a { b! }; return", []),
        ("b!; return", []),
        ("try? a(); b!", []),
        ("try? a() + (try b()); c!", []),
        ("try? a(try b()); c!", []),
        ("async let a = try b(); c!", []),
        ("a { return }; b!", []),
        ("func a() { return }; b!", [])
    ] as [(String, [[Int]])])
    func exits(code: String, exits: [[Int]]) throws {
        #expect(try Self.marker(code).path.levels.first?.exits.map { exit in
            (exit.places.map(\.start) + [exit.next]).map(\.column)
        } == exits)
    }

    @Test("where the code under a try ends isn't shown when a macro there may hide what threw", arguments: [
        ("try a(b); c!", 9),
        ("try #require(b); c!", nil),
        ("try a(#b); c!", nil),
        ("try a(b { #c }); d!", 16)
    ] as [(String, Int?)])
    func hiddenEnd(code: String, end: Int?) throws {
        let places = try Self.marker(code).path.levels.first?.exits.flatMap(\.places) ?? []

        #expect(places == [
            .onError(
                start: SourcePosition(line: 2, column: 1),
                end: end.map { SourcePosition(line: 2, column: $0) }
            )
        ])
    }

    @Test("a repeat's own break and continue before the marker are listed, those of another loop aren't", arguments: [
        ("repeat { if a { break } } while b; c!", [17]),
        ("repeat { if a { continue } } while b; c!", [17]),
        ("if a { repeat { break } while b }; c!", [17]),
        ("a: repeat { while b { break a } } while c; d!", [23]),
        ("repeat { repeat { break } while a } while b!", [19]),
        ("while a! { repeat { break } while b }", [21]),
        ("if a { b } else { c! }; repeat { break } while d", []),
        ("repeat { if a { break } } while b!", []),
        ("repeat { while a { break } } while b; c!", []),
        ("repeat { a { while b { break } } } while c; d!", []),
        ("repeat { break } while a; if b { c! }", []),
        ("switch a { case 1: repeat { break } while b; fallthrough\ndefault: c! }", [29]),
        ("switch a { case 1: repeat { break } while b; fallthrough\ncase 2: fallthrough\ndefault: c! }", [29]),
        ("switch a { case 1: repeat { break } while b\ndefault: c! }", []),
        ("switch a { case 1: repeat { break } while b; fallthrough\ncase 2: d\ndefault: c! }", []),
        ("switch a { case 1: repeat { break } while b; switch c { case 1: fallthrough\ndefault: d }\ndefault: e! }", [])
    ] as [(String, [Int])])
    func repeating(code: String, columns: [Int]) throws {
        #expect(try Self.marker(code).path.repeating.map(\.column) == columns)
    }

    @Test("a block in a defer isn't counted by itself, so the ones around it are listed too")
    func deferred() throws {
        #expect(try Self.path("defer { if a { b! } }").levels == [[14, 16], [7, 9], [0, 1]])
        #expect(try Self.path("defer { a ? b! : c }").levels == [[7, 9], [0, 1]])
        #expect(try Self.path("defer { a { if b { c! } } }").levels == [[18, 20]])
    }

    @Test("each statement of top-level code and each member of a type is counted by itself")
    func outermost() throws {
        let text = "if a { b } else { c! }\nfunc f() { struct A { var b = c! } }"
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/main.swift"))
        let levels = CrashMarkerPositions.markers(of: file, module: "Lib", getters: [:]).map(\.path.levels.count)

        #expect(levels == [1, 0])
    }

    @Test("a function or closure is no result builder's when a statement in it says so", arguments: [
        ("a!", true),
        ("if a { b! } else { throw c }", true),
        ("switch a { case 1: b!\ndefault: try c() }", true),
        ("do { a! }; for b in c { d() }", true),
        ("a { return b }; c!", true),
        ("func a() { return }; struct B { var c: Int { return 1 } }; d!", true),
        ("#if DEBUG\nreturn\n#endif\na!", true),
        ("if a { return }; b!", false),
        ("a!; guard b else { throw c }", false),
        ("a!; while b { }", false),
        ("a!; repeat { } while b", false),
        ("defer { a! }", false),
        ("do { a! } catch { }", false),
        ("for a in b { if c { continue }; d! }", false),
        ("switch a { case 1: fallthrough\ndefault: b! }", false),
        ("a { b! }; return", true),
        ("a { b!; return }", false)
    ])
    func builder(code: String, isInBuilder: Bool) throws {
        #expect(try Self.marker(code).path.isInBuilder == isInBuilder)
    }

    @Test("the loop or do that tests a marker is found, but not for code with a counter of its own", arguments: [
        ("while a, b! { }", 1),
        ("while a ? b : c! { }", 1),
        ("d; for a in b where a > c! { }", 4),
        ("for case .a(b!) in c { }", 1),
        ("while a ? b! : c { }", nil),
        ("while a { b! }", nil),
        ("for a in b! { }", nil),
        ("while a.c({ b! }) { }", nil),
        ("repeat { } while a!", nil),
        ("a; do { b } catch let c where c == d! { }", 4),
        ("do { a } catch B.c(d!) { }", 1),
        ("do { a } catch { b! }", nil),
        ("do { a } catch where b ? c! : d { }", nil),
        ("do { a! } catch { }", nil)
    ] as [(String, Int?)])
    func tester(code: String, column: Int?) throws {
        #expect(try Self.marker(code).path.testedBy?.column == column)
    }
}
