//
//  FunctionIdentityPBT+Endings.swift
//  SwiftStatsCoreTests
//
//  P4.8 (design B5, B6, decision U9, widened in the hardening PR): what
//  history reads from a real file (`HistoryParser`, through `parseAll`,
//  which decodes the bytes as history does) is the body lines its lines
//  give by the PRD's rule (`BodyLineModel`), and stays so when the file's
//  lines end in CR LF or in lone CRs; and the hunks divergent clones reads
//  from a diff of it (`GitChanges.hunks(inDiff:packagePath:)`) are the
//  drafted ones, whether the file's changed lines end in LF or, as git
//  writes a CRLF file's, in CR LF. Its check, its classes and the
//  property; its examples and meta-test are in
//  `FunctionIdentityPBT+EndingExamples`.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.8: a file's body lines and hunks, its line ends converted.
extension FunctionIdentityPBT {
    /// What a file's body lines are: each record's line hashes, by key.
    typealias BodyLines = [String: [UInt64]]

    /// What P4.8's tally counts when, by `BodyLineModel`, the file has
    /// body lines: in 815 of `EndingGenTests`'s 1,000 cases (design D14:
    /// `(1 - 0.815)^100`, about 5 * 10^-74, is the chance a run of 100
    /// misses it). Several hunks of the file, which P4.8 also requires,
    /// come in 642 (`(1 - 0.642)^100`, about 2 * 10^-45).
    static let withBodyLines = "a file with body lines"
    /// What P4.8's tally counts when, by `BodyLineModel`, a record with
    /// body lines ends on the file's last line, and no line break follows
    /// it, the case a parser that drops a last line without a break gets
    /// wrong: in 511 of `EndingGenTests`'s 1,000 cases (`(1 - 0.511)^100`,
    /// about 9 * 10^-32; 518 of the 1,000 are cut).
    static let bodyOnLastLine = "a body on a last line with no line break"
    /// What P4.8's tally counts when, by `BodyLineModel`, a record with
    /// body lines holds a line comment among its inner lines, the case a
    /// parser that hashes comments gets wrong: in 275 of `EndingGenTests`'s
    /// 1,000 cases, which P4.8 requires (design D14: `(1 - 0.275)^100`,
    /// about 10^-14, is the chance a run of 100 misses it; a run of 43
    /// would do, and 25 runs, at about 3 * 10^-4, left it printed only).
    /// `EndingGenTests.endingClasses` pins the count.
    static let commentInBody = "a line comment in a body"
    /// What P4.8's tally counts when, by `BodyLineModel`, a record has
    /// exactly `BodyLineModel.fewestLines` body lines, the case a parser
    /// that asks for more than the fewest gets wrong: in 283 of
    /// `EndingGenTests`'s 1,000 cases, which P4.8 requires (design D14:
    /// `(1 - 0.283)^100`, about 4 * 10^-15, is the chance a run of 100
    /// misses it; a run of 42 would do, and 25 runs, at about 2 * 10^-4, left
    /// it printed only). `EndingGenTests.endingClasses` pins the count, and
    /// the example
    /// `crlfKeepsLinesAndHunks` pins such a body (`total()`'s 3 lines),
    /// which a parser asking for more than the fewest drops.
    static let leanBody = "a body of exactly the fewest lines"
    /// The blob P4.8 hands history its bytes under.
    static let endingBlob = "pbt"

    /// A function of three body lines (the fewest `BodyLineModel` counts),
    /// then a type, for P4.8's examples.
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

    /// What `HistoryParser.parseAll` gave for `file` in `parsed`; nil when
    /// it gave nothing, as for bytes that aren't UTF-8.
    static func historyFile(of file: WantedFile, in parsed: [String: HistoryFile]) -> HistoryFile? {
        parsed[file.blob + "\u{0}" + file.path]
    }

    /// The body lines of `file` in `parsed`, what `HistoryParser.parseAll`
    /// gave for it; nil when it gave nothing.
    static func bodyLines(of file: WantedFile, in parsed: [String: HistoryFile]) -> BodyLines? {
        historyFile(of: file, in: parsed)?.lines
    }

