@testable import SwiftStatsCore
import Testing

/// The reference P6.5 compares mutants' anchors with (design D12: a
/// reference has examples of its own), each expectation worked out by hand
/// from `Scripts/mutation-check.py`'s `Source` and PRD §7.9: lines end at
/// an LF, a CR LF and a lone CR; SwiftMutator's point names a byte of its
/// line up to the first byte of the line's break, or the file's end on
/// the last line, counting no byte order mark; records count the mark's 3
/// bytes on line 1; columns count bytes, so a multi-byte scalar takes
/// several.
@Suite("Byte anchor reference")
struct ByteAnchorTests {
    /// `text`'s UTF-8 bytes, after a byte order mark when `byteOrderMark`
    /// is set.
    static func bytes(_ text: String, byteOrderMark: Bool) -> [UInt8] {
        (byteOrderMark ? ByteAnchor.byteOrderMark : []) + Array(text.utf8)
    }

    @Test("an LF file's points name their line's bytes up to its break, and its empty last line holds only its end")
    func lineFeeds() {
        let reading = ByteAnchor(Self.bytes("ab\ncd\n", byteOrderMark: false))

        #expect(reading.hasByteOrderMark == false)
        #expect(reading.lineStarts == [0, 3, 6])
        #expect(reading.offset(line: 1, column: 1) == 0)
        #expect(reading.offset(line: 1, column: 3) == 2)
        #expect(reading.offset(line: 1, column: 4) == nil)
        #expect(reading.offset(line: 2, column: 1) == 3)
        #expect(reading.offset(line: 3, column: 1) == 6)
        #expect(reading.offset(line: 3, column: 2) == nil)
        #expect(reading.offset(line: 4, column: 1) == nil)
        #expect(reading.offset(line: 0, column: 1) == nil)
        #expect(reading.offset(line: 1, column: 0) == nil)
        #expect(reading.position(of: 4) == SourcePosition(line: 2, column: 2))
    }

    @Test("a CR LF is one break: its CR is held, its LF is outside the file (B15), and the next line starts after it")
    func carriageReturnLineFeeds() {
        let reading = ByteAnchor(Self.bytes("ab\r\ncd", byteOrderMark: false))

        #expect(reading.lineStarts == [0, 4])
        #expect(reading.offset(line: 1, column: 3) == 2)
        #expect(reading.offset(line: 1, column: 4) == nil)
        #expect(reading.isInsideLineBreak(line: 1, column: 4))
        #expect(reading.isInsideLineBreak(line: 1, column: 3) == false)
        #expect(reading.offset(line: 2, column: 1) == 4)
        #expect(reading.offset(line: 2, column: 3) == 6)
        #expect(reading.offset(line: 2, column: 4) == nil)
        #expect(reading.position(of: 3) == SourcePosition(line: 1, column: 4))
        #expect(reading.position(of: 5) == SourcePosition(line: 2, column: 2))
    }

    @Test("a lone CR ends a line, as does each break of a mix, and a CR before an LF doesn't end one by itself")
    func mixedBreaks() {
        let lone = ByteAnchor(Self.bytes("a\rb", byteOrderMark: false))
        let mixed = ByteAnchor(Self.bytes("a\r\n\rb\nc", byteOrderMark: false))

        #expect(lone.lineStarts == [0, 2])
        #expect(lone.offset(line: 1, column: 2) == 1)
        #expect(lone.offset(line: 2, column: 1) == 2)
        #expect(mixed.lineStarts == [0, 3, 4, 6])
        #expect(mixed.offset(line: 2, column: 1) == 3)
        #expect(mixed.offset(line: 2, column: 2) == nil)
        #expect(mixed.offset(line: 3, column: 2) == 5)
        #expect(mixed.offset(line: 4, column: 1) == 6)
        #expect(mixed.isInsideLineBreak(line: 1, column: 3))
        #expect(mixed.isInsideLineBreak(line: 2, column: 1) == false)
    }

    @Test("""
        a file starting with a byte order mark is read without it: points don't count it, records count its 3 bytes \
        on line 1 only
        """)
    func byteOrderMark() {
        let reading = ByteAnchor(Self.bytes("ab\ncd", byteOrderMark: true))

        #expect(reading.hasByteOrderMark)
        #expect(reading.markLength == 3)
        #expect(reading.bytes == Self.bytes("ab\ncd", byteOrderMark: false))
        #expect(reading.offset(line: 1, column: 1) == 0)
        #expect(reading.position(of: 0) == SourcePosition(line: 1, column: 4))
        #expect(reading.position(of: 3) == SourcePosition(line: 2, column: 1))
        #expect(reading.offset(of: SourcePosition(line: 1, column: 4)) == 0)
        #expect(reading.offset(of: SourcePosition(line: 1, column: 3)) == nil)
        #expect(reading.offset(of: SourcePosition(line: 2, column: 1)) == 3)
        #expect(ByteAnchor(Self.bytes("ab", byteOrderMark: false)).markLength == 0)
    }

    @Test("a multi-byte scalar before a point takes its bytes' columns, and only its first byte starts a scalar")
    func multiByteScalar() {
        // `é` is C3 A9, so the space after it is column 3; `名` is
        // E5 90 8D, so line 2's `x` is column 7.
        let reading = ByteAnchor(Self.bytes("\u{E9} = 1\n\u{540D} = x", byteOrderMark: false))

        #expect(reading.offset(line: 1, column: 3) == 2)
        #expect(reading.isScalarStart(0))
        #expect(reading.isScalarStart(1) == false)
        #expect(reading.isScalarStart(2))
        #expect(reading.offset(line: 2, column: 1) == 7)
        #expect(reading.isScalarStart(8) == false)
        #expect(reading.isScalarStart(9) == false)
        #expect(reading.offset(line: 2, column: 7) == 13)
        #expect(reading.position(of: 13) == SourcePosition(line: 2, column: 7))
        #expect(reading.isScalarStart(reading.bytes.count) == false)
    }

    @Test("a point past the file's end is outside it, the end itself held on the last line, with no break after it")
    func pastTheEnd() {
        let reading = ByteAnchor(Self.bytes("ab", byteOrderMark: false))

        #expect(reading.offset(line: 1, column: 3) == 2)
        #expect(reading.offset(line: 1, column: 4) == nil)
        #expect(reading.offset(line: 2, column: 1) == nil)
        #expect(reading.position(of: 2) == SourcePosition(line: 1, column: 3))
        #expect(reading.offset(of: SourcePosition(line: 1, column: 3)) == 2)
        #expect(reading.offset(of: SourcePosition(line: 1, column: 4)) == nil)
        #expect(reading.offset(of: SourcePosition(line: 2, column: 1)) == nil)
    }

    @Test("a record position names the byte position(of:) puts there, every byte of a line's break included")
    func recordPositions() {
        let reading = ByteAnchor(Self.bytes("a\r\nb\rc\n", byteOrderMark: true))
        let ends = reading.bytes.count

        for offset in 0...ends {
            #expect(reading.offset(of: reading.position(of: offset)) == offset)
        }
        #expect(reading.offset(of: SourcePosition(line: 1, column: 6)) == 2)
        #expect(reading.offset(of: SourcePosition(line: 1, column: 7)) == nil)
        #expect(reading.offset(of: SourcePosition(line: 4, column: 1)) == ends)
        #expect(reading.offset(of: SourcePosition(line: 0, column: 1)) == nil)
        #expect(reading.offset(of: SourcePosition(line: 2, column: 0)) == nil)
    }
}
