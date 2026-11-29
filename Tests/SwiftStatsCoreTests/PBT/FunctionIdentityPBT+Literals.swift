//
//  FunctionIdentityPBT+Literals.swift
//  SwiftStatsCoreTests
//
//  P4.5, the negative control of the identity properties: changing one
//  literal in a body changes the body hash of exactly the records whose
//  body holds it, and no key. Its check, its classes, the property, its
//  examples (a literal in a nested function's body, in a subscript's
//  getter beside a setter and a computed property, and in a file's second
//  top-level statement), and a meta-test that feeds planted defects'
//  records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.5: a literal changed in a body.
extension FunctionIdentityPBT {
    /// What P4.5's tally counts when a record's body holds the literal,
    /// the antecedent P4.5 needs: every case but one whose body lies in a
    /// macro's argument, which makes no record (all 100 of
    /// `IdentityGenTests`'s cases, design D14).
    static let heldOnce = "a literal one record's body holds"
    /// What it counts when several records' bodies hold the literal: a
    /// nested function's, or an accessor's and its subscript's.
    static let heldSeveral = "a literal several records' bodies hold"
    /// What it counts when no record's body holds the literal.
    static let heldNone = "a literal no record's body holds"
    /// What it counts when an accessor's body holds the literal.
    static let heldByAccessor = "a literal an accessor's body holds"
    /// What it counts when top-level code holds the literal.
    static let heldByTopLevel = "a literal top-level code holds"

    /// A nested function and a function beside them.
    static let nestedSource = """
        func outer() -> Int {
            func inner() -> Int { 2 }
            return inner() + 1
        }
        func other() -> Int { 3 }

        """

    /// A function and two top-level statements, beside a global whose
    /// initialiser is a declaration, not a statement.
    static let topLevelSource = """
        func helper() -> Int { 1 }
        print(helper())
        let total = helper() + 2
        print(total * 3)

        """

    /// A subscript with a getter and a setter, beside a computed property.
    static let subscriptSource = """
        struct Box {
            subscript(index: Int) -> Int {
                get { index + 4 }
                set { _ = newValue }
            }
            var size: Int { 5 }
        }

        """

    /// Whether `record`'s body holds the literal of `literal`: for top-level
    /// code, whose hash holds the file-scope statements alone, when one of
    /// them holds it; for any other record, when its range does.
    static func holdsLiteral(_ record: FunctionRecord, _ literal: LiteralCase) -> Bool {
        guard record.kind != .topLevelCode else {
            return literal.site.isTopLevel
        }
        return record.range.contains(literal.site.position)
    }

    /// Whether `after`, the records of `literal`'s file with its literal
    /// changed, are `before`, its records, record for record, with the same
    /// keys, kinds and parent links, and a body hash changed exactly where
    /// the record's body holds the literal. Records an issue for each law
    /// that fails.
    static func checkLiteral(_ literal: LiteralCase, before: [FunctionRecord], after: [FunctionRecord]) -> Bool {
        var laws = [(before.count == after.count, "gives \(after.count) records, not \(before.count)")]
        for (old, new) in zip(before, after) {
            let held = holdsLiteral(old, literal)
            laws.append((
                old.key == new.key && old.kind == new.kind && old.parentKey == new.parentKey,
                "changes \(identity(old)) to \(identity(new))"
            ))
            laws.append((
                (old.bodyHash != new.bodyHash) == held,
                held ? "keeps the body hash of \(old.key), whose body holds the literal"
                    : "changes the body hash of \(old.key), whose body doesn't hold the literal"
            ))
        }
        return holds(laws, subject: "collecting the file with \(literal.site.text.debugDescription) changed")
    }

    /// The classes `literal`, whose file has `records`, falls in, for
    /// P4.5's tally: the generator's, and how many records' bodies hold
    /// the literal, and whether an accessor's or top-level code does.
    static func literalLabels(of literal: LiteralCase, records: [FunctionRecord]) -> [String] {
        let holders = records.filter { holdsLiteral($0, literal) }
        var labels = LiteralEditGen.labels(of: literal)
        labels.append(holders.isEmpty ? heldNone : heldOnce)
        if holders.count > 1 {
            labels.append(heldSeveral)
        }
        if holders.contains(where: { $0.kind == .accessor }) {
            labels.append(heldByAccessor)
        }
        if holders.contains(where: { $0.kind == .topLevelCode }) {
            labels.append(heldByTopLevel)
        }
        return labels
    }

