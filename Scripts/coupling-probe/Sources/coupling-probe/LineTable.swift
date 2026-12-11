//
//  LineTable.swift
//  coupling-probe
//
//  Lines and UTF-8 columns over a tree's text, both ways, written here
//  rather than taken from SwiftStats (M7b design §3.9, §5.3 step 1). A line
//  ends at a line feed, a carriage return, or a carriage return and line
//  feed together. A position past its line's text, before line 1 or after
//  the last line is outside the text.
//

/// The line starts of one text.
struct LineTable {
    /// A line feed.
    private static let lineFeed = UInt8(ascii: "\n")
    /// A carriage return.
    private static let carriageReturn = UInt8(ascii: "\r")
    /// A search range splits into this many parts.
    private static let halves = 2

    /// The UTF-8 offset of each line's first byte; line 1 starts at 0.
    private let starts: [Int]
    /// The text's length in UTF-8 bytes.
    private let length: Int

    /// The table of `bytes`.
    init(bytes: [UInt8]) {
        var found = [0]
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == Self.lineFeed {
                found.append(index)
            } else if byte == Self.carriageReturn {
                if index < bytes.count, bytes[index] == Self.lineFeed {
                    index += 1
                }
                found.append(index)
            }
        }
        starts = found
        length = bytes.count
    }

    /// The UTF-8 offset of a 1-based line and column, or nil when it lies
    /// outside the text: before line 1, after the last line, or at or past
    /// the start of the next line.
    func offset(line: Int, column: Int) -> Int? {
        guard line >= 1, line <= starts.count, column >= 1 else {
            return nil
        }
        let offset = starts[line - 1] + column - 1
        let end = line < starts.count ? starts[line] : length
        guard offset < end else {
            return nil
        }
        return offset
    }

    /// The 1-based line and column of a UTF-8 offset inside the text.
    func position(ofOffset offset: Int) -> SitePosition {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = low + (high - low + 1) / Self.halves
            if starts[middle] <= offset {
                low = middle
            } else {
                high = middle - 1
            }
        }
        return SitePosition(line: low + 1, column: offset - starts[low] + 1)
    }
}
