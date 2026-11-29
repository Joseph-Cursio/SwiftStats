//
//  FunctionIdentityPBT+Lines.swift
//  SwiftStatsCoreTests
//
//  P4.2: inserting blank lines above a line of a real file moves every
//  record's start and end on that line or below it down by as many lines,
//  keeps their columns, leaves the lines above alone, and moves each
//  top-level statement's first and last line the same way, so one the
//  blank lines split spans them too; resolved keys, compared in their
//  matching form (collision suffixes and file segments dropped,
//  `KeyForm.withoutFile`), don't change. Its check, its classes, the
//  property, its examples (blank lines inside an initialiser's body,
//  above line 1 of a file starting with a byte order mark, between two
//  colliding members beside top-level statements, and inside a
//  multi-line top-level statement), and a meta-test that feeds planted
//  defects' records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// P4.2: blank lines inserted above a line.
extension FunctionIdentityPBT {
    /// P4.2's base runs: 75, past D4's 25 for corpus relations, so each
    /// class it requires is met (design D14). The rarest, a file with
    /// top-level statements and a top-level statement moved down, fire in
    /// 18 of `StructuralGenTests`'s 100 cases: `(1 - 0.18)^75`, about
    /// 3 * 10^-7, is the chance a run of 75 misses one, where 25 runs would
    /// miss it with about 7 * 10^-3. A run costs about 6 ms (step 18), so
    /// 75 take about 0.45 s.
    static let blankLineRuns = 75
    /// What P4.2's tally counts when a record starts on or below the blank
    /// lines, the antecedent P4.2 needs: it fires in 56 of
    /// `StructuralGenTests`'s 100 cases (design D14: `(1 - 0.56)^75`, about
    /// 2 * 10^-27, is the chance a run of 75 misses it).
    static let recordMoved = "a record moved down"
    /// What it counts when a record starts above the blank lines and ends
    /// on or below them, so its end moves and its start doesn't: in 22 of
    /// the 100 cases (`(1 - 0.22)^75`, about 8 * 10^-9).
    static let recordStretched = "a record stretched"
    /// What it counts when a record starts above the blank lines.
    static let recordInPlace = "a record left in place"
    /// What it counts when a top-level statement moves: in 18 of the 100
    /// cases.
    static let statementMoved = "a top-level statement moved down"
    /// What it counts when the file has top-level statements, whose lines
    /// P4.2's statement clause compares: in 18 of the 100 cases.
    static let statementFile = "a file with top-level statements"
    /// What it counts when a record ends on the line right above the blank
    /// lines, so its end stays where it is though the next line moves: in
    /// 20 of the 100 cases.
    static let recordEndAbove = "a record ending right above the blank lines"

    /// Two members of one type, in two extensions, whose keys collide,
    /// beside top-level statements.
    static let collidingSource = """
        extension Counter {
            func reset() { print(0) }
        }
        print(1)
        extension Counter {
            func reset() { print(2) }
        }
        print(3)

        """

    /// A top-level statement over four lines, and a function below it.
    static let stretchedStatementSource = """
        print(
            1,
            2
        )
        func after() {}

        """

    /// Two functions, the first on line 1.
    static let firstLineSource = """
        func first() -> Int { 1 }
        func second() -> Int { 2 }

        """

    /// Whether `after`, a file's facts with blank lines inserted as
    /// `shift` says, are `before`, its facts: the same raw records, record
    /// for record, with the same keys, kinds, parent links and body hashes
    /// and each range moved by `shift`; the top-level statement lines
    /// those of `before`'s statements, each moved end by end by `shift`
    /// (`LineShift.moved(lines:)`); and the same resolved keys and parent
    /// keys in their matching form, with the same warnings. Records an
    /// issue for each law that fails.
    static func checkLines(_ shift: LineShift, before: CollectedFile, after: CollectedFile) -> Bool {
        let count = before.records.count
        var laws = [(after.records.count == count, "gives \(after.records.count) records, not \(count)")]
        for (old, new) in zip(before.records, after.records) {
            let range = shift.moved(old.range)
            laws.append((identity(old) == identity(new), "changes \(identity(old)) to \(identity(new))"))
            laws.append((new.range == range, "puts \(old.key) at \(text(of: new.range)), not \(text(of: range))"))
        }
        let lines = Set(before.statementSpans.flatMap { shift.moved(lines: $0) })
        laws.append((
            after.statementLines == lines,
            "puts top-level statements on \(after.statementLines.sorted()), not \(lines.sorted())"
        ))
        let oldForms = before.resolved.map(matchingForm)
        let newForms = after.resolved.map(matchingForm)
        laws.append((oldForms == newForms, "resolves to the matching forms \(newForms), not \(oldForms)"))
        laws.append((before.warnings == after.warnings, "warns \(after.warnings), not \(before.warnings)"))
        let place = "\(shift.added) blank lines above line \(shift.line)"
        return holds(laws, subject: "collecting the file with \(place)")
    }

