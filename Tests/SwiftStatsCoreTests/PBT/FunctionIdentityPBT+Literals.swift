//
//  FunctionIdentityPBT+Literals.swift
//  SwiftStatsCoreTests
//
//  P4.5, the negative control of the identity properties: changing one
//  literal in a body changes the body hash of exactly the records whose
//  body holds it, and no key. Its check, its classes, the property, its
//  examples (a literal in a nested function's body, in a subscript's
//  getter beside a setter and a computed property, in a file's second
//  top-level statement, in a file-scope loop, an expression beside one
//  and an `#if` branch, and in a file-scope `#warning`), and a meta-test
//  that feeds planted defects' records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.5: a literal changed in a body.
extension FunctionIdentityPBT {
    /// P4.5's base runs: 50, past D4's 25 for corpus relations, so each
    /// class it requires is met (design D14). About 59% of its cases draw
    /// a literal of top-level code (`LiteralEditGen.cases(in:)`), and the
    /// rarest classes it requires, one in a file-scope expression and one
    /// in another file-scope statement, fire in 30 and 34 of
    /// `IdentityGenTests`'s 100 cases: `(1 - 0.3)^50`, about 2 * 10^-8, is
    /// the chance a run of 50 misses one, where 25 runs would miss it with
    /// about 10^-4. From the pool itself, 9 of whose 21 literals lie in an
    /// expression, the rate is nearer 0.25: `(1 - 0.25)^50`, about
    /// 6 * 10^-7. The other cases, about 21 of the 50, draw a body literal,
    /// where the 25 runs before drew 25.
    /// The cost, from alternating serial pairs against main's 25 runs:
    /// about 1.9 times at a load average of 57-83 (medians 1.5 s and 0.8 s,
    /// three pairs, 1.3 to 2.7 times by pair) and 2.5 times at 187-207
    /// (5.4 s and 2.2 s, five pairs), most of it the doubled run count (a
    /// top-level draw edits a 0.8 KB file, 1.3 times the fixtures' mean);
    /// from main's 0.16 s unloaded (PR 4), about 0.3-0.4 s.
    static let literalRuns = 50
    /// What P4.5's tally counts when a record's body holds the literal, an
    /// antecedent P4.5 needs: every case but one whose body lies in a
    /// macro's argument, which makes no record, or in a file-scope macro
    /// expansion, which top-level code doesn't hold (99 of
    /// `IdentityGenTests`'s 100 cases, design D14).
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

    /// Files whose top-level code holds the literal changed (the second of
    /// each pair) in a statement of each kind the collector's statement walk
    /// treats apart: an expression after a loop, a loop after an
    /// expression, and an expression in an `#if` branch.
    static let statementKinds = [
        ("for index in 0..<2 { print(index) }\nprint(7)\n", "7"),
        ("print(1)\nfor index in 0..<2 { print(index) }\n", "2"),
        ("print(1)\n#if DEBUG\nprint(5)\n#endif\n", "5")
    ]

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
    /// them other than a macro expansion holds it; for any other record,
    /// when its range does.
    static func holdsLiteral(_ record: FunctionRecord, _ literal: LiteralCase) -> Bool {
        guard record.kind != .topLevelCode else {
            return literal.site.isTopLevel && literal.site.isInFileScopeMacro == false
        }
        return record.range.contains(literal.site.position)
    }

    /// Whether `after`, the records of `literal`'s file with its literal
    /// changed, are `before`, its records, record for record, with the same
    /// keys, kinds and parent links, and a body hash changed exactly where
    /// the record's body holds the literal; and whether `before` holds a
    /// top-level code record when a file-scope statement other than a macro
    /// expansion holds the literal (PRD §6.1a: a file with top-level
    /// statements has one). Records an issue for each law that fails.
    static func checkLiteral(_ literal: LiteralCase, before: [FunctionRecord], after: [FunctionRecord]) -> Bool {
        var laws = [(before.count == after.count, "gives \(after.count) records, not \(before.count)")]
        laws.append((
            literal.site.isTopLevel == false || literal.site.isInFileScopeMacro
                || before.contains { $0.kind == .topLevelCode },
            "gives no top-level code record, though a file-scope statement holds the literal"
        ))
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
    /// kind or parent link, nor the record count; a file whose file-scope
    /// statement, not a macro expansion, holds it has a top-level code
    /// record. About 59% of the cases change a literal of top-level code,
    /// each kind of statement the collector's walk treats apart reached
    /// (an expression, another statement, one in an `#if` clause).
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
    /// calibration); the statement walk skipping an expression, a loop or
    /// an `#if` branch (SwiftMutator's five top-level code mutants, each
    /// detected in 20 of 20 runs in the hardening PR, and the statement
    /// examples).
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
        await propertyCheck(count: PBTBudget.runs(Self.literalRuns), input: cases) { literal in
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
        tally.requireFired(
            [
                Self.heldOnce, LiteralEditGen.topLevelExpression, LiteralEditGen.topLevelStatement,
                LiteralEditGen.topLevelClause
            ],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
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

    @Test(
        "a literal in a file-scope loop, in an expression after one, or in an #if branch moves top-level code's hash",
        arguments: Self.statementKinds
    )
    func statementLiteralMovesTopLevelCode(source text: String, literal changed: String) throws {
        let (literal, source) = try Self.literalCase(changed, in: text)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        #expect(literal.site.isTopLevel)
        #expect(before.map(\.kind) == [.topLevelCode])
    }

    @Test("a literal in a file-scope #warning, a macro expansion, makes no top-level code and moves no hash")
    func macroLiteralMovesNothing() throws {
        let (literal, source) = try Self.literalCase("later", in: "#warning(\"later\")\nfunc f() {}\n")
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkLiteral(literal, before: before, after: after))
        #expect(literal.site.isTopLevel && literal.site.isInFileScopeMacro)
        #expect(before.map(\.kind) == [.function])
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