    /// What history reads from `bytes`, the file at `path`, decoded and
    /// parsed as history does (`HistoryParser.parseAll`), for the
    /// generator's meta-test; nil when the bytes aren't UTF-8.
    static func historyFile(_ bytes: [UInt8], path: String) -> HistoryFile? {
        let file = endingFile(at: path)
        return historyFile(of: file, in: HistoryParser.parseAll([file], contents: [endingBlob: Data(bytes)]))
    }

    /// Each key whose body lines differ between `plain` and `copy`, with
    /// how many hashes each gives it, in key order.
    static func changedKeys(of copy: BodyLines, from plain: BodyLines) -> [String] {
        Set(plain.keys).union(copy.keys).filter { plain[$0] != copy[$0] }.sorted().map { key in
            "\(key): \(plain[key]?.count ?? 0) hashes to \(copy[key]?.count ?? 0)"
        }
    }

    /// Whether what history and divergent clones read from `ending`'s file
    /// is what P4.8 says: history gives the file as stored (`stored`) and
    /// both its copies (`converted`); by key, the stored file's body lines
    /// have as many hashes as `BodyLineModel` gives texts for its lines
    /// and rows, and they have as many distinct hashes in all as there are
    /// distinct texts; each copy's body lines are the stored file's, key
    /// for key; and the hunks read from its diff with LF and with CR LF
    /// changed lines (`hunks`) are the drafted ones. Records an issue for
    /// each law that fails.
    static func checkEndings(
        _ ending: EndingCase,
        stored: HistoryFile?,
        converted: (crlf: BodyLines?, carriageReturns: BodyLines?),
        hunks: (lineFeed: [String: [DiffHunk]], crlf: [String: [DiffHunk]])
    ) -> Bool {
        let plain = stored?.lines ?? [:]
        let texts = BodyLineModel.texts(of: stored?.rows ?? [], lines: ending.lines)
        let wrong = Set(plain.keys).union(texts.keys)
            .filter { plain[$0]?.count != texts[$0]?.count }
            .sorted()
            .map { key in "\(key): \(plain[key]?.count ?? 0) hashes for \(texts[key]?.count ?? 0) lines" }
        let hashCount = Set(plain.values.joined()).count
        let textCount = Set(texts.values.joined()).count
        let drafted = ending.diff(.lineFeed).expected
        let shown = GitOutputPBT.shown(drafted)
        let crlfChanged = changedKeys(of: converted.crlf ?? [:], from: plain)
        let loneChanged = changedKeys(of: converted.carriageReturns ?? [:], from: plain)
        return holds(
            [
                (
                    stored != nil && converted.crlf != nil && converted.carriageReturns != nil,
                    "reads no file from its bytes as stored, in CR LF or in CR"
                ),
                (wrong.isEmpty, "gives body lines other than its lines' [\(wrong.joined(separator: "; "))]"),
                (hashCount == textCount, "hashes \(textCount) distinct body lines as \(hashCount)"),
                (crlfChanged.isEmpty, "changes in CR LF the body lines of [\(crlfChanged.joined(separator: "; "))]"),
                (loneChanged.isEmpty, "changes in CR the body lines of [\(loneChanged.joined(separator: "; "))]"),
                (
                    hunks.lineFeed == drafted,
                    "reads the hunks [\(GitOutputPBT.shown(hunks.lineFeed))] from its diff in LF, not [\(shown)]"
                ),
                (
                    hunks.crlf == drafted,
                    "reads the hunks [\(GitOutputPBT.shown(hunks.crlf))] from its diff in CR LF, not [\(shown)]"
                )
            ],
            subject: "reading \(ending.path)"
        )
    }

