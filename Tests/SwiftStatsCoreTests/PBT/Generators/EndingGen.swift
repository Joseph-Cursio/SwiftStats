//
//  EndingGen.swift
//  SwiftStatsCoreTests
//
//  A real file, the file converted to CR LF and to lone CRs, and a diff
//  of it, for P4.8 (design §4.2, B5, B6, decision U9): a corpus file,
//  drawn by its index so a failure shrinks toward the smallest (a quarter
//  of the time among the files whose function-like braces enclose three
//  distinct lines, which may have body lines, a quarter among those whose
//  such braces also enclose a line comment, and a quarter among those
//  whose such braces enclose exactly three; and then, two times in three,
//  cut after the line closing one of those braces, with no line break
//  after it), and one to four hunks (`EndingRun`), each after a gap of
//  unchanged lines, removing up to three of the file's lines and adding
//  up to two. The hunks are laid on the file's lines in order, at least
//  one unchanged line apart, as a zero-context diff separates them; a
//  hunk that would start past the file's last line is left out, but the
//  first is kept, moved onto the file. A hunk that would change nothing
//  adds one line. The whole file is converted: every fixture's lines end
//  in LF, and the fixtures hold no multi-line string literal, so P4.8's
//  examples carry that class.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of corpus files converted to CR LF, and diffs of them.
enum EndingGen {
    /// How many hunks a case draws (assumed: enough for a CR-ended line
    /// before a later hunk most of the time; design D7).
    static let runCount = 1...4
    /// How many unchanged lines lie before a hunk (assumed: a few, so
    /// several hunks fit in most fixture files, which are short).
    static let gaps = 0...6
    /// How many lines a hunk removes (assumed: 0, an addition alone, to a
    /// few).
    static let removals = 0...3
    /// How many lines a hunk adds (assumed).
    static let additions = 0...2
    /// What an added line that replaces a removed one appends to it.
    static let addedSuffix = " // pbt"
    /// The fewest lines from a `{` to its `}` for the pair to enclose
    /// three lines, as many as a body needs for line hashes
    /// (`HistoryParser.minimumSimilarLines`).
    static let bodySpan = HistoryParser.minimumSimilarLines + 1
    /// The draws, out of `branchDraws`, that take a file with a brace pair
    /// spanning `bodySpan` lines (assumed: three in four, so P4.8 reaches
    /// a file with body lines often enough to require it in its 100 runs,
    /// design D14; about a third of the fixture files have body lines).
    static let bodiedDraws = 1...3
    /// The draws, out of `branchDraws`, that take a file with such a brace
    /// pair enclosing a line comment (assumed: one in four, so a run
    /// reaches a body holding a line comment, as calibration needed for
    /// `HistoryParser` 96:43; few fixture bodies hold one). The class
    /// fires in 289 of `EndingGenTests`' 1,000 cases, enough for P4.8 to
    /// require it in its 100 runs (design D14), not in 25.
    static let commentedDraws = 2...2
    /// The draws, out of `branchDraws`, that take a file with such a brace
    /// pair enclosing exactly `HistoryParser.minimumSimilarLines` distinct
    /// lines (assumed: one in four, so a run reaches a body of exactly
    /// that many, as calibration needed for `HistoryParser` 77:29). The
    /// class fires in 301 of `EndingGenTests`' 1,000 cases, enough for
    /// P4.8 to require it in its 100 runs (design D14), not in 25.
    static let leanDraws = 3...3
    /// The draws a branch is chosen from: 0 takes any file.
    static let branchDraws = 0...3
    /// The draws, out of `cutDraws`, that cut a file taken for its braces
    /// after one of its closing lines (assumed: two in three, half of all
    /// cases, so a run of 100 reaches a body on a last line with no
    /// line break after it, design D14).
    static let cutChoices = 1...2
    /// The draws a cut is chosen from: 0 keeps the whole file.
    static let cutDraws = 0...2

    /// The keywords that make the next `{` a type's or an extension's.
    static let typeKeywords: Set<TokenKind> = [
        .keyword(.struct), .keyword(.class), .keyword(.enum), .keyword(.actor), .keyword(.protocol),
        .keyword(.extension)
    ]

    /// What the meta-test and P4.8's tally count when the diff has two
    /// hunks or more of the file, so a CR-ended changed line comes before
    /// a hunk header of the same file.
    static let severalHunks = "several hunks of the file"
    /// What they count when a hunk of the file removes no line.
    static let additionOnly = "a hunk adding lines alone"
    /// What they count when a hunk of the file removes several lines.
    static let severalRemoved = "a hunk removing several lines"
    /// What they count when a hunk of the file removes its last line.
    static let lastLine = "a hunk removing the file's last line"
    /// What they count when the file is cut after a closing line, so its
    /// last line has no line break after it.
    static let cutFile = "a file cut after a closing line"
    /// The text that starts a line comment.
    static let lineComment = "//"

