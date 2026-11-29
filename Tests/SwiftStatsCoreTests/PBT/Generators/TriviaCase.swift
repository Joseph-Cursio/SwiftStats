//
//  TriviaCase.swift
//  SwiftStatsCoreTests
//
//  P4.1's input: a corpus file, the trivia edits drawn for it, the ones
//  the reparse kept (`TriviaEditGen.keptIndices(of:in:)`), and the file's
//  bytes with the kept edits applied; built once, when drawn. A failure
//  report names the file and lists the kept and the refused edits, each
//  where it lands in the file (its token's index, line and column, or its
//  lines), not by the token index drawn, which is taken modulo the file's
//  token count. It also says whether a kept edit inserts trivia strictly
//  inside a key part, or inside an `#if` condition or extension header,
//  wherever its aim placed it.
//

import Testing

/// A corpus file and the trivia edits drawn for it.
struct TriviaCase: Sendable, CustomTestStringConvertible {
    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// Whether the file's bytes start with a byte order mark.
    let hasByteOrderMark: Bool
    /// The edits drawn, in order.
    let drawn: [TriviaEdit]
    /// The indices in `drawn` of the edits the reparse kept, in order.
    let keptIndices: [Int]
    /// The file's bytes with the kept edits applied.
    let edited: [UInt8]
    /// The kept edits, each where it lands in the file, in order.
    let keptText: String
    /// The refused edits, each where it lands in the file, in order.
    let refusedText: String
    /// Whether a kept edit inserts before a token strictly inside a key
    /// part (`CorpusSource.keyTokens`).
    let keptInKey: Bool
    /// Whether a kept edit inserts before a token strictly inside an `#if`
    /// condition or an extension header (`CorpusSource.headerTokens`).
    let keptInHeader: Bool

    /// The edits the reparse kept, in order.
    var kept: [TriviaEdit] {
        keptIndices.map { drawn[$0] }
    }

    /// The edits the reparse refused, in order.
    var refused: [TriviaEdit] {
        let keptSet = Set(keptIndices)
        return drawn.indices.filter { keptSet.contains($0) == false }.map { drawn[$0] }
    }

    /// The file, then the kept and the refused edits, each where it lands.
    var testDescription: String {
        "\(path): kept [\(keptText)], refused [\(refusedText)]"
    }

    /// The case of `source`, at `fileIndex` in its corpus, with `drawn`
    /// edited in as far as the reparse keeps them.
    init(source: CorpusSource, fileIndex: Int, drawn: [TriviaEdit]) {
        let indices = TriviaEditGen.keptIndices(of: drawn, in: source)
        self.fileIndex = fileIndex
        path = source.path
        hasByteOrderMark = source.markLength > 0
        self.drawn = drawn
        keptIndices = indices
        edited = TriviaEditor.edited(source, by: indices.map { drawn[$0] })
        let keptSet = Set(indices)
        let described = drawn.map { TriviaEditor.description(of: $0, in: source) }
        keptText = indices.map { described[$0] }.joined(separator: "; ")
        let refusedIndices = drawn.indices.filter { keptSet.contains($0) == false }
        refusedText = refusedIndices.map { described[$0] }.joined(separator: "; ")
        let inLine = indices.map { drawn[$0] }.filter(\.isInLine)
        let placed = Set(inLine.map { TriviaEditor.tokenIndex(of: $0, in: source) })
        keptInKey = placed.isDisjoint(with: source.keyTokens) == false
        keptInHeader = placed.isDisjoint(with: source.headerTokens) == false
    }
}
