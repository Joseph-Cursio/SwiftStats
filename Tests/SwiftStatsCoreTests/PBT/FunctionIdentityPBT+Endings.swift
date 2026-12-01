//
//  FunctionIdentityPBT+Endings.swift
//  SwiftStatsCoreTests
//
//  P4.8 (design B5, B6, decision U9): converting a real file's lines to
//  CR LF changes neither the body lines history reads from it
//  (`HistoryParser`, through `parseAll`, which decodes the bytes as
//  history does) nor the hunks divergent clones reads from a diff of it
//  (`GitChanges.hunks(inDiff:packagePath:)`, the file's changed lines
//  ending in CR LF as git writes them). Its check, its classes and the
//  property; its examples and meta-test are in
//  `FunctionIdentityPBT+EndingExamples`.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.8: a file converted to CR LF.
extension FunctionIdentityPBT {
    /// What a file's body lines are: each record's line hashes, by key.
    typealias BodyLines = [String: [UInt64]]

    /// What P4.8's tally counts when the file has body lines, the
    /// antecedent of its history clause: in 59 of `EndingGenTests`'s 100
    /// cases (design D14: `(1 - 0.59)^25`, about 2 * 10^-10, is the chance
    /// a run of 25 misses it). Several hunks of the file, which P4.8 also
    /// requires, come in 55 (`(1 - 0.55)^25`, about 2 * 10^-9).
    static let withBodyLines = "a file with body lines"
    /// The blob P4.8 hands history its bytes under.
    static let endingBlob = "pbt"

    /// A function of four body lines, then a type, for P4.8's examples.
    static let endingSource = """
        func total() -> Int {
            let first = 1
            let second = 2
            return first + second
        }
        struct Shelf {
            var count = 0
        }

        """

    /// The file at `path` as history asks for a version of it, under
    /// `endingBlob`: in a test target when a component of its path is
    /// `Tests`.
    static func endingFile(at path: String) -> WantedFile {
        let isTest = path.split(separator: "/").contains("Tests")
        return WantedFile(blob: endingBlob, path: path, module: ParsedFileHarness.module, isTest: isTest)
    }

    /// The body lines of `file` in `parsed`, what `HistoryParser.parseAll`
    /// gave for it; nil when it gave nothing, as for bytes that aren't
    /// UTF-8.
    static func bodyLines(of file: WantedFile, in parsed: [String: HistoryFile]) -> BodyLines? {
        parsed[file.blob + "\u{0}" + file.path]?.lines
    }

    /// The body lines history reads from `bytes`, the file at `path`,
    /// decoded and parsed as history does (`HistoryParser.parseAll`), for
    /// the generator's meta-test; nil when the bytes aren't UTF-8.
    static func historyLines(_ bytes: [UInt8], path: String) -> BodyLines? {
        let file = endingFile(at: path)
        return bodyLines(of: file, in: HistoryParser.parseAll([file], contents: [endingBlob: Data(bytes)]))
    }

    /// Whether converting `ending`'s file to CR LF keeps what history and
    /// divergent clones read from it: `lines`, the body lines of the file
    /// as stored and converted, are equal key for key, and `hunks`, the
    /// hunks read from its diff with LF and with CR LF changed lines, are
    /// equal. Records an issue for each law that fails.
    static func checkEndings(
        _ ending: EndingCase,
        lines: (lineFeed: BodyLines, crlf: BodyLines),
        hunks: (lineFeed: [String: [DiffHunk]], crlf: [String: [DiffHunk]])
    ) -> Bool {
        let keys = Set(lines.lineFeed.keys).union(lines.crlf.keys)
        let changed = keys.filter { lines.lineFeed[$0] != lines.crlf[$0] }.sorted().map { key in
            "\(key): \(lines.lineFeed[key]?.count ?? 0) hashes to \(lines.crlf[key]?.count ?? 0)"
        }
        let read = (lineFeed: GitOutputPBT.shown(hunks.lineFeed), crlf: GitOutputPBT.shown(hunks.crlf))
        return holds(
            [
                (changed.isEmpty, "changes the body lines of [\(changed.joined(separator: "; "))]"),
                (hunks.crlf == hunks.lineFeed, "reads the hunks [\(read.crlf)], not [\(read.lineFeed)]")
            ],
            subject: "converting \(ending.path) to CR LF"
        )
    }

