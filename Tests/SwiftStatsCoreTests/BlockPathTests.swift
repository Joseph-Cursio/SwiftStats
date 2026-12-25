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
        let markers = CrashMarkerPositions.markers(of: file, module: "Lib", getters: [])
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

    /// Which of the markers at `column` of line 1, on a path of one level
    /// from the block at column 1 to the statement at 10, after `exits` and
    /// the `break`s of a `repeat` at `repeating`, are unsure in code whose
    /// `regions` are these columns and counts.
    private static func isUnsure(
        _ column: Int,
        isOtherSide: Bool,
        exits: [BlockPath.Exit],
        repeating: [SourcePosition],
        in regions: [(columns: Range<Int>, count: Int64)]
    ) -> Bool {
        let level = BlockPath.Level(
            block: SourcePosition(line: 1, column: 1),
            exits: exits,
            statement: SourcePosition(line: 1, column: 10)
        )
        let marker = CrashMarkerPositions.Marker(
            rule: "forceUnwrap",
            line: 1,
            position: SourcePosition(line: 1, column: column),
            basis: .region,
            own: [],
            path: BlockPath(
                levels: [level],
                isOtherSide: isOtherSide,
                repeating: repeating
            ),
            value: nil
        )
        let entries = regions.map { region in
            CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(region.columns, region.count))
        }
        let line = CoverageLineIterator.Line(line: 1, executionCount: 1, partlyRun: true)
        return CoverageMarkerLines.lines(of: [marker], regions: CoverageFileRegions(entries), lines: [line])
            .contains { $0.unsure == 1 }
    }

    /// Whether a marker at `column` is unsure with nothing leaving the block
    /// before it.
    private static func isUnsure(
        _ column: Int,
        isOtherSide: Bool,
        in regions: [(columns: Range<Int>, count: Int64)]
    ) -> Bool {
        isUnsure(column, isOtherSide: isOtherSide, exits: [], repeating: [], in: regions)
    }

    @Test("each block is listed out to the first with a counter of its own", arguments: [
        ("a; b!", [[0, 4]]),
        ("a { b; c! }", [[3, 8]]),
        ("if a { b; c! }", [[6, 11]]),
        ("switch a { case 1: b; c! }", [[20, 23]]),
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
        ("a; try b(); if c { return; return }; d!", [[4, 13], [20, 28, 38]]),
        ("switch a { case 1: try b(); c!\ndefault: d }", [[20, 29]]),
        ("a: do { if b { break a }; c! }", [[16, 27]]),
        ("while a { if b { continue }; c! }", [[18, 30]]),
        // What leaves something in the statement, or comes after it, doesn't.
        ("while a { break }; b!", []),
        ("a: for b in c { while d { continue a } }; e!", []),
        ("switch a { default: break }; b!", []),
        ("if a { b! }; return", []),
        ("b!; return", []),
        ("try? a(); b!", []),
        ("a { return }; b!", []),
        ("func a() { return }; b!", [])
    ] as [(String, [[Int]])])
    func exits(code: String, exits: [[Int]]) throws {
        #expect(try Self.marker(code).path.levels.first?.exits.map { exit in
            (exit.places + [exit.next]).map(\.column)
        } == exits)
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
        ("repeat { break } while a; if b { c! }", [])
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
        let levels = CrashMarkerPositions.markers(of: file, module: "Lib", getters: []).map(\.path.levels.count)

        #expect(levels == [1, 0])
    }

    @Test("a marker is unsure when its statement's count isn't its block's, unless it ran beside the wrong count")
    func unsure() {
        let wrong = [(1..<40, Int64(3)), (9..<40, 0)]
        #expect(Self.isUnsure(12, isOtherSide: false, in: wrong))
        #expect(Self.isUnsure(12, isOtherSide: true, in: wrong))

        // An other side's count is worked out from the wrong one.
        let less = [(1..<40, Int64(3)), (9..<40, 1), (20..<30, 0)]
        #expect(Self.isUnsure(12, isOtherSide: false, in: less) == false)
        #expect(Self.isUnsure(22, isOtherSide: true, in: less))
        let below = [(1..<40, Int64(3)), (9..<40, 0), (20..<30, Int64.max)]
        #expect(Self.isUnsure(22, isOtherSide: true, in: below))

        let right = [(1..<40, Int64(3)), (20..<30, 0)]
        #expect(Self.isUnsure(22, isOtherSide: true, in: right) == false)
        #expect(Self.isUnsure(22, isOtherSide: false, in: right) == false)
    }

    @Test("after something that can leave the block, a statement may have run less often by as much as that ran")
    func unsureAfterExits() {
        // Whether a marker in the statement at column 10 is unsure when a
        // `return` at 3 ran `left` times, of the 3 that the block began,
        // and the code from 6 on and from the statement on ran so often.
        func isUnsure(left: Int64, next: Int64, last: Int64) -> Bool {
            let exit = BlockPath.Exit(
                places: [SourcePosition(line: 1, column: 3)],
                isCatching: false,
                next: SourcePosition(line: 1, column: 6)
            )
            return Self.isUnsure(
                12,
                isOtherSide: false,
                exits: [exit],
                repeating: [],
                in: [(1..<40, 3), (3..<5, left), (6..<40, next), (9..<40, last)]
            )
        }

        #expect(isUnsure(left: 3, next: 0, last: 0) == false)
        #expect(isUnsure(left: 0, next: 0, last: 0))
        #expect(isUnsure(left: 2, next: 0, last: 0))
        #expect(isUnsure(left: 2, next: 1, last: 0))
        #expect(isUnsure(left: Int64.max, next: 0, last: 0) == false)
    }

    @Test("what a do adds to the count for an error it caught needn't be there after a later exit")
    func afterCaughtError() {
        // A block that began once with a `do` that caught an error at 3, the
        // code from 6 on counted twice, a `switch` there that returned at 7,
        // and nothing from 9 on.
        func isUnsure(isCatching: Bool) -> Bool {
            let place = { SourcePosition(line: 1, column: $0) }
            let exits = [
                BlockPath.Exit(places: [place(3)], isCatching: isCatching, next: place(6)),
                BlockPath.Exit(places: [place(7)], isCatching: false, next: place(10))
            ]
            return Self.isUnsure(
                12,
                isOtherSide: false,
                exits: exits,
                repeating: [],
                in: [(1..<40, 1), (6..<40, 2), (7..<8, 1), (9..<40, 0)]
            )
        }

        #expect(isUnsure(isCatching: true) == false)
        #expect(isUnsure(isCatching: false))
    }

    @Test("after a repeat a break of which ran, a marker that ran did and one that didn't may have")
    func unsureAfterRepeat() {
        // Whether a marker at 12 is unsure when a `break` at 3 ran `ended`
        // times and it, and the block, `count` times.
        func isUnsure(ended: Int64, count: Int64) -> Bool {
            Self.isUnsure(
                12,
                isOtherSide: false,
                exits: [],
                repeating: [SourcePosition(line: 1, column: 3)],
                in: [(1..<40, count), (3..<5, ended)]
            )
        }

        #expect(isUnsure(ended: 1, count: 0))
        #expect(isUnsure(ended: 0, count: 0) == false)
        #expect(isUnsure(ended: 1, count: 1) == false)
        // A count worked out as below 0.
        #expect(isUnsure(ended: 1, count: Int64.max))
        #expect(isUnsure(ended: 0, count: Int64.max) == false)
    }

    @Test("a block no region holds shows nothing")
    func uncountedBlock() {
        #expect(Self.isUnsure(12, isOtherSide: false, in: [(9..<40, 0)]) == false)
    }
}
