//
//  FunctionIdentityPBT+Renames.swift
//  SwiftStatsCoreTests
//
//  P4.12: a function renamed between two versions of a file, collected
//  through the scan's decode and matched by `FamilyMatcher.match`, is
//  paired by its body hash when its body, braces aside, is more than one
//  stripped line, and left removed and added when it is one or none,
//  however it is laid out; the functions beside it match by key; a twin
//  with the same body pairs nothing when it holds the hash a second time
//  on one side, pairs nothing new when kept by key, and never stands in
//  for a declaration of another kind; and a decoy renamed beside it pairs
//  by its own body hash. Every body with that text is laid out alike, so
//  the property holds whichever side's body lines the matcher reads
//  (B19, decision U7, open). Its check, its classes, the property, its
//  examples (a one-line body over three lines, a two-statement body, a
//  private function's body over two lines, twins on each side, and a
//  decoy beside a one-line rename), and meta-tests that feed planted
//  defects' records to the matcher and its result to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.12: a function renamed.
extension FunctionIdentityPBT {
    /// P4.12's base runs: 175, past the engine's 100 (design D4). A case
    /// collects two files of a few lines and matches their families, about
    /// 1 ms. Its required classes fire in 349, 406, 245, 216, 176, 79, 485
    /// and 368 of `RenameGenTests`'s 1,000 cases (one stripped line,
    /// several, none, one over three lines, a pair a function twin blocks,
    /// a pair beside an initialiser twin, a decoy pair, a decoy pair beside
    /// an unpaired rename); design D14: `(1 - 0.079)^175`, about 6 *
    /// 10^-7, is the chance a run of 175 misses the rarest, where 150 runs
    /// would miss it with about 4 * 10^-6, above D14's 10^-6.
    static let renameRuns = 175
    /// The statements of the body P4.12's twin example renames: those of
    /// one line but the first, on lines of their own a body of several
    /// stripped lines.
    static let twinnedPicks = RenameCase.statements.indices.filter { index in
        index > 0 && RenameCase.statements[index].contains("\n") == false
    }
    /// The pair P4.12's twin example expects of the renamed member.
    static let memberPair = "Lib::Holder::func original() -> Lib::Holder::func renamed()"
    /// The twins P4.12's twin example walks, each with the body-hash pairs
    /// it leaves: a function twin removed, added or renamed blocks the
    /// renamed function's pair; one kept by key doesn't; initialiser twins
    /// renamed pair with each other beside it.
    static let twinPlacements: [(RenameCase, [String])] = [
        (twinned(.removed, .function), []),
        (twinned(.added, .function), []),
        (twinned(.swapped, .function), []),
        (twinned(.kept, .function), [memberPair]),
        (twinned(.removed, .initializer), [memberPair]),
        (twinned(.swapped, .initializer), [memberPair, "Lib::Copy::init() -> Lib::Duplicate::init()"])
    ]

    /// A member function of two statements on lines of their own, renamed
    /// beside one bystander and a twin `twin` that is a `kind`.
    static func twinned(_ twin: RenameCase.Twin, _ kind: RenameCase.TwinKind) -> RenameCase {
        RenameCase(picks: twinnedPicks, layout: .perLine, place: .member, bystanders: 1, twin: twin, twinKind: kind)
    }

