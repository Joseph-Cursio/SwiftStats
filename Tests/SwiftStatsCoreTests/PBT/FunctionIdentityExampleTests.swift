import Foundation
@testable import SwiftStatsCore
import Testing

/// Examples of the function identity properties past design D9's two or
/// three per property, moved out of `FunctionIdentityPBT` so each keeps
/// running outside the property suites. Each calls its property's shared
/// check: P4.2's blank lines above line 1 of a file starting with a byte
/// order mark; P4.5's literals in each kind of file-scope statement and in
/// a file-scope `#warning`; P4.7's records whose keys are unique; P4.12's
/// inline statement over two lines and a decoy renamed beside a one-line
/// rename. P4.7's pinned limit, which calls no check, is in
/// `FunctionIdentityExampleTests+Rounds`.
@Suite("Function identity: more examples")
struct FunctionIdentityExampleTests {
    /// Two functions, the first on line 1.
    static let firstLineSource = """
        func first() -> Int { 1 }
        func second() -> Int { 2 }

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

    @Test("blank lines above line 1 of a file starting with a byte order mark move it down and drop the mark's columns")
    func blankLinesBelowMark() throws {
        let path = ParsedFileHarness.defaultPath
        let source = try #require(CorpusSource(path: path, text: Self.firstLineSource, byteOrderMark: true))
        let edits = [FunctionIdentityPBT.edit(.blankLines, 0, amount: 3, span: 1, variant: 0)]
        let before = try FunctionIdentityPBT.collectedLines(of: source, edits: [])
        let after = try FunctionIdentityPBT.collectedLines(of: source, edits: edits)
        let shift = LineShift(line: 1, added: 3, markLength: 3)

        #expect(FunctionIdentityPBT.checkLines(shift, before: before, after: after))
        #expect(before.records.map(\.range.start) == [
            SourcePosition(line: 1, column: 4), SourcePosition(line: 2, column: 1)
        ])
        #expect(after.records.map(\.range.start) == [
            SourcePosition(line: 4, column: 1), SourcePosition(line: 5, column: 1)
        ])
        #expect(after.records[0].range.end == SourcePosition(line: 4, column: 25))
    }

    @Test(
        "a literal in a file-scope loop, in an expression after one, or in an #if branch moves top-level code's hash",
        arguments: Self.statementKinds
    )
    func statementLiteralMovesTopLevelCode(source text: String, literal changed: String) throws {
        let (literal, source) = try FunctionIdentityPBT.literalCase(changed, in: text)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: FunctionIdentityPBT.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: FunctionIdentityPBT.context(of: edited))

        #expect(FunctionIdentityPBT.checkLiteral(literal, before: before, after: after))
        #expect(literal.site.isTopLevel)
        #expect(before.map(\.kind) == [.topLevelCode])
    }

    @Test("a literal in a file-scope #warning, a macro expansion, makes no top-level code and moves no hash")
    func macroLiteralMovesNothing() throws {
        let (literal, source) = try FunctionIdentityPBT.literalCase("later", in: "#warning(\"later\")\nfunc f() {}\n")
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(literal.edited)))
        let before = FunctionCollector.collect(original.tree, context: FunctionIdentityPBT.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: FunctionIdentityPBT.context(of: edited))

        #expect(FunctionIdentityPBT.checkLiteral(literal, before: before, after: after))
        #expect(literal.site.isTopLevel && literal.site.isInFileScopeMacro)
        #expect(before.map(\.kind) == [.function])
    }

    @Test("records whose keys are unique resolve to themselves, with no warning")
    func uniqueRecordsUntouched() {
        let drafts = [
            RecordDraft(file: 0, declaration: 1, isFileScoped: true, hash: 3, sharesLine: false, children: [
                RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: []),
                RecordDraft(declaration: 1, hash: 1, sharesLine: true, children: [])
            ]),
            RecordDraft(file: 1, declaration: 2, isFileScoped: false, hash: 0, sharesLine: false, children: [])
        ]
        let input = RecordCase(drafts: drafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)

        #expect(FunctionIdentityPBT.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        #expect(resolved.records == input.records)
        #expect(resolved.warnings.isEmpty)
    }

    @Test("a renamed private function whose one statement spans two lines, inline, is paired by its body hash")
    func inlineStatementOverTwoLinesPaired() throws {
        let rename = RenameCase(
            picks: [2], layout: .inline, place: .privateFile, bystanders: 0, twin: .absent, twinKind: .function
        )
        let old = try FunctionIdentityPBT.renameRecords(rename.oldSource)
        let new = try FunctionIdentityPBT.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(
            old: FunctionIdentityPBT.families(of: old),
            new: FunctionIdentityPBT.families(of: new)
        )

        #expect(FunctionIdentityPBT.checkRename(rename, old: old, new: new, result: result))
        #expect(rename.isMultiLine)
        #expect(result.matches.first?.new.id == "Lib::func renamed() @ \(ParsedFileHarness.defaultPath)")
    }

    @Test("a decoy renamed beside a one-line rename pairs by its own body, and leaves the rename removed and added")
    func decoyPairsAlone() throws {
        let rename = RenameCase(
            picks: [0],
            layout: .inline,
            newLayout: .inline,
            place: .member,
            bystanders: 1,
            twin: .absent,
            twinKind: .function,
            decoy: true
        )
        let old = try FunctionIdentityPBT.renameRecords(rename.oldSource)
        let new = try FunctionIdentityPBT.renameRecords(rename.newSource)
        let result = FamilyMatcher.match(
            old: FunctionIdentityPBT.families(of: old),
            new: FunctionIdentityPBT.families(of: new)
        )
        let blind = { (records: [FunctionRecord]) in
            let hashless = records.map { FunctionIdentityPBT.copy(of: $0, bodyHash: "", range: $0.range) }
            return FunctionIdentityPBT.families(of: hashless)
        }
        let planted = FamilyMatcher.match(old: blind(old), new: blind(new))

        #expect(FunctionIdentityPBT.checkRename(rename, old: old, new: new, result: result))
        #expect(result.matches.filter { $0.method == .bodyHash }.map(\.new.id) == ["Lib::func latter()"])
        #expect(result.removed.map(\.id) == ["Lib::Holder::func original()"])
        PlantedDefect.expectDetected("every body hash the same", sourceLocation: #_sourceLocation) {
            FunctionIdentityPBT.checkRename(rename, old: old, new: new, result: planted)
        }
    }
}
