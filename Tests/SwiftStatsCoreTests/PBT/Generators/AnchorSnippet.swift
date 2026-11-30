//
//  AnchorSnippet.swift
//  SwiftStatsCoreTests
//
//  P6.5's input (design §4.3): lines of simple tokens (`let`, names,
//  `=`, integers and operators, some names and operators several UTF-8
//  bytes long) with trivia between them (spaces, tabs, block comments)
//  and after them (line comments), built from `AnchorLineDraft`s; and
//  which columns of each line each token's text spans. Every token is
//  set apart by trivia, so the parser reads each as drawn (the
//  generator's meta-test checks it). A continuation drawn before any
//  statement is a statement, and a snippet of comments and blank lines
//  has its first line made a statement, so every snippet holds a token.
//  The snippet is laid out as a file's bytes by an `AnchorLayout`, and
//  the points it is anchored at are derived per layout, not drawn, all at
//  a scalar's first byte (design B22: SwiftMutator writes columns there):
//  the first and last scalar of every token and of every run of trivia,
//  and every scalar of several bytes (the other points of a run of trivia
//  lie between the same tokens as its first, so share its anchors, and a
//  token's other points are their own anchors, as its first is; leaving
//  them out halves the anchoring, the property's main cost); then the
//  column of each line's break or of the file's end, the first column
//  past the break (past both bytes of a CR LF, so no point lies inside
//  one, design B15), line 0, column 0, and the line after the file's
//  last.
//

@testable import SwiftStatsCore
import Testing

/// Lines of simple tokens, to anchor points of.
struct AnchorSnippet: Sendable, CustomTestStringConvertible {
    /// What each line holds, after a continuation before any statement is
    /// made a statement.
    let kinds: [AnchorLineDraft.Kind]
    /// Each line's text, without its break.
    let texts: [String]
    /// The columns each line's tokens span, from line 1: each from its
    /// first byte's column to the column past its last byte.
    let tokens: [[Range<Int>]]

    /// The lines, each quoted, in ASCII.
    var testDescription: String {
        PBTTrace.ascii(texts.map { "\"\($0)\"" }.joined(separator: ", "))
    }

    /// Each line's bytes, without its break.
    var lines: [[UInt8]] {
        texts.map { Array($0.utf8) }
    }

    /// The snippet of `kinds`, `texts` and `tokens` as given, for examples.
    init(kinds: [AnchorLineDraft.Kind], texts: [String], tokens: [[Range<Int>]]) {
        self.kinds = kinds
        self.texts = texts
        self.tokens = tokens
    }

    /// The snippet `drafts` describe, built as the header says.
    init(drafts: [AnchorLineDraft]) {
        var drawn: [AnchorLineDraft.Kind] = []
        for draft in drafts {
            let stated = drawn.contains(.statement)
            drawn.append(draft.kind == .continuation && stated == false ? .statement : draft.kind)
        }
        if drawn.contains(.statement) == false, drawn.isEmpty == false {
            drawn[0] = .statement
        }
        let built = zip(drafts, drawn).map { draft, kind in Self.line(draft, kind: kind) }
        kinds = drawn
        texts = built.map(\.text)
        tokens = built.map(\.tokens)
    }

    /// The words of a line of `kind` that `draft` describes, in order.
    static func words(of draft: AnchorLineDraft, kind: AnchorLineDraft.Kind) -> [String] {
        let operands = draft.operands.map { AnchorGen.operands[$0] }
        let operators = draft.operators.map { AnchorGen.operators[$0] }
        switch kind {
        case .blank, .comment:
            return []
        case .continuation:
            return operands.indices.flatMap { [operators[$0], operands[$0]] }
        case .statement:
            let rest = operands.indices.dropFirst().flatMap { [operators[$0 - 1], operands[$0]] }
            return ["let", AnchorGen.names[draft.name], "=", operands[0]] + rest
        }
    }

