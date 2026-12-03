//
//  ResultsFileGen+Occurrences.swift
//  SwiftStatsCoreTests
//
//  P3.6's files with occurrences SwiftMutator never writes: each of the
//  pool's drawn keys keeps its own occurrence, or takes -1 or `Int.min`,
//  which refuse the file where a line holding the key reads (decided
//  2026-12-01). Every line that names a key draws it from the pool, so
//  such keys reach `mutant` lines, `retired` lines and the not-covered
//  lists of headers recording a whole tree, a `projectDelta` or none. The
//  fixed keys keep their occurrences, so keys still meet; P3.4's, P3.5's
//  and P3.7's files draw none of this.
//

import PropertyBased
@testable import SwiftStatsCore

extension ResultsFileGen {
    /// The occurrences below 0 a drawn key takes: the nearest and the
    /// farthest.
    static let negativeOccurrences = [-1, Int.min]
    /// Weight of a drawn key keeping its own occurrence, beside each
    /// negative one (assumed: about one file in two then names one).
    static let keptOccurrenceWeight = 1.0

    /// Weight of a drawn key among the keys a header in P3.6's files
    /// lists, beside the fixed keys together.
    static let listedDrawnWeight = 1.0

    /// A header's not-covered list in P3.6's files: drawn keys more often.
    static let anyNotCovered = Gen.frequency(
        (kindWeight, Gen<Int>.value(in: 0...(fixedKeys.count - 1))),
        (listedDrawnWeight, Gen<Int>.value(in: fixedKeys.count...keyIndices.upperBound))
    )
    .array(of: listedKeys)
    /// A header in any format, P3.6's.
    static let anyHeader = zip(headerSession, anyVersion, tree, listsNotCovered, anyNotCovered, anyHeaderFlaw)
        .map(ResultsLineDraft.HeaderDraft.init)
        .eraseToAny()
    /// The occurrence a drawn key takes in P3.6's files; nil keeps its own.
    static let negativeOccurrence = Gen.frequency(
        (keptOccurrenceWeight, Gen.always(Int?.none).eraseToAny()),
        (kindWeight, Pick.element(of: negativeOccurrences).map { Int?.some($0) }.eraseToAny())
    )

    /// `files`, each with its drawn keys' occurrences drawn again from
    /// `negativeOccurrence`.
    static func negating(_ files: Generator<GeneratedResultsFile, AnySequence<Any>>)
        -> Generator<GeneratedResultsFile, AnySequence<Any>> {
        zip(files, negativeOccurrence.array(of: drawnKeyCount))
            .map { file, occurrences in
                let draft = file.draft
                let drawn = zip(draft.keys.dropFirst(fixedKeys.count), occurrences).map { key, occurrence in
                    occurrence.map { negative in
                        MutantKey(
                            path: key.path,
                            operatorID: key.operatorID,
                            line: key.line,
                            column: key.column,
                            occurrence: negative
                        )
                    } ?? key
                }
                return GeneratedResultsFile(draft: ResultsFileDraft(
                    lines: draft.lines,
                    keys: Array(draft.keys.prefix(fixedKeys.count)) + drawn,
                    crlf: draft.crlf,
                    finalBreak: draft.finalBreak
                ))
            }
            .eraseToAny()
    }
}