    /// The classes `ending`, a case of `source`, falls in, for P4.8's
    /// tally: the generator's, and whether the file has body lines
    /// (`lines`, as stored).
    static func endingLabels(of ending: EndingCase, source: CorpusSource, lines: BodyLines) -> [String] {
        let classes = EndingGen.labels(of: ending, lineCount: EndingGen.lineCount(of: source))
        return (classes + (lines.isEmpty ? [] : [withBodyLines])).sorted()
    }

    /// The case of `text` as a corpus file, its diff's hunks placed by
    /// `runs`.
    static func endingCase(_ text: String, runs: [EndingRun]) throws -> (EndingCase, CorpusSource) {
        let source = try corpusSource(text)
        return (EndingCase(source: source, fileIndex: 0, runs: runs), source)
    }

    // MARK: P4.8

    /// Invariant: converting a fixture file's lines from LF to CR LF
    /// changes no body line hash history reads from it, nor which records
    /// have them, and a diff of the file whose changed lines end in CR LF,
    /// as git writes a CRLF file's, followed by another file, reads as the
    /// same hunks as with LF.
    /// Why it holds: decision U9 (CRLF is in scope for history lineage
    /// and divergent clones); both readers end a line at each LF scalar
    /// (design B5, B6), and a CRLF line's CR is whitespace, which the line
    /// hashes drop; the parser numbers CR LF lines as LF lines.
    /// Why it might not: a multi-line string literal's text holds the CR,
    /// so its body hash changes (U9 keeps that; the fixtures hold none, so
    /// an example pins that its body lines don't); only whole files are
    /// converted, as git stores a CRLF file; no lone CR is drawn: history
    /// ends a line at one as the parser does (an example pins it), and
    /// git, which counts LF alone, doesn't.
    /// Oracle: metamorphic (the file as stored, and its diff with LF
    /// changed lines); planted defects: a split on `Character("\n")` in
    /// either reader and a CR hashed with its line (meta-test), and B6's
    /// fix undone (detected in calibration).
    /// Tier: Strict (stop-ship).
    @Test(
        "converting a fixture file to CR LF changes neither its history body lines nor the hunks of a diff of it",
        .timeLimit(PBTBudget.timeLimit)
    )
    func crlfKeepsHistory() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: EndingGen.cases(in: corpus)) { ending in
            PBTTrace.note(ending)
            let file = Self.endingFile(at: ending.path)
            let stored = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.lineFeed)])
            let crlf = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.crlf)])
            guard let plain = Self.bodyLines(of: file, in: stored),
                  let converted = Self.bodyLines(of: file, in: crlf) else {
                Issue.record("a corpus file or its CR LF bytes didn't decode as UTF-8: \(ending.path)")
                return
            }
            let hunks = (
                lineFeed: GitChanges.hunks(
                    inDiff: GitChanges.text(of: ending.diff(.lineFeed).data),
                    packagePath: EndingCase.package
                ),
                crlf: GitChanges.hunks(
                    inDiff: GitChanges.text(of: ending.diff(.carriageReturnLineFeed).data),
                    packagePath: EndingCase.package
                )
            )
            Self.endingLabels(of: ending, source: corpus[ending.fileIndex], lines: plain).forEach(tally.fire)
            if Self.checkEndings(ending, lines: (plain, converted), hunks: hunks) == false {
                PBTTrace.firstFailure(ending, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.withBodyLines, EndingGen.severalHunks],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }
}
