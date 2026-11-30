//
//  AnchorPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  P6.5's examples, each calling its check over all twelve layouts and
//  naming a few anchors worked out by hand: a statement whose name ends in
//  a two-byte scalar and a continuation starting with a three-byte
//  operator; a comment line before a statement with a block comment
//  between its operands, then a blank line. Then the two pinned edges the
//  property leaves out, as current behaviour: a point inside a scalar
//  (design B22) and a point on the LF of a CR LF (design B15).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// P6.5's examples and pinned edges.
extension AnchorPBT {
    /// The layout with no mark, LF breaks and no break at the end.
    static let plainLayout = AnchorLayout(byteOrderMark: false, ending: .lineFeed, trailingBreak: false)
    /// The layout with a mark, CR LF breaks and no break at the end.
    static let markedLayout = AnchorLayout(byteOrderMark: true, ending: .carriageReturnLineFeed, trailingBreak: false)

    /// `line`:`column`, as a position.
    static func at(_ line: Int, _ column: Int) -> SourcePosition {
        SourcePosition(line: line, column: column)
    }

    /// The anchors forward and back of `point` in `layout`, from `readings`,
    /// as `line:column` texts.
    static func shown(_ point: SourcePosition, in layout: AnchorLayout, of readings: [Reading]) -> [String] {
        let found = anchors(in: layout, of: readings)[point]
        return [text(of: found?.forward), text(of: found?.backward)]
    }

    @Test("""
        a point after a name ending in é anchors back on é's first byte, a line's break anchors forward on the \
        operator starting the next line, a BOM moves line 1's anchors by 3, and points outside have none
        """)
    func accentedAnchors() {
        let readings = Self.readings(of: Self.accented)

        #expect(Self.checkAnchors(Self.accented, readings: readings))
        // `café` spans columns 5 to 9 (`é` is 8 and 9), `=` is 11, `1` is
        // 13; line 1 is 21 bytes, so its break is column 22; `≤` spans
        // columns 5 to 7 of line 2 and `𝑥` 9 to 12.
        #expect(Self.shown(Self.at(1, 10), in: Self.plainLayout, of: readings) == ["1:11", "1:8"])
        #expect(Self.shown(Self.at(1, 22), in: Self.plainLayout, of: readings) == ["2:5", "1:13"])
        #expect(Self.shown(Self.at(2, 8), in: Self.plainLayout, of: readings) == ["2:9", "2:5"])
        #expect(Self.shown(Self.at(2, 13), in: Self.plainLayout, of: readings) == ["2:9", "2:9"])
        #expect(Self.shown(Self.at(1, 10), in: Self.markedLayout, of: readings) == ["1:14", "1:11"])
        #expect(Self.shown(Self.at(1, 22), in: Self.markedLayout, of: readings) == ["2:5", "1:16"])
        for point in [Self.at(0, 1), Self.at(1, 0), Self.at(1, 23), Self.at(2, 14), Self.at(3, 1)] {
            #expect(Self.shown(point, in: Self.plainLayout, of: readings) == ["none", "none"])
        }
        #expect(Self.shown(Self.at(1, 24), in: Self.markedLayout, of: readings) == ["none", "none"])
    }

    @Test("""
        with no token on line 1, its points anchor on line 2's first token either way, unmoved by a BOM; a point in \
        a block comment's run of trivia anchors on the tokens around it, and a last blank line's on the last \
        token's last scalar
        """)
    func commentedAnchors() {
        let readings = Self.readings(of: Self.commented)

        #expect(Self.checkAnchors(Self.commented, readings: readings))
        // Line 2 is `let a = b /* c */ ± 名前`: `b` is column 9, the
        // comment's run of trivia 10 to 18, `±` 19 and 20, `名` 22 to 24
        // and `前` 25 to 27.
        for layout in AnchorLayout.all {
            #expect(Self.shown(Self.at(1, 1), in: layout, of: readings) == ["2:1", "2:1"])
            #expect(Self.shown(Self.at(2, 10), in: layout, of: readings) == ["2:19", "2:9"])
            #expect(Self.shown(Self.at(2, 18), in: layout, of: readings) == ["2:19", "2:9"])
            #expect(Self.shown(Self.at(3, 1), in: layout, of: readings) == ["2:25", "2:25"])
        }
    }

    @Test("""
        B22: a point on the second byte of a name's é is its own anchor, on that byte, either way: current \
        behaviour, since SwiftMutator writes columns at scalars' first bytes
        """)
    func midScalarPointPinned() throws {
        let bytes = Self.accented.bytes(in: Self.plainLayout)
        let file = try #require(ParsedFileHarness.decoded(Data(bytes)))
        let anchoring = MutantAnchoring(file)
        let reference = ByteAnchor(bytes)

        let forward = anchoring.anchor(line: 1, column: 9, operatorID: Self.forwardOperator, after: Self.forwardAfter)
        let backward = anchoring.anchor(line: 1, column: 9, operatorID: Self.backwardOperator, after: "")

        // `é` is bytes 7 and 8 of line 1, columns 8 and 9.
        #expect(reference.offset(line: 1, column: 9) == 8)
        #expect(reference.isScalarStart(8) == false)
        #expect(forward == Self.at(1, 9))
        #expect(backward == Self.at(1, 9))
    }

    @Test("""
        B15: a point on the LF of a CR LF is anchored as the CR before it is, though the checker's reading holds no \
        such point: current behaviour, since SwiftMutator writes none
        """)
    func lineBreakPointPinned() throws {
        let layout = AnchorLayout(byteOrderMark: false, ending: .carriageReturnLineFeed, trailingBreak: false)
        let bytes = Self.accented.bytes(in: layout)
        let file = try #require(ParsedFileHarness.decoded(Data(bytes)))
        let anchoring = MutantAnchoring(file)
        let reference = ByteAnchor(bytes)

        let onLineFeed = [
            anchoring.anchor(line: 1, column: 23, operatorID: Self.forwardOperator, after: Self.forwardAfter),
            anchoring.anchor(line: 1, column: 23, operatorID: Self.backwardOperator, after: "")
        ]
        let onCarriageReturn = [
            anchoring.anchor(line: 1, column: 22, operatorID: Self.forwardOperator, after: Self.forwardAfter),
            anchoring.anchor(line: 1, column: 22, operatorID: Self.backwardOperator, after: "")
        ]

        #expect(reference.isInsideLineBreak(line: 1, column: 23))
        #expect(reference.offset(line: 1, column: 23) == nil)
        #expect(onLineFeed == [Self.at(2, 5), Self.at(1, 13)])
        #expect(onLineFeed == onCarriageReturn)
    }
}
