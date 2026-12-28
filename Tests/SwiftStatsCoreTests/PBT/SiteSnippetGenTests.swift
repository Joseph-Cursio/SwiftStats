import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// What the site snippet generator draws (M7b design §5.3, census): from a
/// fixed seed, a thousand worlds reach each context, each style of gap and
/// the file's first byte an exact number of times; the gaps change no token
/// and no node of a piece; and each occurrence stands at the word it is
/// filed at. The counts hold under this engine's generator code; a change to
/// the table's contexts or to a weight redraws them.
@Suite("Site snippet generator")
struct SiteSnippetGenTests {
    /// The census: how many of the thousand reach each label.
    static let census: [String: Int] = [
        "a byte order mark": 484,
        "a gap absent": 972,
        "a gap block": 946,
        "a gap carriage": 930,
        "a gap comment": 927,
        "a gap feed": 935,
        "a gap nested": 952,
        "a gap pair": 941,
        "a gap space": 958,
        "a gap tab": 959,
        "a mention at byte 0": 109,
        "context aliasBase": 135,
        "context aliasCasePattern": 106,
        "context annotation": 107,
        "context attributeArgument": 106,
        "context attributeInside": 123,
        "context attributeName": 98,
        "context attributeNameArguments": 112,
        "context attributeNameParts": 106,
        "context caseDefault": 110,
        "context casePattern": 115,
        "context chainToStatic": 102,
        "context constructorOnly": 136,
        "context explicitInit": 113,
        "context expressionBase": 125,
        "context expressionChain": 146,
        "context extensionBody": 119,
        "context genericCasePattern": 97,
        "context headArgument": 107,
        "context headWhere": 102,
        "context moduleSelector": 120,
        "context notFound": 115,
        "context parameterDefault": 118,
        "context selectedCasePattern": 121,
        "context staticBase": 136,
        "context typeBase": 106,
        "context typeChain": 117,
        "pieces parted by \"\\n\"": 316,
        "pieces parted by \"\\r\"": 346,
        "pieces parted by \"\\r\\n\"": 338
    ]

    /// A thousand worlds from the fixed seed.
    static func worlds() throws -> [SiteWorld] {
        var random = SyntaxModuleGenTests.seeded
        return try (0..<SyntaxModuleGenTests.draws).map { _ in
            try SiteSnippetGen.drawn.run(using: &random, limit: SyntaxModuleGenTests.attempts)
        }
    }

    /// The kinds of `node` and of everything under it, tokens by their text.
    static func shape(of node: Syntax) -> [String] {
        let own = node.as(TokenSyntax.self).map(\.text) ?? "\(node.kind)"
        return [own] + node.children(viewMode: .sourceAccurate).flatMap { shape(of: $0) }
    }

    @Test("a thousand worlds reach each context, gap style and first byte exactly so often")
    func classes() throws {
        var counts: [String: Int] = [:]
        for world in try Self.worlds() {
            let pieces = world.pieces + (world.lead.map { [$0] } ?? [])
            var labels = Set(world.labels)
            labels.formUnion(pieces.flatMap(\.gaps).map { "a gap \($0)" })
            labels.insert("pieces parted by \(PBTTrace.ascii(world.lineBreak.debugDescription))")
            if world.hasByteOrderMark {
                labels.insert("a byte order mark")
            }
            for label in labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("a gap changes no token's text and no node's kind, and the drawn files parse without an error")
    func gapsKeepTheTree() throws {
        for world in try Self.worlds() {
            for piece in world.pieces + (world.lead.map { [$0] } ?? []) {
                let drawn = Self.shape(of: Syntax(Parser.parse(source: piece.text)))
                let least = Self.shape(of: Syntax(Parser.parse(source: SitePiece(piece.snippet).text)))
                #expect(drawn == least, "\(piece.text.debugDescription)")
            }
            #expect(Parser.parse(source: world.text(of: SiteWorld.path)).hasError == false, "\(world.testDescription)")
        }
    }

    @Test("each occurrence stands at the word it is filed at, in a file with a byte order mark too")
    func occurrencesStandAtTheirWords() throws {
        for world in try Self.worlds() {
            for path in [SiteWorld.path, SiteWorld.unparsedPath] {
                let text = Array(world.text(of: path).utf8)
                let anchor = ByteAnchor((world.hasByteOrderMark ? ByteAnchor.byteOrderMark : []) + text)
                let marks = world.pieces(in: path).flatMap(\.snippet.marks)
                let filed = world.filed.filter { $0.file == path }
                #expect(marks.count == filed.count)
                for (mark, mention) in zip(marks, filed) {
                    let position = SourcePosition(line: mention.occurrence.line, column: mention.occurrence.column)
                    let word = anchor.offset(of: position).map { text[$0...].prefix(mark.place.utf8.count) }
                    #expect(word.map(Array.init) == Array(mark.place.utf8), "\(world.testDescription)")
                }
            }
        }
    }

    @Test("a row's joints fit the drawn picks, and three rows can stand at a file's first byte")
    func bounds() {
        #expect(SiteSnippetGen.contexts.allSatisfy { $0.joints.count <= SiteSnippetGen.gapPicks })
        #expect(SiteSnippetGen.leads.count == 3)
        #expect(SiteSnippetGen.rows.count == SiteContext.allCases.count)
        #expect(SiteSnippetGen.rows.flatMap(\.self).count == SiteSnippetGen.contexts.count)
    }
}
