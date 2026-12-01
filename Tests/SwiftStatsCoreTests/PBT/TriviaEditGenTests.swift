import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The source corpus and the trivia edit generator (design §3, D14): the
/// corpus is the fixture packages' 123 Swift files, smallest first; each
/// edit lands where it says; the reparse refuses `f\n(x)` by its node
/// kinds though its tokens are `f(x)`'s, and a CR LF edit across a
/// multi-line string literal by its tokens (a line break inside the
/// literal's text is in a string segment; the one before its closing
/// quotes is trivia), keeping the same edit elsewhere; a mismatch is
/// bisected so only the refused edit goes; a report places each edit
/// where it lands; rotating edits moves their kinds; the tokens strictly
/// inside a file's key parts are found, an aimed edit lands among them
/// and falls back to every token in a file without them, and a few
/// fixture files have a header token; and
/// from a fixed seed, a hundred and seventy-five cases reach each class
/// an exact number of times. The counts hold under this engine's
/// generator code, this standard library and these fixtures; a change to
/// any of them, or to a list or range in `TriviaEditGen`, redraws them.
@Suite("Trivia edit generator")
struct TriviaEditGenTests {
    /// The cases the meta-test draws: fewer than design D14's thousand, which
    /// took 3.6 s serially (load average 4.5 to 3.4), since each case reparses
    /// its file at least once. Run alone, which pays the fixture corpus's
    /// one-time load (about 0.25 s), a hundred and seventy-five take 0.885 s
    /// and a hundred and eighty 0.919 s (medians of seven and two runs,
    /// load average 2.4 to 4.5), so this is the largest multiple of five whose
    /// median is within 0.9 s, which leaves a tenth of a generator meta-test's
    /// 1 s for load and noise.
    static let draws = 175
    /// The attempts allowed per draw: nothing rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))
    /// Two declarations on two lines.
    static let twoLines = "let a = 1\nlet b = 2\n"

    /// Each edit kind on `twoLines` and the bytes it gives.
    static let placements: [(TriviaEdit, String)] = [
        (edit(.spaces, token: 2, amount: 2, span: 1), "let a   = 1\nlet b = 2\n"),
        (edit(.tabs, token: 5), "let a = 1\nlet \tb = 2\n"),
        (edit(.blankLines, token: 5, amount: 2, span: 1), "let a = 1\n\n\nlet b = 2\n"),
        (edit(.lineComment, token: 1, variant: 0), "let a = 1 // note\nlet b = 2\n"),
        (edit(.blockComment, token: 3, variant: 2), "let a = /* x == 1 */1\nlet b = 2\n"),
        (edit(.indent, token: 9, amount: 3, span: 8), "   let a = 1\n   let b = 2\n   "),
        (edit(.lineBreak, token: 7), "let a = 1\nlet b = \n2\n"),
        (edit(.crlfLines, token: 4), "let a = 1\nlet b = 2\r\n"),
        (edit(.crlfFile, token: 0), "let a = 1\r\nlet b = 2\r\n"),
        (edit(.byteOrderMark, token: 0), "\u{FEFF}let a = 1\nlet b = 2\n")
    ]

    /// An edit of `kind` placed by `token`, inserting one, covering one
    /// line, with the first comment.
    static func edit(_ kind: TriviaEdit.Kind, token: Int) -> TriviaEdit {
        TriviaEdit(kind: kind, token: token, amount: 1, span: 1, variant: 0, aim: .anywhere)
    }

    /// An edit of `kind` placed by `token`, inserting `amount`, covering
    /// `span` lines, with the first comment.
    static func edit(_ kind: TriviaEdit.Kind, token: Int, amount: Int, span: Int) -> TriviaEdit {
        TriviaEdit(kind: kind, token: token, amount: amount, span: span, variant: 0, aim: .anywhere)
    }

    /// A comment edit of `kind` placed by `token`, with comment `variant`.
    static func edit(_ kind: TriviaEdit.Kind, token: Int, variant: Int) -> TriviaEdit {
        TriviaEdit(kind: kind, token: token, amount: 1, span: 1, variant: variant, aim: .anywhere)
    }

    /// `text` as a corpus file.
    static func source(_ text: String) throws -> CorpusSource {
        try #require(CorpusSource(path: "Example.swift", text: text, byteOrderMark: false))
    }

    /// `text` as a corpus file, after a byte order mark.
    static func markedSource(_ text: String) throws -> CorpusSource {
        try #require(CorpusSource(path: "Example.swift", text: text, byteOrderMark: true))
    }

