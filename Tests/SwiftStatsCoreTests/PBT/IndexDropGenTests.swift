import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// What the drop-only index variants draw (M7b design §5.1, census): from a
/// fixed seed, a thousand variants reach each fixture and action, and each
/// class `droppingOccurrencesOnlyRemoves` needs, an exact number of times;
/// and the drops take what the edits pick, an extension's head never. The
/// classes come from a table of what each reference gives its row, which is
/// checked against walked recordings. The counts hold under this engine's
/// generator code; a change to `IndexVariant`'s pools redraws them.
@Suite("Index drop generator")
struct IndexDropGenTests {
    /// The census.
    static let census: [String: Int] = [
        "a bit is cleared": 591,
        "a dropped type has a row of mentions alone": 226,
        "a dropped type's mention row outlives it": 370,
        "a head skipped": 170,
        "a row is lost": 274,
        "an edit drop": 801,
        "an edit dropSymbol": 952,
        "fixture coupling": 524,
        "fixture index": 476,
        "the most edits": 72
    ]
    /// How many variants are walked beside the table. Assumed: a walk takes
    /// tens of milliseconds, so these stay well under the suite's 20 s.
    static let walked = 60

    /// The member names, before which a base is written in an expression, of
    /// `tree`: their first bytes' offsets.
    private static func memberPlaces(in tree: SourceFileSyntax) -> Set<Int> {
        var found: Set<Int> = []
        var pending = [Syntax(tree)]
        while let node = pending.popLast() {
            if let access = node.as(MemberAccessExprSyntax.self), access.base != nil {
                found.insert(access.declName.positionAfterSkippingLeadingTrivia.utf8Offset)
            }
            pending += node.children(viewMode: .sourceAccurate)
        }
        return found
    }

    @Test("a thousand drop-only variants reach each class exactly so often")
    func classes() throws {
        let harnesses = try TypeEdgeMaskPBT.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        let tables = try harnesses.map { IndexDropTable($0, input: try $0.run($0.source).input) }
        var random = SyntaxModuleGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<SyntaxModuleGenTests.draws {
            let variant = try IndexVariant.dropOnly.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            let drops = variant.drops(from: harnesses[variant.fixture].source, keepsHeads: true)
            var labels = Set(tables[variant.fixture].labels(drops))
            labels.insert("fixture \(IndexVariant.fixtures[variant.fixture])")
            labels.formUnion(variant.edits.map { "an edit \($0.action)" })
            if drops.skippedHeads > 0 {
                labels.insert("a head skipped")
            }
            if variant.edits.count == IndexVariant.dropCount.upperBound {
                labels.insert("the most edits")
            }
            for label in labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("the table's rows are the walked recording's, by what their references are")
    func tableFollowsTheWalk() throws {
        let harnesses = try TypeEdgeMaskPBT.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        let tables = try harnesses.map { IndexDropTable($0, input: try $0.run($0.source).input) }
        var random = SyntaxModuleGenTests.seeded
        for _ in 0..<Self.walked {
            let variant = try IndexVariant.dropOnly.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            let harness = harnesses[variant.fixture]
            let drops = variant.drops(from: harness.source, keepsHeads: true)
            let model = TypeEdgeMaskModel.masks(try harness.run(drops.applied(to: harness.source)).input)

            #expect(tables[variant.fixture].entries.allSatisfy { $0.places.isEmpty == false })
            #expect(
                tables[variant.fixture].rows(without: drops)
                    == model.mapValues { $0.intersection(TypeEdgeMaskPBT.classBits) },
                "\(variant.testDescription)"
            )
        }
    }

    @Test("a drop takes its occurrence, a symbol's drop every reference of it, and an extension's head stays")
    func dropsApply() throws {
        let harness = try TypeEdgeVariantHarness(.coupling)
        defer { harness.remove() }
        let source = harness.source
        let references = IndexVariant.references(in: source)
        let total = source.records.values.map(\.occurrences.count).reduce(0, +)
        let head = try #require(references.firstIndex { $0.occurrence(in: source)?.isExtensionHead ?? false })
        let usr = try #require(references[head].occurrence(in: source)?.usr)
        let named = references.filter { $0.occurrence(in: source)?.usr == usr }
        let heads = named.count { $0.occurrence(in: source)?.isExtensionHead ?? false }
        let drops = { (action: IndexVariant.Action, keepsHeads: Bool) in
            IndexVariant(fixture: 1, edits: [IndexVariant.Edit(pick: head, action: action)])
                .drops(from: source, keepsHeads: keepsHeads)
        }

        #expect(drops(.drop, true).places.isEmpty && drops(.drop, true).skippedHeads == 1)
        #expect(drops(.drop, false).places == [references[head]])
        #expect(drops(.dropSymbol, true).places.count == named.count - heads)
        #expect(drops(.dropSymbol, true).skippedHeads == heads)
        #expect(drops(.dropSymbol, false).places == Set(named))
        let left = drops(.dropSymbol, false).applied(to: source).records.values.map(\.occurrences.count).reduce(0, +)
        #expect(left == total - named.count)
    }

    /// Dropping an enum case filed beside its type would make a pattern's
    /// base a qualifier, or lose its token, and dropping a typealias after a
    /// base would leave the base another class (design §5.3, errata E7 and
    /// E18). The property's law counts on neither being there. A module
    /// selector would part a case from its type, and neither has one.
    @Test("neither recording has a case filed beside a type, or a typealias after a base in an expression")
    func noDropChangesABase() throws {
        let harnesses = try TypeEdgeMaskPBT.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        for harness in harnesses {
            let input = try harness.run(harness.source).input
            for (path, file) in input.parsed {
                #expect(file.source.contains("::") == false, "\(path)")
                let anchor = ByteAnchor(
                    (file.hasByteOrderMark ? ByteAnchor.byteOrderMark : []) + Array(file.source.utf8)
                )
                let members = Self.memberPlaces(in: file.tree)
                let filed = input.join.filedOccurrences[path, default: []]
                let places = Dictionary(grouping: filed) { SourcePosition(line: $0.line, column: $0.column) }
                for (position, held) in places {
                    let isCase = held.contains { $0.kind == IndexSymbolKind.enumConstant }
                    let isAlias = held.contains { $0.kind == IndexSymbolKind.typealias }
                    let isMember = anchor.offset(of: position).map(members.contains) ?? false
                    let isTypeThere = held.contains { ReferenceCounting.namesPackageType($0, in: input.ownership) }
                    #expect((isCase && isTypeThere) == false, "\(path) \(position)")
                    #expect((isAlias && isMember) == false, "\(path) \(position)")
                }
            }
        }
    }
}
