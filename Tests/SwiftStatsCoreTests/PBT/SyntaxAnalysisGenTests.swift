import Foundation
import PropertyBased
import SwiftCodeMetrics
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// What the syntax analysis generator draws (M7b design §2.4, §3, census):
/// from a fixed seed, a thousand draws reach each shape a required number
/// of times. And its fixed package is as its notes say: every record,
/// line and `#if` by swift-syntax and the collectors, no function with a
/// type reference of its own, and no name a drawn spelling uses at a
/// slot's offset in either file, so erratum E15's "each of them that
/// spells its name" never picks one out. The counts hold under this
/// engine's generator code; a change to a rate, to the package or to
/// `Drafting` redraws them.
@Suite("Syntax analysis generator")
struct SyntaxAnalysisGenTests {
    /// The base runs of the property that reads these draws.
    static let runs = SyntaxCouplingBuilderPBT.joinRuns

    /// The census.
    static let census: [String: Int] = [
        "a credited reference with no place": 514,
        "a cycle with no stored member": 216,
        "a cycle with one stored member": 145,
        "a declaration's reference held by the other file alone": 150,
        "a declaration's reference held by two files, in an #if of one": 133,
        "a reference in the second type's record": 206,
        "a reference of another bucket": 200,
        "a reference to the second type": 122,
        "a second entry for one edge": 174,
        "a stored edge left with no reference": 237,
        "a typealias and a name on one edge": 593,
        "an edge by typealias alone": 767,
        "an edge by typealias alone, one with its module": 591,
        "an edge that isn't stored": 631,
        "an extension's record left out": 299,
        "some of an edge's references in an #if": 672,
        "two types on one identity": 219
    ]

    /// The texts a drawn spelling is made of.
    static let spelledNames = Set(
        SyntaxAnalysisGen.base.records.flatMap { $0.type.split(separator: ".").map(String.init) }
            + [SyntaxAnalysisGen.module, SyntaxAnalysisGen.aliasText, "Self"]
    )

    /// The package's files as a scan parses them, by path.
    static func parsed() throws -> [String: ParsedFile] {
        let files = try SyntaxAnalysisGen.harness().inputs.parsedByTarget.flatMap(\.self)
        return Dictionary(uniqueKeysWithValues: files.map { ($0.path, $0) })
    }

    /// Whether `range` is an `#if` block of `tree`, to the end of its
    /// `#endif`.
    static func isBlock(_ range: Range<Int>, in tree: SourceFileSyntax) -> Bool {
        var node = tree.token(at: AbsolutePosition(utf8Offset: range.lowerBound)).map { Syntax($0) }
        while let current = node, current.is(IfConfigDeclSyntax.self) == false {
            node = current.parent
        }
        return node.map { $0.trimmedRange.lowerBound.utf8Offset..<$0.trimmedRange.upperBound.utf8Offset } == range
    }