    /// `record`'s key and parent key in their matching form: without file
    /// segments and the collision locations after them.
    static func matchingForm(_ record: FunctionRecord) -> String {
        let parent = record.parentKey.map { KeyForm.withoutFile($0, file: record.file) } ?? "-"
        return "\(KeyForm.withoutFile(record.key, file: record.file)) | parent \(parent)"
    }

    /// `span` as `line:column-line:column`.
    static func text(of span: SourceSpan) -> String {
        "\(span.start.line):\(span.start.column)-\(span.end.line):\(span.end.column)"
    }

    /// The shift `trivia`, blank lines drawn for `source`, makes.
    static func shift(of trivia: TriviaCase, in source: CorpusSource) -> LineShift {
        LineShift(
            line: BlankLinesGen.line(of: trivia, in: source),
            added: BlankLinesGen.added(by: trivia),
            markLength: source.markLength
        )
    }

    /// The classes `trivia`, blank lines drawn for `source` whose records
    /// are `records` and whose top-level statements span `statementLines`,
    /// falls in, for P4.2's tally: the generator's, and whether a record
    /// moves, stretches or stays, and whether a statement moves.
    static func lineLabels(
        of trivia: TriviaCase,
        in source: CorpusSource,
        records: [FunctionRecord],
        statementLines: Set<Int>
    ) -> [String] {
        let shift = shift(of: trivia, in: source)
        var labels = BlankLinesGen.labels(of: trivia, in: source)
        guard shift.added > 0 else {
            return labels
        }
        let starts = records.map(\.range.start.line)
        let stretched = records.contains { $0.range.start.line < shift.line && $0.range.end.line >= shift.line }
        let classes = [
            (starts.contains { $0 >= shift.line }, recordMoved),
            (stretched, recordStretched),
            (starts.contains { $0 < shift.line }, recordInPlace),
            (statementLines.contains { $0 >= shift.line }, statementMoved),
            (statementLines.isEmpty == false, statementFile),
            (records.contains { $0.range.end.line == shift.line - 1 }, recordEndAbove)
        ]
        labels += classes.filter(\.0).map(\.1)
        return labels.sorted()
    }

    /// The first through last line, from 1, of each top-level statement of
    /// `tree`, in order, read through `converter`.
    static func statementSpans(in tree: SourceFileSyntax, converter: SourceLocationConverter) -> [ClosedRange<Int>] {
        var statements: [CodeBlockItemSyntax] = []
        FunctionCollector.collectStatements(tree.statements, into: &statements)
        return statements.map { statement in
            let first = converter.location(for: statement.positionAfterSkippingLeadingTrivia).line
            return first...converter.location(for: statement.endPositionBeforeTrailingTrivia).line
        }
    }

    /// The facts of `file`, computed as P4.2's body computes them, for its
    /// examples (the property's body calls the collector itself, design
    /// D3).
    static func collectedLines(of file: ParsedFile) -> CollectedFile {
        let context = context(of: file)
        let records = FunctionCollector.collect(file.tree, context: context)
        return CollectedFile(
            records: records,
            resolution: KeyCollisions.resolve(records),
            statementLines: FunctionCollector.topLevelLines(in: file.tree, converter: context.converter),
            statementSpans: statementSpans(in: file.tree, converter: context.converter)
        )
    }

