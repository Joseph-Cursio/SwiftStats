//
//  ByteAnchor.swift
//  SwiftStatsCoreTests
//
//  The reference P6.5 compares `MutantAnchoring` with (design §4.3): a
//  port of the positions part of `Scripts/mutation-check.py`'s `Source`,
//  the M6 checker's reading of a scanned file's bytes, written from that
//  script and PRD §7.9, not from `MutantAnchoring`. Only what anchoring
//  needs: no code or trivia marking. A file's bytes may start with a
//  byte order mark, which is taken off, as SwiftMutator counts no mark
//  (PRD §7.9: "a UTF-8 byte column that doesn't count a byte order
//  mark"). A line ends at each LF, at a CR LF as one break, and at a CR
//  alone; a file whose bytes end in a break has an empty last line after
//  it. SwiftMutator's point (line, column) names the byte `column - 1`
//  past its line's start, and the file holds it only up to the first
//  byte of the line's break, or up to the end of the file on the last
//  line: so a point on the LF of a CR LF is outside the file (design B15:
//  `MutantAnchoring` anchors it; SwiftMutator writes no such point). A
//  byte's position as records count it is its line and its column, the
//  mark's 3 bytes counted on line 1.
//

@testable import SwiftStatsCore

/// A scanned file's bytes, read as the M6 checker reads their positions.
struct ByteAnchor {
    /// The UTF-8 byte order mark.
    static let byteOrderMark = Array("\u{FEFF}".utf8)
    /// A line feed.
    static let lineFeed = UInt8(ascii: "\n")
    /// A carriage return.
    static let carriageReturn = UInt8(ascii: "\r")
    /// The high bits that tell a UTF-8 continuation byte.
    static let continuationMask: UInt8 = 0b1100_0000
    /// A continuation byte's high bits, `10`.
    static let continuationBits: UInt8 = 0b1000_0000

    /// Whether the file's bytes start with a byte order mark.
    let hasByteOrderMark: Bool
    /// The file's bytes after the mark, if any.
    let bytes: [UInt8]
    /// Where each line starts in `bytes`, from line 1.
    let lineStarts: [Int]

    /// The bytes line 1's record columns count before `bytes`: the mark's
    /// 3 when there is one.
    var markLength: Int {
        hasByteOrderMark ? Self.byteOrderMark.count : 0
    }

    /// The reading of `raw`, a file's bytes as stored.
    init(_ raw: [UInt8]) {
        hasByteOrderMark = raw.starts(with: Self.byteOrderMark)
        bytes = hasByteOrderMark ? Array(raw.dropFirst(Self.byteOrderMark.count)) : raw
        var starts = [0]
        for index in bytes.indices {
            let byte = bytes[index]
            let lineFeedFollows = index + 1 < bytes.count && bytes[index + 1] == Self.lineFeed
            if byte == Self.lineFeed || (byte == Self.carriageReturn && lineFeedFollows == false) {
                starts.append(index + 1)
            }
        }
        lineStarts = starts
    }

    /// The offset in `bytes` of SwiftMutator's point (`line`, `column`),
    /// or nil when the file doesn't hold it: a line or column below 1, a
    /// line past the last, or a column past the line's break (past its CR
    /// for a CR LF) or past the file's end on the last line.
    func offset(line: Int, column: Int) -> Int? {
        guard line >= 1, line <= lineStarts.count, column >= 1 else {
            return nil
        }
        let start = lineStarts[line - 1]
        var end = line < lineStarts.count ? lineStarts[line] - 1 : bytes.count
        if line < lineStarts.count, end >= 1, bytes[end - 1] == Self.carriageReturn, bytes[end] == Self.lineFeed {
            end -= 1
        }
        let offset = start + column - 1
        return offset <= end ? offset : nil
    }

    /// The position of the byte at `offset` in `bytes` (or of the file's
    /// end) as records count it: its line, and its column with the mark's
    /// 3 bytes on line 1.
    func position(of offset: Int) -> SourcePosition {
        let index = lineStarts.lastIndex { $0 <= offset } ?? 0
        let column = offset - lineStarts[index] + 1
        return SourcePosition(line: index + 1, column: column + (index == 0 ? markLength : 0))
    }

    /// The offset in `bytes` whose position records count as `position`,
    /// the inverse of `position(of:)`: nil when no byte of the file, nor
    /// its end, is there (a line outside the file, a column before the
    /// line's start or in the mark, or past the line's last byte).
    func offset(of position: SourcePosition) -> Int? {
        guard position.line >= 1, position.line <= lineStarts.count else {
            return nil
        }
        let start = lineStarts[position.line - 1]
        let offset = start + position.column - 1 - (position.line == 1 ? markLength : 0)
        let next = position.line < lineStarts.count ? lineStarts[position.line] : bytes.count + 1
        return offset >= start && offset < next ? offset : nil
    }

    /// Whether `offset` names a byte of `bytes` that starts a scalar: not
    /// the file's end, and not a continuation byte.
    func isScalarStart(_ offset: Int) -> Bool {
        offset >= 0 && offset < bytes.count && bytes[offset] & Self.continuationMask != Self.continuationBits
    }

    /// Whether SwiftMutator's point (`line`, `column`) names the LF of a
    /// CR LF: design B15's points, which the file doesn't hold here.
    func isInsideLineBreak(line: Int, column: Int) -> Bool {
        guard line >= 1, line < lineStarts.count, column >= 1 else {
            return false
        }
        let offset = lineStarts[line - 1] + column - 1
        return offset == lineStarts[line] - 1 && offset >= 1
            && bytes[offset] == Self.lineFeed && bytes[offset - 1] == Self.carriageReturn
    }
}