    @Test("a thousand draws reach each shape exactly so often, and each often enough")
    func classes() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<SyntaxModuleGenTests.draws {
            let drawn = try SyntaxAnalysisGen.drawn.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            for label in SyntaxAnalysisGen.labels(of: drawn) {
                counts[label, default: 0] += 1
            }
        }
        #expect(counts == Self.census)
        let floor = CrossCheckFactsGenTests.floor(runs: Self.runs)
        for label in SyntaxAnalysisGen.required {
            #expect(Double(counts[label] ?? 0) >= floor, Comment(rawValue: label))
        }
    }

    @Test("the package has the records its notes list, and seven types over them")
    func records() throws {
        let harness = try SyntaxAnalysisGen.harness()
        let noted = SyntaxAnalysisGen.base.records.map { "\($0.file):\($0.line) \($0.type) \($0.isExtension)" }
        let collected = harness.collected.types.map { type in
            "\(type.file):\(type.range.start.line) \(type.name) \(type.kind == .extensionDeclaration)"
        }
        #expect(noted.sorted() == collected.sorted())
        let module = try #require(harness.syntax.modules.first)
        #expect(module.analysis.types.map { $0.key.path.joined(separator: ".") }.sorted() == [
            "Aa", "Bb", "Bb.Inner", "Book", "Cc", "Dd", "String"
        ])
        #expect(module.analysis.functions.flatMap(\.typeReferences).isEmpty)
        #expect(module.files.map(\.path) == SyntaxAnalysisGen.base.files.map(\.name))
        #expect(module.files.allSatisfy { $0.records.isEmpty == false })
    }

    @Test("the notes' ranges, lines and #if blocks are swift-syntax's")
    func notes() throws {
        let base = SyntaxAnalysisGen.base
        for (path, file) in try Self.parsed() {
            let noted = try #require(base.files.first { $0.name == path })
            let locations = SourceLocationConverter(fileName: path, tree: file.tree)
            let line = { (offset: Int) in locations.location(for: AbsolutePosition(utf8Offset: offset)).line }
            #expect(noted.lineStarts.enumerated().allSatisfy { line($0.element) == $0.offset + 1 })
            #expect(noted.lineStarts.dropFirst().allSatisfy { line($0 - 1) < line($0) })
            #expect(noted.conditionals.count == file.source.components(separatedBy: "#if").count - 1)
            #expect(noted.conditionals.allSatisfy { Self.isBlock($0, in: file.tree) })
            for record in base.records where record.file == path {
                let first = file.tree.token(at: AbsolutePosition(utf8Offset: record.range.lowerBound))
                let last = file.tree.token(at: AbsolutePosition(utf8Offset: record.range.upperBound - 1))
                #expect(first?.positionAfterSkippingLeadingTrivia.utf8Offset == record.range.lowerBound)
                #expect(first?.parent?.trimmedRange.upperBound.utf8Offset == record.range.upperBound)
                #expect(last?.endPositionBeforeTrailingTrivia.utf8Offset == record.range.upperBound)
                #expect(line(record.range.lowerBound) == record.line)
            }
        }
    }

    @Test("a slot is a name in its file, with its line, records and #if")
    func slots() throws {
        let base = SyntaxAnalysisGen.base
        let files = try Self.parsed()
        for slot in base.slots {
            let tree = try #require(files[slot.file]).tree
            let token = tree.token(at: AbsolutePosition(utf8Offset: slot.offset))
            #expect(token?.text == slot.name)
            #expect(token?.positionAfterSkippingLeadingTrivia.utf8Offset == slot.offset)
            #expect(SourceLocationConverter(fileName: slot.file, tree: tree)
                .location(for: AbsolutePosition(utf8Offset: slot.offset)).line == slot.line)
            let around = base.records.indices.filter { place in
                base.records[place].file == slot.file && base.records[place].range.contains(slot.offset)
            }
            #expect(slot.enclosing == Array(around.reversed()))
            let blocks = base.files.first { $0.name == slot.file }?.conditionals ?? []
            #expect(slot.isConditional == blocks.contains { $0.contains(slot.offset) })
        }
    }

    @Test("no file has a name that a drawn spelling uses at any slot's offset")
    func unspelled() throws {
        for (path, file) in try Self.parsed() {
            for slot in SyntaxAnalysisGen.base.slots {
                let position = AbsolutePosition(utf8Offset: slot.offset)
                guard file.tree.position <= position, position < file.tree.endPosition else {
                    continue
                }
                let text = file.tree.token(at: position)?.text ?? ""
                #expect(Self.spelledNames.contains(text) == false, "\(slot.name) in \(path)")
            }
        }
    }

    @Test("the two files' ranges meet in each way a declaration's reference needs")
    func posts() {
        let base = SyntaxAnalysisGen.base
        let half = SyntaxAnalysisGen.halfConditionalPosts
        let elsewhere = SyntaxAnalysisGen.elsewherePosts
        let inside = { (posts: [SyntaxAnalysisGen.Post]) in posts.count { base.slots[$0.slot].isConditional } }
        #expect(half.count == 7)
        #expect(inside(half) == 4)
        #expect(Set(half.map(\.path)) == ["Aa", "Book", "String"])
        #expect(elsewhere.count == 19)
        #expect(inside(elsewhere) == 6)
        #expect(Set(elsewhere.map(\.path)) == ["Aa", "Bb", "Bb.Inner", "Book", "Dd", "String"])
    }

    @Test("an edited package says what the draw does, and nothing of its own")
    func applied() throws {
        let harness = try SyntaxAnalysisGen.harness()
        var random = SyntaxModuleGenTests.seeded
        for _ in 0..<PBTBudget.engineRuns {
            let draw = try SyntaxAnalysisGen.drawn.run(using: &random, limit: SyntaxModuleGenTests.attempts).draw
            let edited = try SyntaxAnalysisGen.applied(draw, to: harness)
            let module = try #require(edited.syntax.modules.first)
            let analysis = module.analysis
            let base = SyntaxAnalysisGen.base
            #expect(edited.collected.types.count == base.records.count - draw.omitted.count)
            #expect(analysis.typeEdges.count == draw.edges.count)
            let books = analysis.types.filter { $0.key.path == [SyntaxAnalysisGen.splitPath] }.map(\.key.file)
            let halves: [String?] = draw.splitFiles.isEmpty ? [nil] : draw.splitFiles
            #expect(books == halves)
            for type in analysis.types {
                let held = draw.references.filter { reference in
                    reference.holder?.path == type.key.path.joined(separator: ".")
                        && reference.holder?.file == type.key.file
                }
                #expect(type.declarationTypeReferences.map(\.spelling) == held.map(\.spelling))
                #expect(type.declarationTypeReferences.map(\.utf8Offset) == held.map { base.slots[$0.slot].offset })
            }
            for file in module.files {
                let held = draw.references.filter { $0.holder == nil && base.slots[$0.slot].file == file.path }
                let given = file.records.flatMap { analysis.functions[$0].typeReferences }
                #expect(given.map(\.utf8Offset).sorted() == held.map { base.slots[$0.slot].offset }.sorted())
                #expect(given.map(\.spelling).sorted() == held.map(\.spelling).sorted())
            }
        }
    }
}
