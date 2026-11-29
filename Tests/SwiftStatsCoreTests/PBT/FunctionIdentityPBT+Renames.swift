//
//  FunctionIdentityPBT+Renames.swift
//  SwiftStatsCoreTests
//
//  P4.12: a function renamed between two versions of a file, collected
//  through the scan's decode and matched by `FamilyMatcher.match`, is
//  paired by its body hash when its body, braces aside, is more than one
//  stripped line, and left removed and added when it is one, however
//  that line is laid out; the functions beside it match by key. Both
//  versions lay the body out alike, so the property holds whichever
//  side's body lines the matcher reads (B19, decision U7, open). Its
//  check, its classes, the property, its examples (a one-line body over
//  three lines, a two-statement body, and a private function's body
//  over two lines), and a meta-test that feeds a planted defect's
//  records to the matcher and its result to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.12: a function renamed.
extension FunctionIdentityPBT {
    /// P4.12's base runs: the engine's 100 (design D4). A case collects
    /// two files of a few lines and matches their families, about 1 ms.
    /// Its required classes fire in 459, 541 and 279 of `RenameGenTests`'s
    /// 1,000 cases (one stripped line, several, one over three lines);
    /// design D14: `(1 - 0.279)^100`, about 6 * 10^-15, is the chance a run
    /// of 100 misses the rarest.
    static let renameRuns = 100

    /// The families of `records`, as `diff` groups them.
    static func families(of records: [FunctionRecord]) -> [FunctionFamily] {
        FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) })
    }

    /// Whether `result`, `FamilyMatcher.match` of the families of `old`
    /// and `new`, the resolved records of `rename`'s file before and after
    /// it, pairs the renamed function by its body hash exactly when its
    /// body is several stripped lines, else leaves it removed and added;
    /// matches every bystander by key; and pairs nothing else. Also
    /// whether the renamed record has the same body lines on both sides,
    /// which keeps the law clear of B19. Records an issue for each law
    /// that fails.
    static func checkRename(
        _ rename: RenameCase,
        old: [FunctionRecord],
        new: [FunctionRecord],
        result: FamilyMatcher.Result
    ) -> Bool {
        let original = old.first { $0.name == RenameCase.originalName }
        let renamed = new.first { $0.name == RenameCase.renamedName }
        let byHash = result.matches.filter { $0.method == .bodyHash }
        let paired = byHash.contains { $0.old.id == original?.key && $0.new.id == renamed?.key }
        let byKey = result.matches.filter { $0.method == .key }.count
        let expected = rename.isMultiLine ? "paired by body hash" : "left removed and added"
        let unpaired = result.removed.map(\.id) == [original?.key] && result.added.map(\.id) == [renamed?.key]
        return holds(
            [
                (original != nil && renamed != nil, "gives no record named \(RenameCase.originalName) or renamed"),
                (original?.bodyLines == renamed?.bodyLines, "gives the two sides different body lines"),
                (rename.isMultiLine ? paired && byHash.count == 1 : byHash.isEmpty && unpaired, "isn't \(expected)"),
                (byKey == rename.bystanders, "matches \(byKey) families by key, not \(rename.bystanders)"),
                (result.matches.count == rename.bystanders + byHash.count, "matches \(result.matches.count) families")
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

    // MARK: P4.12

    /// Invariant: a function renamed between two versions of a file, its
    /// body laid out alike in both, is paired by body hash exactly when
    /// its body, braces aside, holds tokens on more than one line; a
    /// one-line body, inline or over three lines, is left removed and
    /// added; the functions beside it match by key.
    /// Why it holds: PRD §6.6 rule 4 (a unique body hash pairs a removed
    /// and an added family whose body has more than one stripped line);
    /// `FunctionRecord.bodyLines` (1 for `{ true }` however it is laid
    /// out).
    /// Why it might not: B19 (U7 open): `FamilyMatcher` reads the old
    /// side's body lines only, so both sides are drawn with one layout,
    /// one value per body hash, and the law doesn't depend on the side.
    /// Oracle: postconditions, the expected outcome read from the body's
    /// text; planted defects: body lines counting the braces' lines
    /// (detected in calibration, and by the meta-test, M2's bug), the
    /// matcher pairing any unique body hash (detected in calibration).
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
            [RenameGen.oneLine, RenameGen.severalLines, RenameGen.oneLineOverThree],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("a renamed function whose one-line body is laid out over three lines isn't paired by its body hash")
    func oneLineOverThreeUnpaired() throws {
        let rename = RenameCase(picks: [0], layout: .threeLines, place: .member, bystanders: 1)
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
        let rename = RenameCase(picks: [1, 3], layout: .perLine, place: .file, bystanders: 2)
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(old.last?.bodyLines == 2)
        #expect(result.matches.map(\.method).sorted { $0.rawValue < $1.rawValue } == [.bodyHash, .key, .key])
    }

    @Test("a renamed private function whose one statement spans two lines, inline, is paired by its body hash")
    func inlineStatementOverTwoLinesPaired() throws {
        let rename = RenameCase(picks: [2], layout: .inline, place: .privateFile, bystanders: 0)
        let old = try Self.renameRecords(rename.oldSource)
        let new = try Self.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(old: Self.families(of: old), new: Self.families(of: new))

        #expect(Self.checkRename(rename, old: old, new: new, result: result))
        #expect(rename.isMultiLine)
        #expect(result.matches.first?.new.id == "Lib::func renamed() @ \(ParsedFileHarness.defaultPath)")
    }

    @Test("a planted defect's records, counting the braces' lines, fail P4.12's law")
    func renameDefectDetected() throws {
        let rename = RenameCase(picks: [0], layout: .threeLines, place: .file, bystanders: 1)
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
