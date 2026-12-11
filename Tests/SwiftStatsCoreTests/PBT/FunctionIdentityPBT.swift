import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of a function's identity under edits that aren't code (PRD
/// §6.1, design §4.2): trivia-only edits of a real file (whitespace,
/// comments, blank lines, a re-indent, a byte order mark, CR LF line ends)
/// change no record's raw key, kind, parent link or body hash, nor the
/// record count, and leave each range on the bytes it started and ended
/// on (P4.1); changing one literal in a body or a top-level
/// statement changes the body hash of exactly the records whose body
/// holds it, and no key (P4.5, the
/// negative control, without which a collector that hashed nothing would
/// pass P4.1); and a byte order mark added to any fixture file keeps every
/// key and body hash and moves line 1's columns by exactly 3 (P4.3, a walk
/// over the corpus). Structural edits keep identity too: blank lines
/// inserted above a line move every start and end below it down by as
/// many lines and change no key (P4.2), and a trailing comma added or
/// removed before `)`, `]` or `>` changes no key or body hash (P4.4).
/// So do declaration edits: wrapping a declaration in `#if FLAG` adds
/// exactly the flag to each key in it and changes nothing else (P4.9);
/// collecting a target's files in any order gives the same resolved
/// records (P4.10; an example checks it for two nested classes sharing a
/// simple name, design B37, fixed by decision U23); and appending a
/// uniquely named function changes no other record (P4.11). A renamed
/// function, matched by `FamilyMatcher`, pairs by body hash when its body
/// is several stripped lines and never when it is one, however laid out
/// (P4.12). Resolving key collisions among structurally valid records
/// (`RecordGen`, not files) gives unique keys, points children at their
/// parents' new keys, keeps every key's matching form and is idempotent
/// (P4.7); where it gives up is pinned. Models drafted apart from files
/// check rules the invariance properties can't see, a rule broken alike
/// on both sides: the raw keys of drafted snippets (`+KeyModel`), key
/// forms (`+KeyForms`), families (`+Families`) and test case classes
/// (`+TestClasses`).
/// History reads a file's body lines as its own lines give them, whether
/// they end in LF, CR LF or lone CRs, and a diff of it, with LF or CR LF
/// changed lines, reads as its drafted hunks (P4.8, design B5, B6).
/// Files are decoded as a scan decodes them
/// (`ParsedFileHarness`) and walked alone, in a test target when a path
/// component is `Tests`; keys are raw, since the harness doesn't run
/// `KeyCollisions` (P4.1 compares them as multisets; P4.2 also compares
/// the resolved keys, in their matching form). A CR LF edit across a multi-line
/// string literal is no trivia edit (its segments change), and its body
/// hash changes today, as decision U9 keeps (pinned here). The soak
/// walks P4.1 over every file of SwiftStats' own sources (design D5).
/// Each property has its own examples, calling its shared check, and
/// meta-tests that feed a planted defect's records to that check.
@Suite("Function identity: properties", .tags(.pbt))
struct FunctionIdentityPBT {
    /// The base runs of the corpus relations (P4.1, P4.4, P4.8, P4.9,
    /// P4.10, P4.11; P4.2 has `blankLineRuns`, P4.5 `literalRuns`; the
    /// soak has `soakRuns`): the engine's 100. Design D4 set
    /// 25 under its 1 s cap; the user's decision of 2026-11-30 lets a
    /// property that parses files take up to 5 s serially, and at 100
    /// every class these properties require meets design D14, the rarest
    /// P4.1's edit inside an `#if` condition or extension header (232 of
    /// `IdentityGenTests`'s 1,000 cases: `(1 - 0.232)^100`, about
    /// 3 * 10^-12), where 25 runs left seven of them unrequired.
    /// Two decodes and collects, plus one to three reparses for the edits'
    /// filter or the literal's sites and check, cost 6 to 10 ms a run
    /// (measured at step 18); P4.10 collects up to sixteen files twice,
    /// P4.8 parses history three times and reads two diffs, P4.9's wrap
    /// rules walk the file's declarations. Measured serially
    /// (`--no-parallel --filter 'PBT$'`, median of three runs at a load
    /// average of 4.5 to 7.1), 100 runs take: P4.1 0.98 s, P4.4 0.94 s,
    /// P4.8 1.32 s, P4.9 1.68 s, P4.10 1.02 s, P4.11 1.10 s, the slowest
    /// run 1.69 s (P4.9), up from 0.16 to 0.50 s at 25.
    static let corpusRuns = 100
    /// What P4.1's tally counts when the reparse kept an edit of a file
    /// that has records, the antecedent P4.1 needs: it fires in 842 of
    /// `IdentityGenTests`'s 1,000 cases (design D14: `(1 - 0.842)^100`,
    /// about 7 * 10^-81, is the chance a run of 100 misses it). P4.1 also
    /// needs an edit kept inside a key part (`TriviaEditGen.keptInKey`),
    /// for its key clause: 469 of the 1,000 (`(1 - 0.469)^100`, about
    /// 3 * 10^-28), and one inside an `#if` condition or extension header
    /// (`TriviaEditGen.keptInHeader`), for the key parts a header writes:
    /// 232 of the 1,000 (`(1 - 0.232)^100`, about 3 * 10^-12; 25 runs
    /// left it unrequired, and `keyPartsKeepIdentity` still pins it).
    static let keptWithRecords = "an edit kept in a file with records"
    /// What P4.1's tally counts when a kept edit changes the byte right
    /// after a record's range ends (a CR LF line end, a line comment, or
    /// trivia before the next token there), read from the edits and the
    /// original file's records: only then can the range clause see a range
    /// that ends a byte late, so P4.1 requires it. It fires in 314 of
    /// `IdentityGenTests`'s 1,000 cases (363 of 1,000 from another seed,
    /// each agreeing with the bytes read after collecting, checked once in
    /// the hardening PR): design D14: `(1 - 0.314)^100`, about 4 * 10^-17,
    /// is the chance a run of 100 misses it (25 runs left it unrequired, at
    /// about 8 * 10^-5); the meta-test's ranges ending a byte late carry
    /// it too.
    static let keptBesideEnd = "an edit kept beside a range's end"
    /// The base runs the soak's walks cover, the files they visit at the
    /// least: design D4's 25, which the soak kept when `corpusRuns` rose to
    /// 100 on the user's decision of 2026-11-30. That decision raised the
    /// cap of a property in a plain run, where the soak never runs; tying
    /// the soak to 100 would make two walks from scale 8 to 14, so the
    /// scale-10 run the design calls for would fit its 10 minutes by about
    /// 1.1 times the slowest pair of walks seen (530 s), not D5's over
    /// twice. At 25 it makes one walk below scale 29, as `soakMinutes`
    /// was sized for (`soakMinimumMinutes`).
    static let soakRuns = 25
    /// The fewest minutes the soak may take: one whole walk of the 720 files
    /// of `Sources/` must fit, whatever the scale, since its work doesn't
    /// grow with the scale below 29 (`soakWalks(runs:files:)`, 25
    /// `soakRuns` a unit of scale). A walk took 33 to 35 s unloaded (step
    /// 18's review), 70 s at a load average of 85, and 228 to 265 s at 90
    /// to 100 on 8 cores (review of PR 4), past the 2 minutes
    /// `PBTBudget.timeLimit` gives at scale 2; 10 minutes is over twice the
    /// slowest walk seen.
    static let soakMinimumMinutes = 10

    /// What identity compares of a record under a trivia edit: its raw key,
    /// kind, parent link and body hash.
    static func identity(_ record: FunctionRecord) -> String {
        "\(record.key) | \(record.kind.rawValue) | parent \(record.parentKey ?? "-") | \(record.bodyHash)"
    }

    /// The context a corpus file, decoded as `file`, is walked in alone:
    /// as a test target's file when a component of its path is `Tests`.
    static func context(of file: ParsedFile) -> FileContext {
        let isTest = file.path.split(separator: "/").contains("Tests")
        return ParsedFileHarness.contexts(of: [file], isTestTarget: isTest, testCaseClasses: [])[0]
    }

    /// `text` as a corpus file at the default path.
    static func corpusSource(_ text: String) throws -> CorpusSource {
        try #require(CorpusSource(path: ParsedFileHarness.defaultPath, text: text, byteOrderMark: false))
    }

    /// Records an issue naming `subject`, in ASCII, for each law in `laws`
    /// that fails; whether all hold.
    static func holds(_ laws: [(holds: Bool, law: String)], subject: String) -> Bool {
        for law in laws where law.holds == false {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(law.law)")))
        }
        return laws.allSatisfy(\.holds)
    }

    /// The elements of `first` that `second` lacks, counting repeats, in
    /// order.
    static func surplus(_ first: [String], over second: [String]) -> [String] {
        var counts = Dictionary(second.map { ($0, 1) }, uniquingKeysWith: +)
        return first.filter { element in
            guard let count = counts[element], count > 0 else {
                return true
            }
            counts[element] = count - 1
            return false
        }
    }

    /// `record`'s raw key and the bytes its range starts and ends on in
    /// `file`, read by `ByteAnchor` (the reference written from PRD §7.9
    /// and the M6 checker, not from the collector): a position names its
    /// line and the byte `column - 1` past the line's start, a byte order
    /// mark's 3 bytes counted on line 1. A position the file doesn't hold,
    /// or its end, reads as `none`.
    static func bounds(of record: FunctionRecord, in file: ByteAnchor) -> String {
        let ends = [record.range.start, record.range.end].map { position in
            guard let offset = file.offset(of: position), offset < file.bytes.count else {
                return "none"
            }
            return String(format: "%02X", file.bytes[offset])
        }
        return "\(record.key) from \(ends[0]) to \(ends[1])"
    }

    /// Whether `after`, the records of a file after trivia-only edits, are
    /// `before`, its records: as many, with the same raw keys, kinds,
    /// parent links and body hashes, as multisets, and, when those agree,
    /// each range starting and ending on the same bytes, read in `files`
    /// (the file's bytes as stored before and after the edits). Records
    /// an issue for each law that fails.
    static func checkTrivia(
        before: [FunctionRecord],
        after: [FunctionRecord],
        files: (before: [UInt8], after: [UInt8])
    ) -> Bool {
        let old = before.map(identity)
        let new = after.map(identity)
        let lost = surplus(old, over: new).joined(separator: "; ")
        let gained = surplus(new, over: old).joined(separator: "; ")
        let oldFile = ByteAnchor(files.before)
        let newFile = ByteAnchor(files.after)
        let oldBounds = before.map { bounds(of: $0, in: oldFile) }
        let newBounds = after.map { bounds(of: $0, in: newFile) }
        let unbound = surplus(oldBounds, over: newBounds).joined(separator: "; ")
        let rebound = surplus(newBounds, over: oldBounds).joined(separator: "; ")
        let agree = lost.isEmpty && gained.isEmpty
        let bound = agree == false || (unbound.isEmpty && rebound.isEmpty)
        return holds(
            [
                (before.count == after.count, "gives \(after.count) records, not \(before.count)"),
                (agree, "loses [\(lost)] and gains [\(gained)]"),
                (bound, "moves range ends [\(unbound)] to [\(rebound)]")
            ],
            subject: "collecting the edited file"
        )
    }

    /// The classes `trivia`, an edit of `source`, whose file has `records`,
    /// falls in, for P4.1's tally: the generator's, an edit kept in a file
    /// with records, and one kept beside a range's end.
    static func triviaLabels(of trivia: TriviaCase, in source: CorpusSource, records: [FunctionRecord]) -> [String] {
        let kept = trivia.keptIndices.isEmpty == false && records.isEmpty == false
        let beside = isBesideEnd(trivia, in: source, records: records)
        return TriviaEditGen.labels(of: trivia) + (kept ? [keptWithRecords] : []) + (beside ? [keptBesideEnd] : [])
    }

    /// Whether a kept edit of `trivia` inserts bytes, or turns an LF into
    /// CR LF, at the offset of `source`'s bytes right after the last byte
    /// of one of `records`' ranges (read by `ByteAnchor`), so that byte
    /// changes.
    static func isBesideEnd(_ trivia: TriviaCase, in source: CorpusSource, records: [FunctionRecord]) -> Bool {
        let file = ByteAnchor(source.bytes)
        let besides = Set(records.compactMap { file.offset(of: $0.range.end).map { $0 + 1 + file.markLength } })
        let inserted = trivia.kept.flatMap { TriviaEditor.placements(of: $0, in: source) }
            .filter { $0.1.isEmpty == false }
            .map(\.0)
        let turned = trivia.kept.flatMap { TriviaEditor.feeds(turnedBy: $0, in: source) }
        return (inserted + turned).contains { besides.contains($0) }
    }

    /// The soak's time limit, in minutes, at `scale`: a minute per unit of
    /// scale, as every property's, and never under `soakMinimumMinutes`.
    static func soakMinutes(scale: Int) -> Int {
        max(soakMinimumMinutes, scale)
    }

    /// The walks the soak makes over a corpus of `files` files for `runs`
    /// cases (`soakRuns` at its scale): each walk visits every file once,
    /// and there are as many as cover `runs` visits, at least one. So the
    /// soak visits about as many files as its runs at its scale, and never
    /// leaves a file out: a walk of the 720 files of `Sources/` takes
    /// about 25 s (34 ms a file, measured at step 18's review), so a walk
    /// per run would take about ten minutes for the soak's 25 runs at
    /// scale 1.
    static func soakWalks(runs: Int, files: Int) -> Int {
        guard files > 0 else {
            return 1
        }
        return max(1, runs / files + (runs.isMultiple(of: files) ? 0 : 1))
    }

    /// `record` with `bodyHash` and `range` instead of its own, as a
    /// planted defect gives it.
    static func copy(of record: FunctionRecord, bodyHash: String, range: SourceSpan) -> FunctionRecord {
        FunctionRecord(
            key: record.key,
            module: record.module,
            kind: record.kind,
            name: record.name,
            accessorKind: record.accessorKind,
            file: record.file,
            range: range,
            strippedLines: record.strippedLines,
            bodyLines: record.bodyLines,
            parameterCount: record.parameterCount,
            isDocumented: record.isDocumented,
            isAsync: record.isAsync,
            bodyHash: bodyHash,
            parentKey: record.parentKey,
            ifConfig: record.ifConfig,
            role: record.role,
            access: record.access
        )
    }

    // MARK: P4.1

    /// Invariant: trivia-only edits of a fixture file (whitespace,
    /// comments, blank lines, a re-indent, a byte order mark, CR LF line
    /// ends), as many as the reparse keeps, change no record's raw key,
    /// kind, parent link or body hash, nor the record count, and each
    /// record's range still starts and ends on the same bytes of its file.
    /// Why it holds: PRD §6.1 (keys are built from the declaration's
    /// tokens and survive reformatting) and §6.6 (the body hash ignores
    /// comments and whitespace); `BodyHash`'s and `CanonicalText`'s doc
    /// comments; `SourceDecoding` drops a byte order mark before parsing.
    /// A range runs from the declaration's first token to its last
    /// token's last byte, in columns that count bytes, a mark's 3 on line
    /// 1 (`FileContext.span(from:to:)`'s and `position(_:)`'s docs), so
    /// an edit that keeps every token keeps those two bytes; `ByteAnchor`,
    /// written from PRD §7.9 and the M6 checker, reads them back.
    /// Why it might not: an edit the reparse refuses (its tokens or node
    /// kinds changed, as `f\n(x)` or a CR LF inside a multi-line string
    /// literal do) is no trivia edit and isn't applied; raw keys may repeat
    /// within a file, so they compare as multisets; keys are rendered from
    /// few of a file's tokens, so in-line edits are aimed inside key parts
    /// and headers (`TriviaEdit.Aim`), and half the files drawn have a
    /// header token.
    /// Oracle: metamorphic (the file before the edits); planted defects:
    /// the body hash hashing the body's text, trivia included, and a key
    /// part rendered with its trivia (`trimmedDescription` for a return
    /// type, parameter types, an `#if` condition or an extended type;
    /// detected in calibration, and by `keyPartsKeepIdentity`), keys
    /// holding the start line, the body hash counting lines and ranges
    /// ending a byte late (meta-test).
    /// Calibration (hardening PR): three operator mutants in
    /// `FileContext+Spans` fail the range clause in 20 of 20 runs: 68:95
    /// (a range ending two bytes past its last byte, `end.utf8Offset + 1`
    /// for `- 1`), 75:22 and 75:68 (a mark's 3 bytes added to the columns
    /// of every line, or of every line but 1). The other clauses can't fail by an operator mutant:
    /// keys, kinds, parent links, body hashes and the count are functions
    /// of the tokens and node kinds alone, which the reparse holds fixed,
    /// and no operator makes the collector read trivia or positions for
    /// them (PR 4's triage). 75:40 and `SourceDecoding` 64:83 move only
    /// line 1's columns, where few records start: the range clause
    /// detects them in 9 and 5 of 20 runs at 100 runs (3 and 2 of 20 at
    /// 25), every failure on one of the corpus's two files starting with a
    /// byte order mark (`Probe/Bom.swift`, `IndexCore/Bom.swift`); P4.3
    /// carries them.
    /// Tier: Strict (stop-ship).
    @Test(
        "trivia-only edits of a fixture file change no record's key, kind, parent, body hash, range ends or count",
        .timeLimit(PBTBudget.timeLimit)
    )
    func triviaKeepsIdentity() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: TriviaEditGen.cases(in: corpus)) { trivia in
            PBTTrace.note(trivia)
            let source = corpus[trivia.fileIndex]
            guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                  let edited = ParsedFileHarness.decoded(Data(trivia.edited), path: source.path) else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(trivia.path)")
                return
            }
            let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
            let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
            Self.triviaLabels(of: trivia, in: source, records: before).forEach(tally.fire)
            if Self.checkTrivia(before: before, after: after, files: (source.bytes, trivia.edited)) == false {
                PBTTrace.firstFailure(trivia, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.keptWithRecords, Self.keptBesideEnd, TriviaEditGen.keptInKey, TriviaEditGen.keptInHeader],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    // MARK: P4.1, soak

    /// Invariant: P4.1's, over every file of SwiftStats' own `Sources/`:
    /// each run is a walk that edits every file with one drawn list of
    /// edits, each edit's kind moved along `TriviaEditGen.kinds` by the
    /// file's index, so every kind lands on about a tenth of the files.
    /// Why it holds: as P4.1.
    /// Why it might not: as P4.1; the corpus moves with the sources, so a
    /// seed replays only on the commit that printed it; the walk stops at
    /// its first failing file, which the first failing input names (the
    /// engine's report shows the drawn edits alone); it runs only in a
    /// long run (design D5), `soakWalks(runs:files:)` times, with its own
    /// time limit (`soakMinutes(scale:)`), since one walk is its least work.
    /// Oracle: metamorphic, as P4.1; planted defect: as P4.1's.
    /// Tier: Strict (stop-ship), soak only.
    @Test(
        "trivia-only edits of every file of SwiftStats' own sources change no record's key, kind, parent, hash or ends",
        .tags(.pbt, .soak),
        .enabled(if: PBTBudget.scale > 1),
        .timeLimit(.minutes(Self.soakMinutes(scale: PBTBudget.scale)))
    )
    func ownSourcesKeepIdentity() async {
        let corpus = SourceCorpus.ownSources
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let walks = Self.soakWalks(runs: PBTBudget.runs(Self.soakRuns), files: corpus.count)
        await propertyCheck(count: walks, input: TriviaEditGen.edit.array(of: TriviaEditGen.editCount)) { edits in
            for (index, source) in corpus.enumerated() {
                let drawn = TriviaEditGen.rotated(edits, by: index)
                let trivia = TriviaCase(source: source, fileIndex: index, drawn: drawn)
                PBTTrace.note(trivia)
                guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                      let edited = ParsedFileHarness.decoded(Data(trivia.edited), path: source.path) else {
                    Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(trivia.path)")
                    return
                }
                let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
                let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
                Self.triviaLabels(of: trivia, in: source, records: before).forEach(tally.fire)
                guard Self.checkTrivia(before: before, after: after, files: (source.bytes, trivia.edited)) else {
                    PBTTrace.firstFailure(trivia, latch: latch)
                    return
                }
            }
        }
        tally.report()
        tally.requireFired([Self.keptWithRecords], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
