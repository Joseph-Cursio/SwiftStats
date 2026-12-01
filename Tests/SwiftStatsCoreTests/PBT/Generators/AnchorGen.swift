//
//  AnchorGen.swift
//  SwiftStatsCoreTests
//
//  Snippets of simple tokens for P6.5 (design §3, §4.3): one to four
//  lines (`AnchorLineDraft`), each a statement, a continuation starting
//  with an operator, a comment or a blank line, from small pools. Names
//  and operators end in a scalar of one to four UTF-8 bytes, so a point
//  in the trivia after a token is anchored on a multi-byte last
//  character, and comments hold such scalars too. Every pool lists its
//  plainest entry first and the line kinds start with the statement, so a
//  failure shrinks toward one short ASCII statement. The classes a
//  snippet reaches are read from the snippet alone, so the meta-test
//  counts them without parsing.
//

import PropertyBased

/// Generators of anchoring snippets.
enum AnchorGen {
    /// How many lines a snippet draws (assumed: four lines are enough for
    /// every break of the mixed layout to occur, design D7).
    static let lineCount = 1...4
    /// How many operands a line draws (assumed: three, so a line has up
    /// to eight tokens).
    static let operandCount = 1...3
    /// The operators a line draws: one before each operand.
    static let operatorSlots = 3
    /// The gaps a line draws: one between each two of its tokens, at
    /// most eight.
    static let gapSlots = 7

    /// The line kinds drawn, statements and continuations twice as often
    /// as comments and blank lines, a statement first.
    static let kinds: [AnchorLineDraft.Kind] = [.statement, .statement, .continuation, .continuation, .comment, .blank]
    /// The names a statement declares, ending in ASCII and in scalars of
    /// two, three and four bytes (`é`, `前`, the mathematical `𝑥`).
    static let names = ["a", "caf\u{E9}", "\u{540D}\u{524D}", "\u{1D465}", "\u{E9}t\u{E9}", "total"]
    /// The operands: names and integers.
    static let operands = ["b", "caf\u{E9}", "1", "\u{1D465}", "42", "\u{540D}\u{524D}"]
    /// The binary operators, `±` and `≤` two and three bytes long.
    static let operators = ["+", "\u{B1}", "&&", "\u{2264}", "=="]
    /// The trivia between two tokens: spaces, a tab, block comments.
    static let gaps = [" ", "  ", "\t", " /* c */ ", " /* \u{E9}\u{540D} */ "]
    /// What follows a line's last token: nothing, a space, a tab, line
    /// comments.
    static let tails = ["", " ", " // note", " // \u{1D465}\u{E9}", "\t"]
    /// A comment line's comment.
    static let comments = ["// note", "// \u{540D} \u{E9}", "/* \u{1D465} */"]
    /// A line's indent.
    static let indents = ["", "    ", "\t"]

    /// What the meta-test and P6.5's tally count when a token ends in a
    /// scalar of several bytes, whose first byte a point after the token
    /// is anchored on when anchored back.
    static let multiByteEnd = "a token ending in a multi-byte scalar"
    /// What they count when a line starts with an operator continuing the
    /// statement before it, which a point at the end of the line before is
    /// anchored on when anchored forward (P6.5 requires it at its 100 runs;
    /// at 20 it fell short of design D14).
    static let leadingOperator = "an operator starting a line"
    /// What they count when a block comment lies between two tokens.
    static let commentGap = "a comment between two tokens"
    /// What they count when line 1 holds a token, so a byte order mark
    /// moves anchors on it.
    static let lineOneToken = "a token on line 1"
    /// What they count when a line after the first holds a token, so a
    /// point at the end of a line before it is anchored forward across a
    /// break, and anchors lie on lines whose bytes a CR LF before them
    /// moves.
    static let laterToken = "a token on a later line"
    /// What they count when a line holds no token.
    static let triviaLine = "a blank or comment line"
    /// What they count when a snippet has three lines or more, so the
    /// mixed layout with a break at the end has each of its breaks (P6.5
    /// requires it at its 100 runs; at 20 it fell short of design D14).
    static let everyBreak = "three lines or more"
    /// The lines a snippet needs for `everyBreak`: one per break of the
    /// mixed layout.
    static let breakLines = AnchorLayout.mixedBreaks.count

    /// One line's decisions.
    static let line = zip(
        Gen<Int>.value(in: kinds.indices),
        Gen<Int>.value(in: names.indices),
        Gen<Int>.value(in: operands.indices).array(of: operandCount),
        Gen<Int>.value(in: operators.indices).array(of: operatorSlots...operatorSlots),
        Gen<Int>.value(in: gaps.indices).array(of: gapSlots...gapSlots),
        Gen<Int>.value(in: tails.indices),
        Gen<Int>.value(in: comments.indices),
        Gen<Int>.value(in: indents.indices)
    )
    .map { kind, name, operands, operators, gaps, tail, comment, indent in
        AnchorLineDraft(
            kind: kinds[kind],
            name: name,
            operands: operands,
            operators: operators,
            gaps: gaps,
            tail: tail,
            comment: comment,
            indent: indent
        )
    }

    /// A snippet of one to four lines.
    static let snippets = line.array(of: lineCount).map { drafts in
        AnchorSnippet(drafts: drafts)
    }

    /// The classes `snippet` reaches, in a fixed order.
    static func labels(of snippet: AnchorSnippet) -> [String] {
        let lines = snippet.lines
        let pairs = Array(zip(lines, snippet.tokens))
        let endsWide = pairs.contains { line, spans in
            spans.contains { line[AnchorSnippet.byteRange(of: $0).upperBound - 1] >= ByteAnchor.continuationBits }
        }
        let commented = pairs.contains { line, spans in
            guard let first = spans.first, let last = spans.last, first != last else {
                return false
            }
            let between = AnchorSnippet.byteRange(of: first.upperBound..<last.lowerBound)
            return line[between].contains(UInt8(ascii: "*"))
        }
        let classes: [(String, Bool)] = [
            (multiByteEnd, endsWide),
            (leadingOperator, snippet.kinds.contains(.continuation)),
            (commentGap, commented),
            (lineOneToken, snippet.tokens.first?.isEmpty == false),
            (laterToken, snippet.tokens.dropFirst().contains { $0.isEmpty == false }),
            (triviaLine, snippet.kinds.contains(.blank) || snippet.kinds.contains(.comment)),
            (everyBreak, lines.count >= breakLines)
        ]
        return classes.filter(\.1).map(\.0)
    }
}
