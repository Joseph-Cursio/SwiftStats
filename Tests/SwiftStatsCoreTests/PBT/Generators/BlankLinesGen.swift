//
//  BlankLinesGen.swift
//  SwiftStatsCoreTests
//
//  Blank lines inserted above one line of a real file, for P4.2 (design
//  §4.2): a corpus file, drawn by its index, and one blank lines edit
//  (`TriviaEdit.Kind.blankLines`): one to four line feeds at the start of
//  a token's line, so above line L. The reparse filters it as it filters
//  P4.1's edits (`TriviaEditGen.keptIndices(of:in:)`): line feeds at the
//  start of a line inside a multi-line string literal change a segment,
//  so the edit is refused there and the file is left as it was.
//

import PropertyBased

/// Generators of blank lines inserted above one line of a corpus file.
enum BlankLinesGen {
    /// What the meta-test and P4.2's tally count when the reparse kept the
    /// blank lines.
    static let kept = "blank lines kept"
    /// What they count when it refused them.
    static let refused = "blank lines refused"
    /// What they count when the blank lines go above line 1 of a file
    /// starting with a byte order mark, whose line-1 columns count it.
    static let aboveMarkedLine = "blank lines above a marked line 1"

    /// A file of `corpus`, which must not be empty, and blank lines drawn
    /// for it, filtered by the reparse.
    static func cases(in corpus: [CorpusSource]) -> Generator<TriviaCase, AnySequence<Any>> {
        zip(
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: 0...TriviaEditGen.largestToken),
            Gen<Int>.value(in: TriviaEditGen.amounts)
        )
        .map { index, token, amount in
            let edit = TriviaEdit(kind: .blankLines, token: token, amount: amount, span: 1, variant: 0, aim: .anywhere)
            return TriviaCase(source: corpus[index], fileIndex: index, drawn: [edit])
        }
        .eraseToAny()
    }

    /// The line, from 1, that `trivia`'s blank lines go above in `source`,
    /// its file.
    static func line(of trivia: TriviaCase, in source: CorpusSource) -> Int {
        guard let edit = trivia.drawn.first else {
            return 1
        }
        return TriviaEditor.anchor(of: edit, in: source).line + 1
    }

    /// How many blank lines `trivia` inserted: the amount drawn when the
    /// reparse kept the edit, else none.
    static func added(by trivia: TriviaCase) -> Int {
        trivia.kept.first?.amount ?? 0
    }

    /// The classes `trivia`, whose file is `source`, falls in, for the
    /// meta-test and P4.2's tally: whether the reparse kept the blank
    /// lines, and whether they go above a marked line 1.
    static func labels(of trivia: TriviaCase, in source: CorpusSource) -> [String] {
        var labels = [trivia.kept.isEmpty ? refused : kept]
        if trivia.kept.isEmpty == false, trivia.hasByteOrderMark, line(of: trivia, in: source) == 1 {
            labels.append(aboveMarkedLine)
        }
        return labels.sorted()
    }
}
