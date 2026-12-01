//
//  TriviaEditGen.swift
//  SwiftStatsCoreTests
//
//  Trivia-only edits of real files, for the identity properties (design
//  §3, §4.2): a corpus file, drawn by its index so a failure shrinks
//  toward the smallest, and one to five edits of whitespace, comments,
//  blank lines, indentation, the byte order mark and line ends
//  (`TriviaEdit`). Whether an edit is trivia only is the reparse's call,
//  not the generator's: all the edits are applied, the bytes decoded and
//  parsed once as a scan does, and the edits are kept when the parse has
//  the original's shape, its tokens and its node kinds (`SyntaxShape`).
//  Only on a mismatch are they bisected: each half is filtered in turn,
//  and the two survivors together are kept when they still keep the
//  shape, else the larger. So `f\n(x)`, whose tokens are `f(x)`'s, is
//  refused by its node kinds, and a CR LF edit across a multi-line string
//  literal, which changes a string segment, by its tokens. Edit kinds are
//  listed simplest first, so a failure shrinks toward spaces. Keys are
//  rendered from a small share of a file's tokens, so an edit drawn
//  evenly over them would hardly ever land inside a key: two in three
//  in-line edits are aimed inside a key part or an enclosing scope's
//  header (`TriviaEdit.Aim`), and half the cases draw their file from
//  those with an `#if` condition or extension header around a member,
//  which only a few fixture files have.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore

/// Generators of trivia-only edits of corpus files.
enum TriviaEditGen {
    /// The edit kinds, simplest first.
    static let kinds: [TriviaEdit.Kind] = [
        .spaces, .tabs, .blankLines, .lineComment, .blockComment, .indent, .lineBreak, .crlfLines, .crlfFile,
        .byteOrderMark
    ]
    /// The largest token index drawn, taken modulo a file's token count
    /// (assumed: past the token count of every fixture file, so the index
    /// falls about evenly over a file's tokens).
    static let largestToken = 65_535
    /// How many edits a case draws (assumed: enough to mix the kinds and
    /// to need a bisection, few enough to read when shrunk; design D7).
    static let editCount = 1...5
    /// How many spaces, tabs or blank lines an edit inserts (assumed).
    static let amounts = 1...4
    /// How many lines a re-indent or a CR LF edit covers (assumed: a body
    /// or two).
    static let spans = 1...8
    /// How many parts a refused list of edits is bisected into.
    static let halves = 2
    /// Where an in-line edit is aimed, simplest first: two in three inside
    /// a key part or a header (design D14: an edit kept inside a key part
    /// then fires in 466 of `IdentityGenTests`' 1,000 cases, enough for
    /// P4.1 to require it in its 100 runs: `(1 - 0.466)^100`, about
    /// 6 * 10^-28; one inside a header fires in 207, about 8 * 10^-11).
    static let aims: [TriviaEdit.Aim] = [.anywhere, .keyPart, .header]
    /// How a case picks its file: 0 from the whole corpus, 1 from the
    /// files with a header token (`headerFiles(in:)`).
    static let fileBranches = 0...1
    /// The comment variants an edit picks from.
    static let variants = 0...(max(TriviaEdit.lineComments.count, TriviaEdit.blockComments.count) - 1)

    /// What the meta-test and P4.1's tally count when the reparse kept an
    /// edit of each kind.
    static let keptLabels = Dictionary(uniqueKeysWithValues: kinds.map { ($0, "kept: \($0)") })
    /// What they count when the reparse refused an edit.
    static let refusedOne = "an edit refused"
    /// What they count when the reparse refused a line break.
    static let refusedBreak = "a line break refused"
    /// What they count when the reparse refused every edit.
    static let refusedAll = "every edit refused"
    /// What they count when the file starts with a byte order mark.
    static let markedFile = "a file starting with a byte order mark"
    /// What they count when an edit kept inserts trivia strictly inside a
    /// key part, which P4.1's key clause needs.
    static let keptInKey = "an edit kept inside a key part"
    /// What they count when an edit kept inserts trivia strictly inside an
    /// `#if` condition or an extension header.
    static let keptInHeader = "an edit kept inside an #if condition or extension header"

    /// One edit.
    static let edit = zip(
        Pick.element(of: kinds),
        Gen<Int>.value(in: 0...largestToken),
        Gen<Int>.value(in: amounts),
        Gen<Int>.value(in: spans),
        Gen<Int>.value(in: variants),
        Pick.element(of: aims)
    )
    .map { kind, token, amount, span, variant, aim in
        TriviaEdit(kind: kind, token: token, amount: amount, span: span, variant: variant, aim: aim)
    }