    /// The text of a line of `kind` that `draft` describes, and the columns
    /// its tokens span.
    static func line(_ draft: AnchorLineDraft, kind: AnchorLineDraft.Kind) -> (text: String, tokens: [Range<Int>]) {
        var text = AnchorGen.indents[draft.indent]
        if kind == .comment {
            return (text + AnchorGen.comments[draft.comment], [])
        }
        var spans: [Range<Int>] = []
        for (place, word) in words(of: draft, kind: kind).enumerated() {
            if place > 0 {
                text += AnchorGen.gaps[draft.gaps[(place - 1) % draft.gaps.count]]
            }
            let start = text.utf8.count + 1
            text += word
            spans.append(start..<(text.utf8.count + 1))
        }
        return (kind == .blank ? text : text + AnchorGen.tails[draft.tail], spans)
    }

    /// The bytes of a line that the columns `columns` span.
    static func byteRange(of columns: Range<Int>) -> Range<Int> {
        (columns.lowerBound - 1)..<(columns.upperBound - 1)
    }

    /// The snippet's bytes laid out as `layout` says.
    func bytes(in layout: AnchorLayout) -> [UInt8] {
        var bytes = layout.byteOrderMark ? ByteAnchor.byteOrderMark : []
        for (index, line) in lines.enumerated() {
            bytes += line
            if index < lines.count - 1 || layout.trailingBreak {
                bytes += layout.lineBreak(after: index)
            }
        }
        return bytes
    }

    /// The points anchored in `layout`, SwiftMutator's (no byte order mark
    /// counted), as the header says: by line, then column, then the ones
    /// outside the file.
    func points(in layout: AnchorLayout) -> [SourcePosition] {
        var points: [SourcePosition] = []
        for (index, line) in lines.enumerated() {
            let columns = (anchoredStarts(ofLine: index) + [line.count]).map { $0 + 1 }
            points += columns.map { SourcePosition(line: index + 1, column: $0) }
            let breakLength = index < lines.count - 1 || layout.trailingBreak ? layout.lineBreak(after: index).count : 0
            points.append(SourcePosition(line: index + 1, column: line.count + max(1, breakLength) + 1))
        }
        let fileLines = lines.count + (layout.trailingBreak ? 1 : 0)
        if layout.trailingBreak {
            points += [1, 1 + 1].map { SourcePosition(line: fileLines, column: $0) }
        }
        return points + [
            SourcePosition(line: 0, column: 1),
            SourcePosition(line: 1, column: 0),
            SourcePosition(line: fileLines + 1, column: 1)
        ]
    }

    /// The offsets in line `index` (from 0) of the scalars a layout
    /// anchors points at: the first and last scalar of each token and of
    /// each run of trivia between, before or after them, and every scalar
    /// of several bytes. Every other point of a run of trivia lies between
    /// the same two tokens as its run's first, so has its anchors, and
    /// every other point of a token is its own anchor, as its first is.
    func anchoredStarts(ofLine index: Int) -> [Int] {
        let line = lines[index]
        let starts = line.indices.filter { line[$0] & ByteAnchor.continuationMask != ByteAnchor.continuationBits }
        let inToken = starts.map { holdsToken(line: index + 1, column: $0 + 1) }
        return starts.indices.filter { place in
            let opens = place == 0 || inToken[place - 1] != inToken[place]
            let closes = place == starts.count - 1 || inToken[place + 1] != inToken[place]
            // A scalar's first byte with both high bits set starts a
            // scalar of several bytes.
            return opens || closes || line[starts[place]] >= ByteAnchor.continuationMask
        }
        .map { starts[$0] }
    }

    /// Whether SwiftMutator's (`line`, `column`) lies in a token's text.
    func holdsToken(line: Int, column: Int) -> Bool {
        tokens.indices.contains(line - 1) && tokens[line - 1].contains { $0.contains(column) }
    }
}
