import Foundation
@testable import SwiftStatsCore
import Testing

/// The two edges P6.5 leaves out, pinned as current behaviour and moved out
/// of `AnchorPBT`, past design D9's examples of P6.5, so they keep running
/// outside the property suites: a point inside a scalar (design B22) and a
/// point on the LF of a CR LF (design B15). Neither calls P6.5's check,
/// since the checker's reading holds neither point.
@Suite("Mutant anchoring: more examples")
struct AnchorExampleTests {
    @Test("""
        B22: a point on the second byte of a name's é is its own anchor, on that byte, either way: current \
        behaviour, since SwiftMutator writes columns at scalars' first bytes
        """)
    func midScalarPointPinned() throws {
        let bytes = AnchorPBT.accented.bytes(in: AnchorPBT.plainLayout)
        let file = try #require(ParsedFileHarness.decoded(Data(bytes)))
        let anchoring = MutantAnchoring(file)
        let reference = ByteAnchor(bytes)

        let forward = anchoring.anchor(
            line: 1,
            column: 9,
            operatorID: AnchorPBT.forwardOperator,
            after: AnchorPBT.forwardAfter
        )
        let backward = anchoring.anchor(line: 1, column: 9, operatorID: AnchorPBT.backwardOperator, after: "")

        // `é` is bytes 7 and 8 of line 1, columns 8 and 9.
        #expect(reference.offset(line: 1, column: 9) == 8)
        #expect(reference.isScalarStart(8) == false)
        #expect(forward == AnchorPBT.at(1, 9))
        #expect(backward == AnchorPBT.at(1, 9))
    }

    @Test("""
        B15: a point on the LF of a CR LF is anchored as the CR before it is, though the checker's reading holds no \
        such point: current behaviour, since SwiftMutator writes none
        """)
    func lineBreakPointPinned() throws {
        let layout = AnchorLayout(byteOrderMark: false, ending: .carriageReturnLineFeed, trailingBreak: false)
        let bytes = AnchorPBT.accented.bytes(in: layout)
        let file = try #require(ParsedFileHarness.decoded(Data(bytes)))
        let anchoring = MutantAnchoring(file)
        let reference = ByteAnchor(bytes)

        let onLineFeed = [
            anchoring.anchor(
                line: 1,
                column: 23,
                operatorID: AnchorPBT.forwardOperator,
                after: AnchorPBT.forwardAfter
            ),
            anchoring.anchor(line: 1, column: 23, operatorID: AnchorPBT.backwardOperator, after: "")
        ]
        let onCarriageReturn = [
            anchoring.anchor(
                line: 1,
                column: 22,
                operatorID: AnchorPBT.forwardOperator,
                after: AnchorPBT.forwardAfter
            ),
            anchoring.anchor(line: 1, column: 22, operatorID: AnchorPBT.backwardOperator, after: "")
        ]

        #expect(reference.isInsideLineBreak(line: 1, column: 23))
        #expect(reference.offset(line: 1, column: 23) == nil)
        #expect(onLineFeed == [AnchorPBT.at(2, 5), AnchorPBT.at(1, 13)])
        #expect(onLineFeed == onCarriageReturn)
    }
}