    @Test("the corpus is the fixture packages' 123 Swift files, smallest first, two starting with a byte order mark")
    func corpusFiles() {
        let corpus = SourceCorpus.fixtures

        #expect(corpus.count == 123)
        #expect(corpus.map(\.bytes.count).reduce(0, +) == 71_832)
        #expect(corpus.map(\.bytes.count) == corpus.map(\.bytes.count).sorted())
        #expect(corpus.allSatisfy { source in
            let components = source.path.split(separator: "/")
            return components.allSatisfy { $0.hasPrefix(".") == false } && source.path.hasSuffix(".swift")
        })
        #expect(corpus.filter { $0.markLength > 0 }.map(\.path).sorted() == [
            "Coverage/Sources/Probe/Bom.swift", "Index/Sources/IndexCore/Bom.swift"
        ])
        #expect(corpus.allSatisfy { TriviaEditor.edited($0, by: []) == $0.bytes })
        #expect(corpus.allSatisfy { TriviaEditGen.keepsShape([], in: $0) })
    }

    @Test("each edit kind lands where it says, and the reparse keeps it", arguments: Self.placements)
    func editLands(edit: TriviaEdit, expected: String) throws {
        let source = try Self.source(Self.twoLines)

        #expect(TriviaEditor.edited(source, by: [edit]) == Array(expected.utf8))
        #expect(TriviaEditGen.keptIndices(of: [edit], in: source) == [0])
    }

    @Test("a byte order mark edit removes the mark a file starts with, and no edit lands before the mark")
    func markRemoved() throws {
        let source = try Self.markedSource(Self.twoLines)
        let mark = ParsedFileHarness.byteOrderMarkBytes
        let unmarked = TriviaEditor.edited(source, by: [Self.edit(.byteOrderMark, token: 0)])
        let blankFirst = TriviaEditor.edited(source, by: [Self.edit(.blankLines, token: 0)])
        let indented = TriviaEditor.edited(source, by: [Self.edit(.indent, token: 0)])

        #expect(source.markLength == mark.count)
        #expect(unmarked == Array(Self.twoLines.utf8))
        #expect(blankFirst == mark + Array("\n\(Self.twoLines)".utf8))
        #expect(indented == mark + Array(" \(Self.twoLines)".utf8))
    }

    @Test("a line break that makes `(` start a line is refused by the node kinds, the tokens being unchanged")
    func lineBreakRefused() throws {
        let call = try Self.source("f(x)\n")
        let broken = try Self.source("f\n(x)\n")
        let lineBreak = Self.edit(.lineBreak, token: 1)

        #expect(TriviaEditor.edited(call, by: [lineBreak]) == broken.bytes)
        #expect(broken.shape.tokens == call.shape.tokens)
        #expect(broken.shape.nodes != call.shape.nodes)
        #expect(TriviaEditGen.keptIndices(of: [lineBreak], in: call).isEmpty)
    }

    @Test("a CR LF edit across a multi-line string literal is refused, and kept on lines outside it")
    func crlfAcrossLiteralRefused() throws {
        let literal = try Self.source("func banner() -> String {\n    \"\"\"\n    a\n    b\n    \"\"\"\n}\n")
        let plain = try Self.source("func banner() -> String {\n    \"a\\nb\"\n}\n")
        let wholeFile = Self.edit(.crlfFile, token: 0)
        let firstLine = Self.edit(.crlfLines, token: 0)

        #expect(TriviaEditGen.keptIndices(of: [wholeFile], in: literal).isEmpty)
        #expect(TriviaEditGen.keptIndices(of: [wholeFile], in: plain) == [0])
        #expect(TriviaEditGen.keptIndices(of: [firstLine], in: literal) == [0])
        #expect(TriviaEditGen.keptIndices(of: [firstLine, wholeFile], in: literal) == [0])
    }

    @Test("a refused edit among kept ones is bisected out, and the others are applied together")
    func bisection() throws {
        let source = try Self.source("func f() {\n    g(x)\n}\n")
        let edits = [
            Self.edit(.spaces, token: 5, amount: 2, span: 1),
            Self.edit(.lineBreak, token: 6),
            Self.edit(.lineComment, token: 5, variant: 0),
            Self.edit(.blankLines, token: 9)
        ]
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)

        #expect(trivia.keptIndices == [0, 2, 3])
        #expect(trivia.refused == [edits[1]])
        #expect(trivia.edited == Array("func f() {\n      g(x) // note\n\n}\n".utf8))
        #expect(trivia.testDescription == """
            Example.swift: kept [2 spaces before token 5 (2:5); " // note" ending line 2; \
            1 blank lines above line 3], refused [line break before token 6 (2:6)]
            """)
    }

    @Test("a report places each edit by the token and lines it lands on, not by the index drawn")
    func descriptions() throws {
        let source = try Self.markedSource(Self.twoLines)
        let tokens = source.tokenStarts.count
        let described = [
            Self.edit(.blockComment, token: tokens + 5, variant: 2),
            Self.edit(.indent, token: 0, amount: 3, span: 8),
            Self.edit(.crlfLines, token: 5),
            Self.edit(.tabs, token: 1),
            Self.edit(.byteOrderMark, token: 0)
        ].map { TriviaEditor.description(of: $0, in: source) }

        #expect(described == [
            "\"/* x == 1 */\" before token 5 (2:5)", "3 spaces indenting lines 1-3", "line 2 in CR LF",
            "1 tabs before token 1 (1:8)", "byte order mark removed"
        ])
    }

    @Test("the tokens strictly inside key parts and headers are found, each part's first token aside")
    func keyParts() throws {
        let source = try Self.source("""
            #if DEBUG || os(macOS)
            extension Swift.Int where Self: Equatable {
                func scaled<T>(by factor: [T]) throws -> Int { 1 }
                var half: Int { 2 }
                let plain: [Int] = []
            }
            #endif
            #if TRACE
            let traced = 3
            #endif

            """)
        let tokens = try #require(ParsedFileHarness.decoded(source.data)).tree.tokens(viewMode: .sourceAccurate)
        let text = { (indices: [Int]) in
            indices.map { Array(tokens)[$0].text }
        }

        #expect(text(source.headerTokens) == ["||", "os", "(", "macOS", ")", ".", "Int", "Self", ":", "Equatable"])
        #expect(text(source.keyTokens) == [
            "||", "os", "(", "macOS", ")", ".", "Int", "Self", ":", "Equatable", "T", ">", "T", "]", "Int"
        ])
    }

    @Test("an aimed edit lands inside a key part or a header, and on any token in a file without one")
    func aimedEdits() throws {
        let source = try Self.source("extension Swift.Int {\n    func half() -> Int { 2 }\n}\n")
        let plain = try Self.source(Self.twoLines)
        let aimed = { (aim: TriviaEdit.Aim, token: Int) in
            TriviaEdit(kind: .spaces, token: token, amount: 1, span: 1, variant: 0, aim: aim)
        }

        #expect(source.keyTokens == [2, 3, 10] && source.headerTokens == [2, 3])
        #expect(TriviaEditor.tokenIndex(of: aimed(.keyPart, 5), in: source) == 10)
        #expect(TriviaEditor.tokenIndex(of: aimed(.header, 5), in: source) == 3)
        #expect(TriviaEditor.tokenIndex(of: aimed(.anywhere, 5), in: source) == 5)
        #expect(TriviaEditor.tokenIndex(of: aimed(.header, 5), in: plain) == 5)
        #expect(TriviaEditor.tokenIndex(of: Self.edit(.blankLines, token: 5), in: source) == 5)
        #expect(aimed(.keyPart, 5).testDescription == "1 spaces before token 5, aimed inside a key part")
        #expect(TriviaEditGen.headerFiles(in: SourceCorpus.fixtures).count == 4)
    }

    @Test("rotating edits moves each kind along the list, wrapping, and keeps the rest")
    func rotation() {
        let edits = [
            TriviaEdit(kind: .spaces, token: 7, amount: 2, span: 3, variant: 0, aim: .header),
            Self.edit(.byteOrderMark, token: 9)
        ]
        let rotated = TriviaEditGen.rotated(edits, by: 21)

        #expect(rotated.map(\.kind) == [.tabs, .spaces])
        #expect(rotated.map(\.token) == [7, 9])
        #expect(rotated.map(\.amount) == [2, 1])
        #expect(rotated.map(\.span) == [3, 1])
        #expect(rotated.map(\.aim) == [.header, .anywhere])
        #expect(TriviaEditGen.rotated(edits, by: TriviaEditGen.kinds.count) == edits)
    }

    @Test("a hundred and seventy-five cases reach each class an exact number of times")
    func caseClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        let generator = TriviaEditGen.cases(in: SourceCorpus.fixtures)
        for _ in 0..<Self.draws {
            let trivia = try generator.run(using: &random, limit: Self.attempts)
            for label in TriviaEditGen.labels(of: trivia) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a file starting with a byte order mark": 2,
            "a line break refused": 2,
            "an edit kept inside a key part": 77,
            "an edit kept inside an #if condition or extension header": 34,
            "an edit refused": 17,
            "every edit refused": 3,
            "kept: blankLines": 43,
            "kept: blockComment": 49,
            "kept: byteOrderMark": 47,
            "kept: crlfFile": 49,
            "kept: crlfLines": 44,
            "kept: indent": 57,
            "kept: lineBreak": 29,
            "kept: lineComment": 44,
            "kept: spaces": 49,
            "kept: tabs": 40
        ])
    }
}
