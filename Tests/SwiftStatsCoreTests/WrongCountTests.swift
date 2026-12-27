//
//  WrongCountTests.swift
//  SwiftStatsCoreTests
//
//  Which crash markers are unsure because the compiler counts their code
//  wrong, by the counts of the blocks around them (PRD §7.8, issue 65).
//

@testable import SwiftStatsCore
import Testing

/// Telling a wrong count by the blocks around a marker.
@Suite("Wrong counts")
struct WrongCountTests {
    /// A path of one level from the block at column 1 of line 1 to the
    /// statement at 10, after `exits` and the `break`s of a `repeat` at
    /// `repeating`, for a marker tested by the loop or `do` at `testedBy`,
    /// in code that can be a result builder's when it `isInBuilder`.
    private static func path(
        isOtherSide: Bool,
        exits: [BlockPath.Exit],
        repeating: [SourcePosition],
        testedBy: SourcePosition?,
        isInBuilder: Bool = true
    ) -> BlockPath {
        let level = BlockPath.Level(
            block: SourcePosition(line: 1, column: 1),
            exits: exits,
            statement: SourcePosition(line: 1, column: 10)
        )
        return BlockPath(
            levels: [level],
            isOtherSide: isOtherSide,
            repeating: repeating,
            testedBy: testedBy,
            isInBuilder: isInBuilder
        )
    }