    /// The indices of the files of `corpus` with a token strictly inside an
    /// `#if` condition or an extension header around a member, in order.
    static func headerFiles(in corpus: [CorpusSource]) -> [Int] {
        corpus.indices.filter { corpus[$0].headerTokens.isEmpty == false }
    }

    /// A file of `corpus`, which must not be empty, and the edits drawn
    /// for it, filtered by the reparse: in half the cases (when any has
    /// one), a file with a header token, else any file.
    static func cases(in corpus: [CorpusSource]) -> Generator<TriviaCase, AnySequence<Any>> {
        let headed = headerFiles(in: corpus)
        return zip(Gen<Int>.value(in: fileBranches), Gen<Int>.value(in: corpus.indices), edit.array(of: editCount))
            .map { branch, drawn, edits in
                let index = branch == 0 || headed.isEmpty ? drawn : headed[drawn % headed.count]
                return TriviaCase(source: corpus[index], fileIndex: index, drawn: edits)
            }
            .eraseToAny()
    }

    /// `edits` with each edit's kind moved `offset` places along `kinds`,
    /// wrapping, and nothing else changed: a walk that edits the file at
    /// index `offset` with them spreads every kind over its files.
    static func rotated(_ edits: [TriviaEdit], by offset: Int) -> [TriviaEdit] {
        edits.map { edit in
            let place = kinds.firstIndex(of: edit.kind) ?? 0
            return TriviaEdit(
                kind: kinds[(place + offset % kinds.count) % kinds.count],
                token: edit.token,
                amount: edit.amount,
                span: edit.span,
                variant: edit.variant,
                aim: edit.aim
            )
        }
    }

    /// Whether `source`'s bytes with `edits` applied decode as a scan
    /// decodes them and parse to `source`'s shape.
    static func keepsShape(_ edits: [TriviaEdit], in source: CorpusSource) -> Bool {
        let bytes = TriviaEditor.edited(source, by: edits)
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: source.path) else {
            return false
        }
        return SyntaxShape(of: file.tree) == source.shape
    }

    /// The indices of the edits of `edits` the reparse keeps in `source`,
    /// in order: all of them when together they keep its shape; otherwise
    /// those each half keeps, together when they still keep it, else the
    /// larger half's (the first on a tie). Every set returned keeps the
    /// shape.
    static func keptIndices(of edits: [TriviaEdit], in source: CorpusSource) -> [Int] {
        keptIndices(Array(edits.indices), of: edits, in: source)
    }

    /// The indices among `indices` of the edits of `edits` the reparse
    /// keeps in `source`, as `keptIndices(of:in:)` says.
    static func keptIndices(_ indices: [Int], of edits: [TriviaEdit], in source: CorpusSource) -> [Int] {
        guard indices.isEmpty == false else {
            return []
        }
        if keepsShape(indices.map { edits[$0] }, in: source) {
            return indices
        }
        guard indices.count > 1 else {
            return []
        }
        let middle = indices.count / halves
        let first = keptIndices(Array(indices[..<middle]), of: edits, in: source)
        let second = keptIndices(Array(indices[middle...]), of: edits, in: source)
        if first.isEmpty || second.isEmpty {
            return first + second
        }
        if keepsShape((first + second).map { edits[$0] }, in: source) {
            return first + second
        }
        return first.count >= second.count ? first : second
    }

    /// The classes `trivia` falls in, for P4.1's tally and the meta-test:
    /// each kind of edit kept, an edit, a line break or every edit
    /// refused, a file starting with a byte order mark, and an edit kept
    /// inside a key part or a header.
    static func labels(of trivia: TriviaCase) -> [String] {
        let refused = trivia.refused
        var labels = Set(trivia.kept.compactMap { keptLabels[$0.kind] })
        if refused.isEmpty == false {
            labels.insert(refusedOne)
        }
        if refused.contains(where: { $0.kind == .lineBreak }) {
            labels.insert(refusedBreak)
        }
        if trivia.keptIndices.isEmpty {
            labels.insert(refusedAll)
        }
        if trivia.hasByteOrderMark {
            labels.insert(markedFile)
        }
        if trivia.keptInKey {
            labels.insert(keptInKey)
        }
        if trivia.keptInHeader {
            labels.insert(keptInHeader)
        }
        return labels.sorted()
    }
}