    /// One hunk's decisions.
    static let run = zip(Gen<Int>.value(in: gaps), Gen<Int>.value(in: removals), Gen<Int>.value(in: additions))
        .map { gap, removed, added in
            EndingRun(gap: gap, removed: removed, added: added)
        }

    /// A file of `corpus`, which must not be empty, and a diff of it: as
    /// `branchDraws` says, a file that `spans(of:)` finds braces in, when
    /// any has them, or one whose braces also enclose a line comment
    /// (`holdsComment(_:in:)`), or exactly as many distinct lines as a body
    /// needs (`holdsLeanBody(_:in:)`), when any does; and then, as `cutDraws`
    /// says, the file cut after one of those braces' closing lines, drawn
    /// by its place so it shrinks toward the first.
    static func cases(in corpus: [CorpusSource]) -> Generator<EndingCase, AnySequence<Any>> {
        let found = corpus.indices.map { (file: $0, spans: spans(of: corpus[$0])) }
            .filter { $0.spans.isEmpty == false }
        let bodies = found.isEmpty ? corpus.indices.map { (file: $0, spans: [(open: Int, close: Int)]()) } : found
        let withComments = bodies.filter { holdsComment(corpus[$0.file], in: $0.spans) }
        let commented = withComments.isEmpty ? bodies : withComments
        let withLeanBodies = bodies.filter { holdsLeanBody(corpus[$0.file], in: $0.spans) }
        let lean = withLeanBodies.isEmpty ? bodies : withLeanBodies
        let mostSpans = max(1, bodies.map(\.spans.count).max() ?? 1)
        return zip(
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: bodies.indices),
            Gen<Int>.value(in: commented.indices),
            Gen<Int>.value(in: lean.indices),
            Gen<Int>.value(in: branchDraws),
            Gen<Int>.value(in: cutDraws),
            Gen<Int>.value(in: 0...(mostSpans - 1)),
            run.array(of: runCount)
        )
        .map { index, bodyIndex, commentIndex, leanIndex, branch, cutDraw, cutPlace, runs in
            guard bodiedDraws.contains(branch) else {
                return EndingCase(source: corpus[index], fileIndex: index, cut: nil, runs: runs)
            }
            let body = commentedDraws.contains(branch)
                ? commented[commentIndex]
                : leanDraws.contains(branch) ? lean[leanIndex] : bodies[bodyIndex]
            let cuts = cutChoices.contains(cutDraw) && body.spans.isEmpty == false
            let cut = cuts ? body.spans[cutPlace % body.spans.count].close : nil
            return EndingCase(source: corpus[body.file], fileIndex: body.file, cut: cut, runs: runs)
        }
        .eraseToAny()
    }

    /// The indices of the files of `corpus` that `spans(of:)` finds braces
    /// in, in order.
    static func bodied(in corpus: [CorpusSource]) -> [Int] {
        corpus.indices.filter { spans(of: corpus[$0]).isEmpty == false }
    }

    /// The line indices, from 0, of each `{` of `source` and its `}` at
    /// least `bodySpan` lines after it, the lines between them holding at
    /// least `HistoryParser.minimumSimilarLines` distinct ones that aren't
    /// blank or a line comment, in the order the `}`s come: a cheap filter
    /// for braces that may hold body lines, read from the file's tokens and
    /// bytes alone, without collecting. A `{` with a type's keyword since
    /// the last brace opens a type's members, which hold no body lines of
    /// their own, so it doesn't count.
    static func spans(of source: CorpusSource) -> [(open: Int, close: Int)] {
        let present = source.shape.tokens.filter { $0.presence == .present }
        var opened: [(line: Int, isType: Bool)] = []
        var typeSeen = false
        var found: [(open: Int, close: Int)] = []
        for (token, start) in zip(present, source.tokenStarts) {
            if typeKeywords.contains(token.kind) {
                typeSeen = true
            } else if token.kind == .leftBrace {
                opened.append((source.lineIndex(at: start), typeSeen))
                typeSeen = false
            } else if token.kind == .rightBrace {
                typeSeen = false
                let close = source.lineIndex(at: start)
                if let open = opened.popLast(), open.isType == false, encloses(source, from: open.line, to: close) {
                    found.append((open.line, close))
                }
            }
        }
        return found
    }

    /// Whether a line strictly inside one of `spans` of `source`, trimmed,
    /// starts a line comment.
    static func holdsComment(_ source: CorpusSource, in spans: [(open: Int, close: Int)]) -> Bool {
        spans.contains { span in
            ((span.open + 1)..<span.close).contains { index in
                text(ofLine: index, in: source).hasPrefix(lineComment)
            }
        }
    }

    /// Whether one of `spans` of `source` encloses exactly
    /// `HistoryParser.minimumSimilarLines` distinct lines that aren't blank
    /// or a line comment.
    static func holdsLeanBody(_ source: CorpusSource, in spans: [(open: Int, close: Int)]) -> Bool {
        spans.contains { bodyTexts(of: source, from: $0.open, to: $0.close).count == HistoryParser.minimumSimilarLines }
    }

    /// The distinct lines of `source` strictly between the line indices
    /// `open` and `close`, trimmed, that aren't blank or a line comment.
    static func bodyTexts(of source: CorpusSource, from open: Int, to close: Int) -> Set<String> {
        let texts = ((open + 1)..<close).map { text(ofLine: $0, in: source) }
        return Set(texts.filter { $0.isEmpty == false && $0.hasPrefix(lineComment) == false })
    }

    /// The line at index `index` of `source`, from 0, trimmed of spaces
    /// and tabs.
    static func text(ofLine index: Int, in source: CorpusSource) -> String {
        let bytes = source.bytes[source.lineStarts[index]..<source.lineEnds[index]]
        return (String(bytes: bytes, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// Whether the lines of `source` strictly between the line indices
    /// `open` and `close` hold at least `HistoryParser.minimumSimilarLines`
    /// distinct ones, trimmed, that aren't blank or a line comment.
    static func encloses(_ source: CorpusSource, from open: Int, to close: Int) -> Bool {
        guard close - open >= bodySpan else {
            return false
        }
        return bodyTexts(of: source, from: open, to: close).count >= HistoryParser.minimumSimilarLines
    }

    /// `bytes` with every line break a lone CR: each LF that has no CR
    /// before it made a CR, and each CR LF's LF dropped.
    static func carriageReturns(_ bytes: [UInt8]) -> [UInt8] {
        var converted: [UInt8] = []
        var previous: UInt8?
        for byte in bytes {
            if byte != CorpusSource.lineFeed {
                converted.append(byte)
            } else if previous != CorpusSource.carriageReturn {
                converted.append(CorpusSource.carriageReturn)
            }
            previous = byte
        }
        return converted
    }

    /// `bytes` with a CR put before every LF that has none.
    static func crlf(_ bytes: [UInt8]) -> [UInt8] {
        var converted: [UInt8] = []
        var previous: UInt8?
        for byte in bytes {
            if byte == CorpusSource.lineFeed, previous != CorpusSource.carriageReturn {
                converted.append(CorpusSource.carriageReturn)
            }
            converted.append(byte)
            previous = byte
        }
        return converted
    }

    /// The lines of `source` as git counts them: an LF ends each, and a
    /// file ending in LF has no empty line after it.
    static func lineCount(of source: CorpusSource) -> Int {
        source.lineStarts.count - (source.bytes.last == CorpusSource.lineFeed ? 1 : 0)
    }

    /// The bytes of line `line` of `source`, from 1, without its break.
    static func line(_ line: Int, of source: CorpusSource) -> [UInt8] {
        Array(source.bytes[source.lineStarts[line - 1]..<source.lineEnds[line - 1]])
    }

    /// The hunks `runs` place on `lines`, a file's lines as git counts
    /// them, in order: each starts its gap after the previous hunk's last
    /// removed line and one more (or at the file's first line plus its
    /// gap) and removes as many of the following lines as it draws and the
    /// file has; one that would start past the last line is left out, but
    /// the first is moved onto the file. An added line follows the removed
    /// line it replaces, with `addedSuffix`, or is a new declaration.
    static func hunks(of lines: [[UInt8]], runs: [EndingRun]) -> [DiffHunkDraft] {
        let count = max(1, lines.count)
        var hunks: [DiffHunkDraft] = []
        var next = 1
        var shift = 0
        for (index, drawn) in runs.enumerated() {
            let start = index == 0 ? min(next + drawn.gap, count) : next + drawn.gap
            guard start <= count else {
                break
            }
            let removedLines = (start..<min(start + drawn.removed, lines.count + 1)).map { lines[$0 - 1] }
            let added = removedLines.isEmpty && drawn.added == 0 ? 1 : drawn.added
            let addedLines = (0..<added).map { place in
                place < removedLines.count
                    ? removedLines[place] + Array(addedSuffix.utf8)
                    : Array("let pbtAdded\(index)x\(place) = \(place)".utf8)
            }
            hunks.append(DiffHunkDraft(
                start: start,
                count: removedLines.count,
                writesOne: false,
                newStart: start + shift,
                newCount: added,
                context: nil,
                removed: removedLines,
                added: addedLines
            ))
            shift += added - removedLines.count
            next = start + removedLines.count + 1
        }
        return hunks
    }

    /// The classes `ending` falls in, for the meta-test and P4.8's tally.
    static func labels(of ending: EndingCase) -> [String] {
        let lineCount = ending.lines.count
        let classes = [
            (ending.hunks.count > 1, severalHunks),
            (ending.hunks.contains { $0.count < 1 }, additionOnly),
            (ending.hunks.contains { $0.count > 1 }, severalRemoved),
            (ending.hunks.contains { $0.count >= 1 && $0.start + $0.count - 1 == lineCount }, lastLine),
            (ending.cut != nil, cutFile)
        ]
        return classes.filter(\.0).map(\.1)
    }
}