    /// The classes `ending` falls in, for P4.8's tally: the generator's,
    /// and, by `BodyLineModel` on its lines and `stored`'s rows, whether
    /// the file has body lines, whether a record with body lines ends on
    /// its last line with no line break after it, whether one holds a line
    /// comment among its inner lines, and whether one has exactly the
    /// fewest body lines.
    static func endingLabels(of ending: EndingCase, stored: HistoryFile?) -> [String] {
        let lines = ending.lines
        let texts = BodyLineModel.texts(of: stored?.rows ?? [], lines: lines)
        let bodied = (stored?.rows ?? []).filter { texts[$0.key] != nil }
        let unbroken = ending.lineFeed.last != CorpusSource.lineFeed
        let classes = [
            (bodied.isEmpty == false, withBodyLines),
            (unbroken && bodied.contains { $0.endLine == lines.count }, bodyOnLastLine),
            (
                bodied.contains { row in
                    BodyLineModel.inner(of: row, lines: lines).contains { BodyLineModel.isLineComment(lines[$0]) }
                },
                commentInBody
            ),
            (texts.values.contains { $0.count == BodyLineModel.fewestLines }, leanBody)
        ]
        return (EndingGen.labels(of: ending) + classes.filter(\.0).map(\.1)).sorted()
    }

    /// The case of `text` as a corpus file, cut after the line at index
    /// `cut` when it is set, its diff's hunks placed by `runs`.
    static func endingCase(_ text: String, cut: Int?, runs: [EndingRun]) throws -> EndingCase {
        EndingCase(source: try corpusSource(text), fileIndex: 0, cut: cut, runs: runs)
    }

    // MARK: P4.8

    /// Invariant: what history reads from a fixture file, whole or cut
    /// after a closing line with no line break after it, is the body lines
    /// its own lines give: by key, as many line hashes as distinct trimmed
    /// inner lines that aren't blank or a line comment, when there are at
    /// least three, and as many distinct hashes in the file as such lines;
    /// converting the file's line ends to CR LF or to lone CRs changes no
    /// hash, nor which records have them; and a diff of the file whose
    /// changed lines end in LF or, as git writes a CRLF file's, in CR LF,
    /// followed by another file, reads as the hunks drafted.
    /// Why it holds: the PRD's similar-body rule and `HistoryParser`'s doc
    /// (bodies of three lines or more, their lines normalised); decision U9
    /// (CRLF is in scope for history lineage and divergent clones); history
    /// ends a line where the parser numbers one, at each LF and each lone
    /// CR, and a CRLF line's CR is whitespace, which the line hashes drop
    /// (design B6); the diff reader ends a line at each LF scalar and reads
    /// each hunk header's old side (design B5).
    /// Why it might not: a multi-line string literal's text holds the CR,
    /// so its body hash changes (U9 keeps that; the fixtures hold none, so
    /// an example pins that its body lines don't); only whole files are
    /// converted, as git stores a CRLF file; a lone CR is drawn only for
    /// history, as git, which counts LF alone, reads a CR file as one line;
    /// the fixtures hold no block-comment line, which the model would also
    /// leave out; the hunks' paths are plain, `GitOutputPBT`'s P14.1 draws
    /// the rest of the reader's paths.
    /// Oracle: a reference (`BodyLineModel`, from the PRD and the parser's
    /// doc, on the generator's own split of the file at each LF and each
    /// row's span; its texts, not hashes, so a broken hash shows as a
    /// count) and the generator's drafted hunks (`DiffDraft.expected`), and
    /// metamorphic (the file in LF, CR LF and CR); planted defects: a split
    /// on `Character("\n")` in either reader, a CR hashed with its line and
    /// a lone CR that ends no line (meta-test), B6's fix undone (detected
    /// in calibration), and the 52 `HistoryParser`, `Parallel` and
    /// `GitChanges` mutants the hardening PR widened it for (each detected
    /// in 20 of 20 runs there, by a law but for `HistoryParser` 94:47,
    /// which traps on a body that ends a cut file).
    /// Tier: Strict (stop-ship).
    @Test(
        "a fixture file's history body lines follow its lines in LF, CR LF and CR, and a diff of it reads as drafted",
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
            let lone = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.carriageReturns)])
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
            let plain = Self.historyFile(of: file, in: stored)
            let copies = (crlf: Self.bodyLines(of: file, in: crlf), carriageReturns: Self.bodyLines(of: file, in: lone))
            Self.endingLabels(of: ending, stored: plain).forEach(tally.fire)
            if Self.checkEndings(ending, stored: plain, converted: copies, hunks: hunks) == false {
                PBTTrace.firstFailure(ending, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.withBodyLines, Self.bodyOnLastLine, Self.commentInBody, Self.leanBody, EndingGen.severalHunks],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }
}
