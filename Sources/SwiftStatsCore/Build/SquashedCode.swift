//
//  SquashedCode.swift
//  SwiftStatsCore
//
//  Code without its white space, to find code that a macro's expansion laid
//  out in another way.
//

import SwiftSyntax

/// The bytes of some code that aren't white space, with where each was.
struct SquashedCode {
    /// The bytes.
    let bytes: [UInt8]
    /// Where each byte is in the code, in order.
    let offsets: [Int]
    /// Whether each byte is in a comment.
    let commented: [Bool]

    /// `text` without its white space, its comments not told apart.
    init(_ text: some Sequence<UInt8>) {
        let kept = text.enumerated().filter { Self.isSpace($0.element) == false }
        bytes = kept.map(\.element)
        offsets = kept.map(\.offset)
        commented = kept.map { _ in false }
    }

    /// The text of `code`, without its white space and what is around it,
    /// each byte's place the one in the file.
    init(_ code: Syntax) {
        let start = code.positionAfterSkippingLeadingTrivia
        let end = code.endPositionBeforeTrailingTrivia
        let text = code.syntaxTextBytes
            .dropFirst(code.leadingTriviaLength.utf8Length)
            .dropLast(code.trailingTriviaLength.utf8Length)
        var isToken = Array(repeating: false, count: text.count)
        for token in code.tokens(viewMode: .sourceAccurate) {
            let first = max(token.positionAfterSkippingLeadingTrivia, start).utf8Offset - start.utf8Offset
            let last = min(token.endPositionBeforeTrailingTrivia, end).utf8Offset - start.utf8Offset
            for offset in first..<max(first, last) {
                isToken[offset] = true
            }
        }
        let kept = zip(text, isToken).enumerated().filter { Self.isSpace($0.element.0) == false }
        bytes = kept.map(\.element.0)
        offsets = kept.map { start.utf8Offset + $0.offset }
        commented = kept.map { $0.element.1 == false }
    }

    /// Whether `byte` is ASCII white space.
    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: " ") || (UInt8(ascii: "\t")...UInt8(ascii: "\r")).contains(byte)
    }

    /// Whether `byte` can be in a name or a number; those of a character
    /// that isn't ASCII all can.
    private static func isWord(_ byte: UInt8) -> Bool {
        let scalar = Unicode.Scalar(byte)
        return scalar.isASCII == false || scalar == "_" || scalar.properties.isAlphabetic
            || scalar.properties.numericType != nil
    }

    /// Where `part` is in this code, white space aside: the index in `bytes`
    /// of each place it starts at, in order. A place that starts or ends
    /// inside a word of this code isn't one.
    func starts(of part: Self) -> [Int] {
        guard part.bytes.isEmpty == false, part.bytes.count <= bytes.count else {
            return []
        }
        return (0...(bytes.count - part.bytes.count)).filter { start in
            bytes[start] == part.bytes[0]
                && bytes[start...].starts(with: part.bytes)
                && splitsWord(at: start) == false
                && splitsWord(at: start + part.bytes.count) == false
        }
    }

    /// Whether a word goes on from the byte before `index` to the one there.
    private func splitsWord(at index: Int) -> Bool {
        index > 0 && index < bytes.count && offsets[index] == offsets[index - 1] + 1
            && Self.isWord(bytes[index - 1]) && Self.isWord(bytes[index])
    }
}