    /// The case changing the literal `text` of `source`, a file at the
    /// default path.
    static func literalCase(_ text: String, in source: String) throws -> (LiteralCase, CorpusSource) {
        let file = try corpusSource(source)
        let sites = LiteralEditGen.sites(in: file)
        let pick = try #require(sites.firstIndex { $0.text == text })
        return (try #require(LiteralCase(source: file, fileIndex: 0, pick: pick)), file)
    }

    /// `records` with each body hash replaced by `hashes`', record for
    /// record, as a planted defect gives them.
    static func replacingHashes(of records: [FunctionRecord], with hashes: [String]) -> [FunctionRecord] {
        zip(records, hashes).map { record, hash in
            copy(of: record, bodyHash: hash, range: record.range)
        }
    }

    // MARK: P4.5

    /// Invariant: changing one literal of a fixture file that lies in a
    /// body or a top-level statement (an integer or a float gaining a
    /// digit, a one-line string's segment gaining a letter, a Boolean
    /// flipped) changes the body hash
    /// of exactly the records whose body holds it, and no record's key,
    /// kind or parent link, nor the record count.
    /// Why it holds: PRD §6.6 and `BodyHash`'s doc comment (any edit to
    /// the code itself changes the hash of the body holding it); PRD §6.1
    /// (a key is the declaration, never its body); `FunctionCollector`'s
    /// records hash their own body's tokens, a nested record's included,
    /// and the top-level code record hashes every file-scope statement.
    /// Why it might not: the choice rules (design §3) keep literals out of
    /// signatures (a default argument is in the key), attributes, `#if`
    /// conditions (in a nested key's condition) and a global's initialiser
    /// (a declaration, outside top-level code); a body inside a macro's
    /// argument makes no record, so no hash need change.
    /// Oracle: metamorphic, the holders read from the records' ranges;
    /// planted defects: the body hash ignoring literals (detected in
    /// calibration and by the meta-test), a nested literal moving only
    /// the innermost holder's hash, and top-level code hashing its first
    /// statement alone (meta-test, and the top-level example in
    /// calibration).
    /// Tier: Strict (stop-ship).
    @Test(
        "changing one literal in a body changes the body hash of exactly the records whose body holds it, and no key",
        .timeLimit(PBTBudget.timeLimit)
    )
    func literalMovesItsHolders() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let cases = LiteralEditGen.cases(in: corpus)
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: cases) { literal in
            PBTTrace.note(literal)
            let source = corpus[literal.fileIndex]
            guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                  let edited = ParsedFileHarness.decoded(Data(literal.edited), path: source.path) else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(literal.path)")
                return
            }
            let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
            let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
            Self.literalLabels(of: literal, records: before).forEach(tally.fire)
            if Self.checkLiteral(literal, before: before, after: after) == false {
                PBTTrace.firstFailure(literal, latch: latch)
            }
        }
        tally.report()
        tally.requireFired([Self.heldOnce], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a literal in a nested function's body changes its hash and the outer function's, and no other")
    func nestedLiteralMovesBoth() throws {
        let (literal, source) = try Self.literalCase("2", in: Self.nestedSource)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        #expect(before.map(\.key) == [
            "Lib::func outer() -> Int", "Lib::func outer() -> Int / func inner() -> Int", "Lib::func other() -> Int"
        ])
        #expect(zip(before, after).map { $0.bodyHash != $1.bodyHash } == [true, true, false])
    }

    @Test("a literal in a subscript's getter changes the getter's and the subscript's hash, not the setter's")
    func getterLiteralMovesSubscript() throws {
        let (literal, source) = try Self.literalCase("4", in: Self.subscriptSource)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        #expect(before.map(\.kind) == [.subscriptDeclaration, .accessor, .accessor, .accessor])
        #expect(zip(before, after).map { $0.bodyHash != $1.bodyHash } == [true, true, false, false])
    }

    @Test("a literal in a file's second top-level statement changes top-level code's hash alone")
    func topLevelLiteralMovesTopLevelCode() throws {
        let (literal, source) = try Self.literalCase("3", in: Self.topLevelSource)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        #expect(LiteralEditGen.sites(in: source).map(\.text) == ["1", "3"])
        #expect(LiteralEditGen.sites(in: source).map(\.isTopLevel) == [false, true])
        #expect(before.map(\.kind) == [.topLevelCode, .function])
        #expect(zip(before, after).map { $0.bodyHash != $1.bodyHash } == [true, false])
    }

    @Test("a planted defect's records fail P4.5's law")
    func literalDefectsDetected() throws {
        let (literal, source) = try Self.literalCase("2", in: Self.nestedSource)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
        let innermostOnly = [before[0].bodyHash, after[1].bodyHash, after[2].bodyHash]
        let unchanged = before.map(\.bodyHash)

        #expect(Self.checkLiteral(literal, before: before, after: after))
        PlantedDefect.expectDetected("the body hash ignoring literals", sourceLocation: #_sourceLocation) {
            Self.checkLiteral(literal, before: before, after: Self.replacingHashes(of: after, with: unchanged))
        }
        PlantedDefect.expectDetected("only the innermost holder's hash moving", sourceLocation: #_sourceLocation) {
            Self.checkLiteral(literal, before: before, after: Self.replacingHashes(of: after, with: innermostOnly))
        }
    }

    @Test("a planted defect's records for top-level code fail P4.5's law")
    func topLevelDefectDetected() throws {
        let (literal, source) = try Self.literalCase("3", in: Self.topLevelSource)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        let firstStatementOnly = Self.replacingHashes(of: after, with: before.map(\.bodyHash))
        PlantedDefect.expectDetected("top-level code hashing its first statement", sourceLocation: #_sourceLocation) {
            Self.checkLiteral(literal, before: before, after: firstStatementOnly)
        }
    }
}