    /// Whether a marker at `column` of line 1, on `path`, is unsure in code
    /// whose `regions` are these columns and counts.
    private static func isUnsure(
        _ column: Int,
        on path: BlockPath,
        in regions: [(columns: Range<Int>, count: Int64)]
    ) -> Bool {
        let marker = CrashMarkerPositions.Marker(
            rule: "forceUnwrap",
            line: 1,
            position: SourcePosition(line: 1, column: column),
            basis: .region,
            own: [],
            path: path,
            value: nil,
            isInClosure: false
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
        isUnsure(column, on: path(isOtherSide: isOtherSide, exits: [], repeating: [], testedBy: nil), in: regions)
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

    @Test("only in a result builder is a statement's count wrong where it isn't its block's")
    func outsideBuilder() {
        let path = Self.path(isOtherSide: true, exits: [], repeating: [], testedBy: nil, isInBuilder: false)

        #expect(Self.isUnsure(12, on: path, in: [(1..<40, 3), (9..<40, 0)]) == false)
    }

    @Test("after something that can leave the block, a statement may have run less often by as much as that ran")
    func unsureAfterExits() {
        // Whether a marker in the statement at column 10 is unsure when a
        // `return` at 3 ran `left` times, of the 3 that the block began,
        // and the code from 6 on and from the statement on ran so often.
        func isUnsure(left: Int64, next: Int64, last: Int64) -> Bool {
            let exit = BlockPath.Exit(
                places: [.always(start: SourcePosition(line: 1, column: 3))],
                isCatching: false,
                next: SourcePosition(line: 1, column: 6)
            )
            return Self.isUnsure(
                12,
                on: Self.path(isOtherSide: false, exits: [exit], repeating: [], testedBy: nil),
                in: [(1..<40, 3), (3..<5, left), (6..<40, next), (9..<40, last)]
            )
        }

        #expect(isUnsure(left: 3, next: 0, last: 0) == false)
        #expect(isUnsure(left: 0, next: 0, last: 0))
        #expect(isUnsure(left: 2, next: 0, last: 0))
        #expect(isUnsure(left: 2, next: 1, last: 0))
        #expect(isUnsure(left: Int64.max, next: 0, last: 0) == false)
    }

    @Test("a try took off what threw before the region after it, and nothing left more often than it ran")
    func unsureAfterTry() {
        // Whether a marker at 12 is unsure when a `try` from 3 to 5, or for
        // `end` nil one that a macro hides, ran twice as the block did, the
        // code after it `rest` times and the next statement `next` times.
        func isUnsure(end: Int?, rest: Int64, next: Int64) -> Bool {
            let place = { SourcePosition(line: 1, column: $0) }
            let exit = BlockPath.Exit(
                places: [.onError(start: place(3), end: end.map(place))],
                isCatching: false,
                next: place(9)
            )
            return Self.isUnsure(
                12,
                on: Self.path(isOtherSide: false, exits: [exit], repeating: [], testedBy: nil),
                in: [(1..<40, 2), (2..<7, 2), (5..<7, rest), (9..<40, next)]
            )
        }

        #expect(isUnsure(end: 5, rest: 0, next: 0) == false)
        // None threw, or one of two did.
        #expect(isUnsure(end: 5, rest: 2, next: 0))
        #expect(isUnsure(end: 5, rest: 1, next: 0))
        // Where no region shows it, both may have.
        #expect(isUnsure(end: nil, rest: 2, next: 0) == false)
        #expect(isUnsure(end: 7, rest: 2, next: 0) == false)
        // The next one can't have run more often, whatever its count.
        #expect(isUnsure(end: 5, rest: 1, next: 2))
        #expect(isUnsure(end: 5, rest: 1, next: 3))
        #expect(isUnsure(end: nil, rest: 1, next: 3))
        #expect(isUnsure(end: nil, rest: 1, next: 2) == false)
    }

    @Test("beside a wrong count a marker ran, unless something was taken off that before it")
    func unsureAfterThrow() {
        // The block began once and its statement at 10 is counted twice; a
        // call in it threw before 11, if `threw`.
        func isUnsure(threw: Bool) -> Bool {
            Self.isUnsure(12, isOtherSide: false, in: [(1..<40, 1), (9..<40, 2), (11..<40, threw ? 1 : 2)])
        }

        #expect(isUnsure(threw: true))
        #expect(isUnsure(threw: false) == false)
    }

    @Test("what a do adds to the count for an error it caught needn't be there after a later exit")
    func afterCaughtError() {
        // A block that began once with a `do` that caught an error at 3, the
        // code from 6 on counted twice, a `switch` there that returned at 7,
        // and nothing from 9 on.
        func isUnsure(isCatching: Bool) -> Bool {
            let place = { SourcePosition(line: 1, column: $0) }
            let exits = [(3, isCatching, 6), (7, false, 10)].map { start, isCatching, next in
                BlockPath.Exit(
                    places: [.always(start: place(start))],
                    isCatching: isCatching,
                    next: place(next)
                )
            }
            return Self.isUnsure(
                12,
                on: Self.path(isOtherSide: false, exits: exits, repeating: [], testedBy: nil),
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
            let jump = SourcePosition(line: 1, column: 3)
            return Self.isUnsure(
                12,
                on: Self.path(isOtherSide: false, exits: [], repeating: [jump], testedBy: nil),
                in: [(1..<40, count), (3..<5, ended)]
            )
        }

        #expect(isUnsure(ended: 1, count: 0))
        #expect(isUnsure(ended: 0, count: 0) == false)
        #expect(isUnsure(ended: 1, count: 1) == false)
    }

    @Test("what each turn of a loop tests is counted by how often the loop began, so 0 there settles nothing")
    func unsureInLoop() {
        // Whether a marker at 12 that ran `count` times is unsure when the
        // loop at 1 that tests it began so often.
        func isUnsure(began: Int64, count: Int64) -> Bool {
            let loop = SourcePosition(line: 1, column: 1)
            return Self.isUnsure(
                12,
                on: Self.path(isOtherSide: false, exits: [], repeating: [], testedBy: loop),
                in: [(1..<40, began), (12..<20, count)]
            )
        }

        #expect(isUnsure(began: 1, count: 0))
        #expect(isUnsure(began: 0, count: 0) == false)
        #expect(isUnsure(began: 1, count: 1) == false)
    }

    @Test("a block no region holds shows nothing")
    func uncountedBlock() {
        #expect(Self.isUnsure(12, isOtherSide: false, in: [(9..<40, 0)]) == false)
    }

    // `if a { return }`, `return` in an inactive `#if`, `b!`: the region
    // around the skipped one says how often that second `return` "ran".
    @Test("nothing in an inactive #if runs or leaves", arguments: [CoverageRegion.skippedKind, CoverageRegion.codeKind])
    func skipped(kind: Int) {
        let place = { SourcePosition(line: 1, column: $0) }
        let exits = [(3, 6), (7, 10)].map { start, next in
            BlockPath.Exit(places: [.always(start: place(start))], isCatching: false, next: place(next))
        }
        let path = Self.path(isOtherSide: false, exits: exits, repeating: [place(7)], testedBy: nil)
        let regions = CoverageFileRegions([
            RegionFixture.region(1..<40, 5),
            RegionFixture.region(3..<4, 2),
            RegionFixture.region(6..<40, 3),
            RegionFixture.region(7..<9, 3, kind: kind)
        ].map { CoverageFileRegions.Entry(name: "$s3Lib", region: $0) })
        let isCode = kind == CoverageRegion.codeKind

        #expect(regions.ran(at: place(7)) == isCode)
        #expect(regions.isMiscounted(path) == isCode)
        #expect(regions.isShort(path) == isCode)
    }
}
