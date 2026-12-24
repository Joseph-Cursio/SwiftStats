//
//  TreeOffsets.swift
//  SwiftStatsCore
//
//  SwiftStats positions as byte offsets in the parsed trees (M7b, design
//  §3.9), where SwiftCodeMetrics' extension ranges and type references
//  are. The tree is decoded without the byte order mark, while SwiftStats'
//  columns on line 1 of a file that had one carry its 3 bytes, so those
//  come off first. Lines start after LF, CR or CRLF, as SwiftSyntax's
//  `SourceLocationConverter` splits them, and columns count UTF-8 bytes
//  from 1, so a position is its line's start offset plus its column less
//  one: what `SourceLocationConverter.position(ofLine:column:)` gives,
//  from one pass over each file's bytes. A SwiftStats range ends at its
//  last byte (`FileContext.span`), so its byte range ends one past it.
//  The index's type mentions (§5.3) use the same helper, and its inverse
//  names a token's position as the index does.
//

import SwiftSyntax

/// Byte offsets in the parsed trees of a scan's files.
struct TreeOffsets {
    /// One file's line starts.
    private struct Lines {
        /// The offset each line starts at, line 1 first.
        let starts: [Int]
        /// Whether SwiftStats' line-1 columns carry a byte order mark.
        let hasByteOrderMark: Bool
    }

    /// Line starts by file path.
    private let lines: [String: Lines]
    /// The trees, by path, for the names in them (`TreeOffsets+Names.swift`).
    let trees: [String: SourceFileSyntax]
    /// The files that hold a backtick: the only ones where a name can hold a
    /// dot.
    let escapedFiles: Set<String>
    /// The outermost `#if` blocks of the files that have one, by path
    /// (`TreeOffsets+Conditional.swift`).
    let conditionalBlocks: [String: [Range<Int>]]

    /// The offsets of `files`, as parsed.
    init(_ files: [ParsedFile]) {
        var byPath: [String: Lines] = [:]
        for file in files {
            byPath[file.path] = Lines(starts: Self.lineStarts(of: file.source), hasByteOrderMark: file.hasByteOrderMark)
        }
        lines = byPath
        trees = Dictionary(files.map { ($0.path, $0.tree) }) { _, last in last }
        escapedFiles = Set(files.filter { $0.source.utf8.contains(UInt8(ascii: "`")) }.map(\.path))
        conditionalBlocks = Self.conditionalBlocks(of: files)
    }

    /// The offset each line of `source` starts at, line 1 first.
    static func lineStarts(of source: String) -> [Int] {
        var starts = [0]
        let bytes = Array(source.utf8)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == UInt8(ascii: "\r"), index < bytes.count, bytes[index] == UInt8(ascii: "\n") {
                index += 1
            }
            if byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r") {
                starts.append(index)
            }
        }
        return starts
    }

    /// The tree offset of `position` in `file`; nil for a file not parsed
    /// or a line past its end.
    func offset(of position: SourcePosition, in file: String) -> Int? {
        guard let fileLines = lines[file], position.line >= 1, position.line <= fileLines.starts.count else {
            return nil
        }
        let shift = position.line == 1 && fileLines.hasByteOrderMark ? ParsedFile.byteOrderMarkLength : 0
        return fileLines.starts[position.line - 1] + position.column - shift - 1
    }

    /// The tree bytes `span` covers in `file`, from its start to one past
    /// its last byte; nil for a file not parsed.
    func range(of span: SourceSpan, in file: String) -> Range<Int>? {
        guard let start = offset(of: span.start, in: file), let last = offset(of: span.end, in: file) else {
            return nil
        }
        return start ..< max(start, last + 1)
    }

    /// The SwiftStats position of tree offset `offset` in `file`, a line-1
    /// column carrying the byte order mark when the file had one: the
    /// inverse of `offset(of:in:)`; nil for a file not parsed or a
    /// negative offset.
    func position(ofOffset offset: Int, in file: String) -> SourcePosition? {
        guard let fileLines = lines[file], offset >= 0 else {
            return nil
        }
        let starts = fileLines.starts
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) >> 1
            if starts[middle] <= offset {
                low = middle
            } else {
                high = middle - 1
            }
        }
        let shift = low == 0 && fileLines.hasByteOrderMark ? ParsedFile.byteOrderMarkLength : 0
        return SourcePosition(line: low + 1, column: offset - starts[low] + 1 + shift)
    }

    /// The line holding tree offset `offset` in `file`; nil for a file not
    /// parsed.
    func line(of offset: Int, in file: String) -> Int? {
        guard let starts = lines[file]?.starts else {
            return nil
        }
        return starts.count { $0 <= offset }
    }
}