    /// The families of `records`, as `diff` groups them.
    static func families(of records: [FunctionRecord]) -> [FunctionFamily] {
        FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) })
    }

    /// The twin among `records`, a side's records of a rename: a function
    /// named as a twin, or an initialiser in a struct named as one.
    static func twin(in records: [FunctionRecord]) -> FunctionRecord? {
        records.first { record in
            RenameCase.twinFunctions.contains(record.name)
                || RenameCase.twinTypes.contains { record.key.contains("::\($0)::") }
        }
    }

    /// Whether `result`, `FamilyMatcher.match` of the families of `old`
    /// and `new`, the resolved records of `rename`'s file before and after
    /// it, pairs by body hash exactly the families PRD §6.6 rule 4 pairs:
    /// the renamed function when its body is several stripped lines and
    /// no twin of its kind holds its hash a second time on a side, two
    /// initialiser twins under two names with such a body, and the decoy
    /// when there is one; else leaves the renamed function removed and
    /// added; matches every bystander, and a twin kept, by key; and pairs
    /// nothing else. Also whether the renamed
    /// record has the same body lines on both sides, which keeps the law
    /// clear of B19. Records an issue for each law that fails.
    static func checkRename(
        _ rename: RenameCase,
        old: [FunctionRecord],
        new: [FunctionRecord],
        result: FamilyMatcher.Result
    ) -> Bool {
        let original = old.first { $0.name == RenameCase.originalName }
        let renamed = new.first { $0.name == RenameCase.renamedName }
        let twins = (old: twin(in: old), new: twin(in: new))
        let byHash = Set(result.matches.filter { $0.method == .bodyHash }.map { "\($0.old.id) -> \($0.new.id)" })
        var expected = Set<String>()
        if rename.pairsRenamed, let original, let renamed {
            expected.insert("\(original.key) -> \(renamed.key)")
        }
        if rename.pairsTwins, let oldTwin = twins.old, let newTwin = twins.new {
            expected.insert("\(oldTwin.key) -> \(newTwin.key)")
        }
        let decoys = (
            old: old.first { $0.name == RenameCase.decoyOldName },
            new: new.first { $0.name == RenameCase.decoyNewName }
        )
        if rename.decoy, let oldDecoy = decoys.old, let newDecoy = decoys.new {
            expected.insert("\(oldDecoy.key) -> \(newDecoy.key)")
        }
        let unpaired = result.removed.contains { $0.id == original?.key }
            && result.added.contains { $0.id == renamed?.key }
        let byKey = result.matches.filter { $0.method == .key }.count
        let keyed = rename.bystanders + (rename.twin == .kept ? 1 : 0)
        let shown = { (pairs: Set<String>) in pairs.sorted().joined(separator: "; ") }
        return holds(
            [
                (original != nil && renamed != nil, "gives no record named \(RenameCase.originalName) or renamed"),
                (rename.decoy == (decoys.old != nil && decoys.new != nil), "gives the decoy's records wrongly"),
                (original?.bodyLines == renamed?.bodyLines, "gives the two sides different body lines"),
                (byHash == expected, "pairs [\(shown(byHash))] by body hash, not [\(shown(expected))]"),
                (rename.pairsRenamed || unpaired, "doesn't leave the renamed function removed and added"),
                (byKey == keyed, "matches \(byKey) families by key, not \(keyed)"),
                (result.matches.count == keyed + expected.count, "matches \(result.matches.count) families")
            ],
            subject: "matching \(rename.testDescription)"
        )
    }

    /// The resolved records of `source`, a file at the default path,
    /// collected as P4.12's body collects them.
    static func renameRecords(_ source: String) throws -> [FunctionRecord] {
        let file = try #require(ParsedFileHarness.decoded(Data(source.utf8)))
        return KeyCollisions.resolve(FunctionCollector.collect(file.tree, context: context(of: file))).records
    }

    /// `records` with each body lines replaced by the lines its range
    /// spans, braces included, as M2's planted defect gives them.
    static func countingBraces(_ records: [FunctionRecord]) -> [FunctionRecord] {
        records.map { record in
            FunctionRecord(
                key: record.key,
                module: record.module,
                kind: record.kind,
                name: record.name,
                accessorKind: record.accessorKind,
                file: record.file,
                range: record.range,
                strippedLines: record.strippedLines,
                bodyLines: record.range.end.line - record.range.start.line + 1,
                parameterCount: record.parameterCount,
                isDocumented: record.isDocumented,
                isAsync: record.isAsync,
                bodyHash: record.bodyHash,
                parentKey: record.parentKey,
                ifConfig: record.ifConfig,
                role: record.role,
                access: record.access
            )
        }
    }

    /// `records` with every kind made a function's, as a planted defect,
    /// a matcher blind to kinds, sees them.
    static func blindToKinds(_ records: [FunctionRecord]) -> [FunctionRecord] {
        records.map { record in
            FunctionRecord(
                key: record.key,
                module: record.module,
                kind: .function,
                name: record.name,
                accessorKind: record.accessorKind,
                file: record.file,
                range: record.range,
                strippedLines: record.strippedLines,
                bodyLines: record.bodyLines,
                parameterCount: record.parameterCount,
                isDocumented: record.isDocumented,
                isAsync: record.isAsync,
                bodyHash: record.bodyHash,
                parentKey: record.parentKey,
                ifConfig: record.ifConfig,
                role: record.role,
                access: record.access
            )
        }
    }

    // MARK: P4.12

    /// Invariant: a function renamed between two versions of a file, its
    /// body laid out alike in both, is paired by body hash exactly when
    /// its body, braces aside, holds tokens on more than one line and no
    /// twin of its kind with that body is removed, added or renamed beside
    /// it; a body of one stripped line, inline or over three lines, or of
    /// none, is left removed and added; the functions beside it, and a
    /// twin kept, match by key; initialiser twins renamed pair with each
    /// other, and a decoy renamed beside it by its own body.
    /// Why it holds: PRD §6.6 rule 4 (a body hash held exactly once among
    /// the unmatched on each side pairs two family roots of the same kind
    /// and module whose body has more than one stripped line);
    /// `FunctionRecord.bodyLines` (1 for `{ true }` however it is laid
    /// out).
    /// Why it might not: B19 (U7 open): `FamilyMatcher` reads the old
    /// side's body lines only, so both sides are drawn with one layout,
    /// one value per body hash, and the law doesn't depend on the side.
    /// Oracle: postconditions, the expected outcome read from the body's
    /// text and the twin's decisions; planted defects: body lines counting
    /// the braces' lines (detected in calibration, and by the meta-test,
    /// M2's bug), the matcher pairing any unique body hash, pairing a hash
    /// held twice on either side, and ignoring kinds (detected in
    /// calibration; the last also by a meta-test), every body hash the
    /// same (a meta-test); SwiftMutator's `bodyLines != 1` for `> 1`, a
    /// constant family hash and a constant family identity, which the
    /// empty bodies and the decoy reach (calibration).
    /// Tier: Strict (stop-ship).
    @Test(
        "a renamed function pairs by body hash when its body is several stripped lines, never when it is one",
        .timeLimit(PBTBudget.timeLimit)
    )
    func renamePairsMultiLineBodies() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.renameRuns), input: RenameGen.cases) { rename in
            PBTTrace.note(rename)
            let files = [rename.oldSource, rename.newSource].compactMap { ParsedFileHarness.decoded(Data($0.utf8)) }
            guard files.count == 2 else {
                Issue.record("a renamed function's file didn't decode: \(rename.testDescription)")
                return
            }
            let records = files.map { file in
                KeyCollisions.resolve(FunctionCollector.collect(file.tree, context: Self.context(of: file))).records
            }
            let result = FamilyMatcher.match(old: Self.families(of: records[0]), new: Self.families(of: records[1]))
            RenameGen.labels(of: rename).forEach(tally.fire)
            if Self.checkRename(rename, old: records[0], new: records[1], result: result) == false {
                PBTTrace.firstFailure(rename, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [
                RenameGen.oneLine, RenameGen.severalLines, RenameGen.oneLineOverThree, RenameGen.twinBlocks,
                RenameGen.otherKindTwin, RenameGen.noLine, RenameGen.decoyPair, RenameGen.decoyBesideUnpaired
            ],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("a renamed function whose one-line body is laid out over three lines isn't paired by its body hash")
    func oneLineOverThreeUnpaired() throws {
        let rename = RenameCase(
            picks: [0], layout: .threeLines, place: .member, bystanders: 1, twin: .absent, twinKind: .function
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(rename.body == "{\n    print(1)\n}")
        #expect(old.last?.bodyLines == 1 && old.last?.range.end.line == 5)
        #expect(result.removed.map(\.id) == ["Lib::Holder::func original()"])
    }

    @Test("a renamed function whose two statements are on lines of their own is paired by its body hash")
    func twoLinesPaired() throws {
        let rename = RenameCase(
            picks: [1, 3], layout: .perLine, place: .file, bystanders: 2, twin: .absent, twinKind: .function
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(old.last?.bodyLines == 2)
        #expect(result.matches.map(\.method).sorted { $0.rawValue < $1.rawValue } == [.bodyHash, .key, .key])
    }

    @Test("a renamed private function whose one statement spans two lines, inline, is paired by its body hash")
    func inlineStatementOverTwoLinesPaired() throws {
        let rename = RenameCase(
            picks: [2], layout: .inline, place: .privateFile, bystanders: 0, twin: .absent, twinKind: .function
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(rename.isMultiLine)
        #expect(result.matches.first?.new.id == "Lib::func renamed() @ \(ParsedFileHarness.defaultPath)")
    }

    @Test(
        "a twin with the renamed function's body pairs it only when kept by key or of another kind",
        arguments: Self.twinPlacements
    )
    func twinsDecidePairs(rename: RenameCase, pairs: [String]) throws {
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        let byHash = result.matches.filter { $0.method == .bodyHash }.map { "\($0.old.id) -> \($0.new.id)" }
        #expect(byHash.sorted() == pairs.sorted())
        #expect(Self.twin(in: rename.twin == .added ? new : old)?.bodyLines == 2)
    }

    @Test("a decoy renamed beside a one-line rename pairs by its own body, and leaves the rename removed and added")
    func decoyPairsAlone() throws {
        let rename = RenameCase(
            picks: [0],
            layout: .inline,
            place: .member,
            bystanders: 1,
            twin: .absent,
            twinKind: .function,
            decoy: true
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))
        let blind = { (records: [FunctionRecord]) in
            Self.families(of: records.map { Self.copy(of: $0, bodyHash: "", range: $0.range) })
        }
        let planted = FamilyMatcher.match(old: blind(old), new: blind(new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(result.matches.filter { $0.method == .bodyHash }.map(\.new.id) == ["Lib::func latter()"])
        #expect(result.removed.map(\.id) == ["Lib::Holder::func original()"])
        PlantedDefect.expectDetected("every body hash the same", sourceLocation: #_sourceLocation) {
            Self.checkRename(rename, old: old, new: new, result: planted)
        }
    }

    @Test("a planted defect's records, seen by a matcher blind to kinds, fail P4.12's law")
    func kindDefectDetected() throws {
        let rename = RenameCase(
            picks: [1, 3], layout: .perLine, place: .file, bystanders: 0, twin: .removed, twinKind: .initializer
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))
        let planted = FamilyMatcher.match(
            old: Self.families(of: Self.blindToKinds(old)),
            new: Self.families(of: Self.blindToKinds(new))
        )

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(Self.twin(in: old)?.kind == .initializer)
        PlantedDefect.expectDetected("a matcher blind to kinds", sourceLocation: #_sourceLocation) {
            Self.checkRename(rename, old: old, new: new, result: planted)
        }
    }

    @Test("a planted defect's records, counting the braces' lines, fail P4.12's law")
    func renameDefectDetected() throws {
        let rename = RenameCase(
            picks: [0], layout: .threeLines, place: .file, bystanders: 1, twin: .absent, twinKind: .function
        )
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))
        let planted = FamilyMatcher.match(
            old: Self.families(of: Self.countingBraces(old)),
            new: Self.families(of: Self.countingBraces(new))
        )

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        PlantedDefect.expectDetected("body lines counting the braces' lines", sourceLocation: #_sourceLocation) {
            Self.checkRename(rename, old: Self.countingBraces(old), new: Self.countingBraces(new), result: planted)
        }
    }
}
