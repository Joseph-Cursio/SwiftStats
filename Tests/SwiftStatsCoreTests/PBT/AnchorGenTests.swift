import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// What P6.5 draws (design §3, D14): snippets whose tokens the parser
/// reads exactly as drawn, laid out in twelve layouts with every point at
/// a scalar's first byte, a line's break or the file's end, or outside
/// the file, never inside a CR LF; and, from a fixed seed, how often a
/// snippet reaches each class. The counts hold under this engine's
/// generator code and this standard library; a change to either, or to a
/// pool or range in `AnchorGen`, redraws them.
@Suite("Anchoring snippet generator")
struct AnchorGenTests {
    /// The snippets the class meta-test draws: D14's thousand, since its
    /// classes are read from the snippet alone.
    static let draws = 1_000
    /// The snippets the parsing meta-test draws: design D14's thousand. Each
    /// is parsed (about a millisecond each in a debug build) and its points
    /// read in all twelve layouts, so the thousand take 1.4 s run alone,
    /// serially (median of three runs, each about 1.4 s, load average 5.3 to
    /// 7.8), within the 16 s that leaves a fifth of a generator meta-test's
    /// 20 s limit for load and noise.
    static let parsedDraws = 1_000

    /// The tokens the parser reads in `snippet`'s LF layout: for each
    /// line, the columns each present token's text spans.
    static func parsedTokens(of snippet: AnchorSnippet) -> [[Range<Int>]] {
        let source = snippet.texts.joined(separator: "\n")
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "Snippet.swift", tree: tree)
        var lines = Array(repeating: [Range<Int>](), count: snippet.texts.count)
        for token in tree.tokens(viewMode: .sourceAccurate) where token.tokenKind != .endOfFile {
            let start = converter.location(for: token.positionAfterSkippingLeadingTrivia)
            let length = token.trimmedLength.utf8Length
            lines[start.line - 1].append(start.column..<(start.column + length))
        }
        return lines
    }

    /// A line of `kind`, a comment or a blank line, with `comment` and
    /// `indent` and every other decision the first.
    static func trivia(_ kind: AnchorLineDraft.Kind, comment: Int, indent: Int) -> AnchorLineDraft {
        AnchorLineDraft(
            kind: kind,
            name: 0,
            operands: [0],
            operators: [0, 0, 0],
            gaps: [0],
            tail: 1,
            comment: comment,
            indent: indent
        )
    }

    @Test("a statement, a continuation, a comment and a blank line lay out their tokens and trivia as drawn")
    func layout() {
        let drafts = [
            AnchorLineDraft(
                kind: .continuation,
                name: 1,
                operands: [1, 3],
                operators: [1, 3, 0],
                gaps: [3, 0, 2, 0, 0, 0, 0],
                tail: 2,
                comment: 0,
                indent: 0
            ),
            AnchorLineDraft(
                kind: .continuation,
                name: 0,
                operands: [3],
                operators: [3, 0, 0],
                gaps: [0, 0, 0, 0, 0, 0, 0],
                tail: 0,
                comment: 0,
                indent: 1
            ),
            Self.trivia(.comment, comment: 2, indent: 2),
            Self.trivia(.blank, comment: 0, indent: 2)
        ]
        let snippet = AnchorSnippet(drafts: drafts)

        #expect(snippet.kinds == [.statement, .continuation, .comment, .blank])
        #expect(snippet.texts == [
            "let /* c */ caf\u{E9} =\tcaf\u{E9} \u{B1} \u{1D465} // note",
            "    \u{2264} \u{1D465}",
            "\t/* \u{1D465} */",
            "\t"
        ])
        #expect(snippet.tokens == [[1..<4, 13..<18, 19..<20, 21..<26, 27..<29, 30..<34], [5..<8, 9..<13], [], []])
        #expect(Self.parsedTokens(of: snippet) == snippet.tokens)
        #expect(AnchorGen.labels(of: snippet) == [
            AnchorGen.multiByteEnd, AnchorGen.leadingOperator, AnchorGen.commentGap, AnchorGen.lineOneToken,
            AnchorGen.laterToken, AnchorGen.triviaLine, AnchorGen.everyBreak
        ])
        #expect(AnchorSnippet(drafts: [drafts[2]]).kinds == [.statement])
    }

    @Test("""
        each layout lays the lines out with its mark and breaks, and draws every scalar start, each line's break, \
        the first column past it and the lines outside the file
        """)
    func points() {
        let snippet = AnchorSnippet(kinds: [.statement, .blank], texts: ["\u{E9}", ""], tokens: [[1..<3], []])
        let mixed = AnchorLayout(byteOrderMark: true, ending: .mixed, trailingBreak: true)
        let crlf = AnchorLayout(byteOrderMark: false, ending: .carriageReturnLineFeed, trailingBreak: false)

        #expect(AnchorLayout.all.count == 12)
        #expect(Set(AnchorLayout.all).count == 12)
        #expect(snippet.bytes(in: mixed) == ByteAnchor.byteOrderMark + [0xC3, 0xA9, 0x0D, 0x0D, 0x0A])
        #expect(snippet.bytes(in: crlf) == [0xC3, 0xA9, 0x0D, 0x0A])
        #expect(snippet.points(in: mixed).map(AnchorPBT.text(of:)) == [
            "1:1", "1:3", "1:4", "2:1", "2:3", "3:1", "3:2", "0:1", "1:0", "4:1"
        ])
        #expect(snippet.points(in: crlf).map(AnchorPBT.text(of:)) == [
            "1:1", "1:3", "1:5", "2:1", "2:2", "0:1", "1:0", "3:1"
        ])
    }

    @Test("""
        a thousand snippets parse into exactly their drawn tokens, and no point of theirs lies inside a scalar or a \
        CR LF
        """)
    func validity() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        for _ in 0..<Self.parsedDraws {
            let snippet = try AnchorGen.snippets.run(using: &random, limit: 1)
            #expect(Self.parsedTokens(of: snippet) == snippet.tokens, "\(snippet.testDescription)")
            #expect(snippet.tokens.contains { $0.isEmpty == false })
            for layout in AnchorLayout.all {
                let reference = ByteAnchor(snippet.bytes(in: layout))
                let wrong = snippet.points(in: layout).filter { point in
                    let offset = reference.offset(line: point.line, column: point.column)
                    let held = offset.map { reference.isScalarStart($0) || $0 == reference.bytes.count } ?? true
                    return held == false || reference.isInsideLineBreak(line: point.line, column: point.column)
                }
                #expect(wrong.isEmpty, "\(layout.testDescription): \(wrong.map(AnchorPBT.text(of:)))")
            }
        }
    }

    @Test("a thousand snippets reach each class of P6.5 an exact number of times")
    func classes() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let snippet = try AnchorGen.snippets.run(using: &random, limit: 1)
            for label in AnchorGen.labels(of: snippet) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            AnchorGen.multiByteEnd: 962,
            AnchorGen.leadingOperator: 308,
            AnchorGen.commentGap: 948,
            AnchorGen.lineOneToken: 782,
            AnchorGen.laterToken: 616,
            AnchorGen.triviaLine: 503,
            AnchorGen.everyBreak: 472
        ])
    }
}