    /// The facts of `source` with blank lines added as `edits` say, each
    /// computed as P4.2's body computes them.
    static func collectedLines(of source: CorpusSource, edits: [TriviaEdit]) throws -> CollectedFile {
        collectedLines(of: try #require(ParsedFileHarness.decoded(Data(TriviaEditor.edited(source, by: edits)))))
    }

    /// The facts of a file whose collector gave `records`, resolved, with
    /// top-level statements on `lines` and `facts`' statement spans, as a
    /// planted defect gives them.
    static func planted(_ records: [FunctionRecord], like facts: CollectedFile, lines: Set<Int>) -> CollectedFile {
        CollectedFile(
            records: records,
            resolution: KeyCollisions.resolve(records),
            statementLines: lines,
            statementSpans: facts.statementSpans
        )
    }

    /// The index of the first token of `source` on line `line`, from 1.
    static func token(onLine line: Int, of source: CorpusSource) throws -> Int {
        try #require(source.tokenStarts.firstIndex { source.lineIndex(at: $0) == line - 1 })
    }

    // MARK: P4.2

    /// Invariant: inserting one to four blank lines above a line of a
    /// fixture file moves every record's start and end on or below that
    /// line down by as many lines with its column kept (a line-1 column
    /// of a marked file loses the mark's 3 bytes), leaves the lines above
    /// alone, changes no key, kind, parent link or body hash, moves each
    /// top-level statement's first and last line the same way (one the
    /// blank lines split spans them), and keeps every resolved key and
    /// parent key in its matching form.
    /// Why it holds: PRD §6.1 (inserting lines above a function leaves its
    /// key unchanged; every record stores its source range; the compiler
    /// counts a byte order mark on line 1) and §6.6 (matching drops file
    /// segments and collision locations, `KeyForm`).
    /// Why it might not: line feeds inside a multi-line string literal
    /// change it, so the reparse refuses them and the file is unchanged;
    /// a collision suffix holds a line, so resolved keys compare only in
    /// their matching form.
    /// Oracle: metamorphic, positions moved by `LineShift`; planted
    /// defects: a record's end line worked out from its start and its
    /// stripped lines (detected in calibration), keys holding the start
    /// line, ends left in place, statement lines left in place
    /// (meta-test); SwiftMutator's end one character late, line 1's mark
    /// left out of its columns, and the statement lines dropped, which the
    /// generator's places reach (calibration).
    /// Tier: Strict (stop-ship).
    @Test(
        "blank lines above a line move every start and end below it down, keep columns, and change no key",
        .timeLimit(PBTBudget.timeLimit)
    )
    func blankLinesMoveLines() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let cases = BlankLinesGen.cases(in: corpus)
        await propertyCheck(count: PBTBudget.runs(Self.blankLineRuns), input: cases) { trivia in
            PBTTrace.note(trivia)
            let source = corpus[trivia.fileIndex]
            let files = [source.data, Data(trivia.edited)].compactMap { bytes in
                ParsedFileHarness.decoded(bytes, path: source.path)
            }
            guard files.count == 2 else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(trivia.path)")
                return
            }
            let facts = files.map { file in
                let context = Self.context(of: file)
                let records = FunctionCollector.collect(file.tree, context: context)
                return CollectedFile(
                    records: records,
                    resolution: KeyCollisions.resolve(records),
                    statementLines: FunctionCollector.topLevelLines(in: file.tree, converter: context.converter),
                    statementSpans: Self.statementSpans(in: file.tree, converter: context.converter)
                )
            }
            Self.lineLabels(of: trivia, in: source, records: facts[0].records, statementLines: facts[0].statementLines)
                .forEach(tally.fire)
            if Self.checkLines(Self.shift(of: trivia, in: source), before: facts[0], after: facts[1]) == false {
                PBTTrace.firstFailure(trivia, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [
                Self.recordMoved, Self.recordStretched, Self.statementMoved, Self.statementFile,
                Self.recordEndAbove, BlankLinesGen.aboveMarkedLine
            ],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("blank lines inside an initialiser's body stretch it, move the records below, and leave those above")
    func blankLinesStretchInitializer() throws {
        let source = try Self.corpusSource(Self.everyKind)
        let edits = [Self.edit(.blankLines, try Self.token(onLine: 10, of: source), amount: 2, span: 1, variant: 0)]
        let before = try Self.collectedLines(of: source, edits: [])
        let after = try Self.collectedLines(of: source, edits: edits)
        let shift = LineShift(line: 10, added: 2, markLength: 0)

        #expect(Self.checkLines(shift, before: before, after: after))
        #expect(before.records.map(\.range.start.line) == [3, 5, 6, 9, 13, 15, 16])
        #expect(after.records.map(\.range.start.line) == [3, 5, 6, 9, 15, 17, 18])
        #expect(after.records[3].range.end.line == 13)
    }

    @Test("blank lines above line 1 of a file starting with a byte order mark move it down and drop the mark's columns")
    func blankLinesBelowMark() throws {
        let path = ParsedFileHarness.defaultPath
        let source = try #require(CorpusSource(path: path, text: Self.firstLineSource, byteOrderMark: true))
        let edits = [Self.edit(.blankLines, 0, amount: 3, span: 1, variant: 0)]
        let before = try Self.collectedLines(of: source, edits: [])
        let after = try Self.collectedLines(of: source, edits: edits)

        #expect(Self.checkLines(LineShift(line: 1, added: 3, markLength: 3), before: before, after: after))
        #expect(before.records.map(\.range.start) == [
            SourcePosition(line: 1, column: 4), SourcePosition(line: 2, column: 1)
        ])
        #expect(after.records.map(\.range.start) == [
            SourcePosition(line: 4, column: 1), SourcePosition(line: 5, column: 1)
        ])
        #expect(after.records[0].range.end == SourcePosition(line: 4, column: 25))
    }

    @Test("blank lines between two colliding members move one suffix's line and keep both matching forms")
    func blankLinesMoveCollisionSuffix() throws {
        let source = try Self.corpusSource(Self.collidingSource)
        let edits = [Self.edit(.blankLines, try Self.token(onLine: 5, of: source), amount: 2, span: 1, variant: 0)]
        let before = try Self.collectedLines(of: source, edits: [])
        let after = try Self.collectedLines(of: source, edits: edits)
        let file = ParsedFileHarness.defaultPath

        #expect(Self.checkLines(LineShift(line: 5, added: 2, markLength: 0), before: before, after: after))
        #expect(before.resolved.map(\.key) == [
            "Lib::<top-level code> @ \(file)",
            "Lib::Counter::func reset() @ \(file):2",
            "Lib::Counter::func reset() @ \(file):6"
        ])
        #expect(after.resolved.map(\.key).last == "Lib::Counter::func reset() @ \(file):8")
        #expect(before.statementLines == [4, 8] && after.statementLines == [4, 10])
    }

    @Test("blank lines inside a multi-line top-level statement stretch its lines and move the function below")
    func blankLinesStretchStatement() throws {
        let source = try Self.corpusSource(Self.stretchedStatementSource)
        let edits = [Self.edit(.blankLines, try Self.token(onLine: 3, of: source), amount: 2, span: 1, variant: 0)]
        let before = try Self.collectedLines(of: source, edits: [])
        let after = try Self.collectedLines(of: source, edits: edits)

        #expect(Self.checkLines(LineShift(line: 3, added: 2, markLength: 0), before: before, after: after))
        #expect(before.statementSpans == [1...4] && after.statementSpans == [1...6])
        #expect(after.statementLines == Set(1...6))
        #expect(after.records.map(\.range.start.line) == [1, 7])
    }

    @Test("a planted defect's records fail P4.2's law")
    func lineDefectsDetected() throws {
        let source = try Self.corpusSource(Self.collidingSource)
        let edits = [Self.edit(.blankLines, try Self.token(onLine: 5, of: source), amount: 2, span: 1, variant: 0)]
        let shift = LineShift(line: 5, added: 2, markLength: 0)
        let before = try Self.collectedLines(of: source, edits: [])
        let after = try Self.collectedLines(of: source, edits: edits)
        let ends = zip(before.records, after.records).map { old, new in
            Self.copy(of: new, bodyHash: new.bodyHash, range: SourceSpan(start: new.range.start, end: old.range.end))
        }

        #expect(Self.checkLines(shift, before: before, after: after))
        PlantedDefect.expectDetected("keys holding the start line", sourceLocation: #_sourceLocation) {
            Self.checkLines(
                shift,
                before: Self.planted(Self.keyingLines(before.records), like: before, lines: before.statementLines),
                after: Self.planted(Self.keyingLines(after.records), like: after, lines: after.statementLines)
            )
        }
        PlantedDefect.expectDetected("ends left in place", sourceLocation: #_sourceLocation) {
            Self.checkLines(shift, before: before, after: Self.planted(ends, like: after, lines: after.statementLines))
        }
        PlantedDefect.expectDetected("statement lines left in place", sourceLocation: #_sourceLocation) {
            Self.checkLines(
                shift, before: before, after: Self.planted(after.records, like: after, lines: before.statementLines)
            )
        }
    }
}
