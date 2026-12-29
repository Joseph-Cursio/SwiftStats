import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// The form of the table of site contexts: its rows are Swift however their
/// joints are filled, their marks stand where they say, and every context
/// and class is there. Its author had not read `ReferenceSite`, its tests,
/// or the checker's own site classes.
@Suite("Site snippet shape")
struct SiteSnippetShapeTests {
    /// What to put in each kind of joint: the least, then spaces, line
    /// breaks and comments.
    static let fillings: [[SiteJoint: String]] = [
        [.free: "", .sameLine: "", .spaced: " "],
        [.free: " ", .sameLine: " ", .spaced: "  "],
        [.free: "\n", .sameLine: "\t", .spaced: "\n"],
        [.free: "/* Shop */", .sameLine: "/* Shop */", .spaced: " /* Shop */ "],
        [.free: " // Shop\n", .sameLine: " /* é */ ", .spaced: " // Shop\n"]
    ]

    /// The fillers for `snippet` from `filling`.
    static func fillers(_ snippet: SiteSnippet, _ filling: [SiteJoint: String]) -> [String] {
        snippet.joints.map { filling[$0] ?? $0.least }
    }

    @Test("every row parses without an error, whatever its joints hold")
    func parses() {
        for snippet in SiteSnippetGen.contexts {
            for filling in Self.fillings {
                let text = snippet.text(filling: Self.fillers(snippet, filling))
                #expect(Parser.parse(source: text).hasError == false, "\(text)")
            }
        }
    }

    @Test("every mark stands at the token its place spells, once in its row, but for the mark in a comment")
    func places() {
        for snippet in SiteSnippetGen.contexts {
            let isInComment = snippet.template.contains("/*")
            for filling in Self.fillings {
                let fillers = Self.fillers(snippet, filling)
                let tree = Parser.parse(source: snippet.text(filling: fillers))
                for mark in snippet.marks {
                    #expect(snippet.count(of: mark.place) == (isInComment ? 2 : 1), "\(snippet.template)")
                    let offset = snippet.offset(of: mark.place, filling: fillers)
                    let token = offset.flatMap { tree.token(at: AbsolutePosition(utf8Offset: $0)) }
                    #expect(token?.text == (isInComment ? ":" : mark.place), "\(snippet.template)")
                    #expect(isInComment || token?.positionAfterSkippingLeadingTrivia.utf8Offset == offset)
                }
            }
        }
    }

    @Test("every context has a row, every row a mention, and every class is given")
    func coverage() {
        let rows = SiteSnippetGen.contexts
        let expected = rows.flatMap(\.marks).map(\.expected)

        #expect(Set(rows.map(\.context)) == Set(SiteContext.allCases))
        #expect(rows.allSatisfy { row in row.marks.contains { $0.expected != .notAsked } })
        for site in [ReferenceSite.attributeName, .extensionHead, .plain, .qualifier, .signature] {
            #expect(expected.contains(.site(site)))
        }
        #expect(expected.contains(.notFound))
        #expect(rows.filter { $0.isParsed == false }.count == 1)
    }

    @Test("only type mentions are asked, and the pieces for a file's first byte begin with one")
    func asked() {
        let marks = SiteSnippetGen.contexts.flatMap(\.marks)
        let first = SiteSnippetGen.contexts.filter(\.startsWithMention).map { $0.text(filling: []) }

        #expect(marks.allSatisfy { ($0.filing == .type) == ($0.expected != .notAsked) })
        #expect(first == ["Outer.Inner()", "Shop.open()", "Outer.Middle.Inner()"])
    }

    @Test("a snippet's joints split its text, and offsets count its fillers' bytes")
    func rendering() {
        let snippet = SiteSnippet(.typeBase, "let row~:~Outer^.Inner", [])

        #expect(snippet.joints == [.spaced, .free, .free, .sameLine])
        #expect(snippet.parts.first == .text("let"))
        #expect(snippet.text(filling: []) == "let row:Outer.Inner")
        #expect(snippet.text(filling: ["\n", "", "/*é*/", " "]) == "let\nrow:/*é*/Outer .Inner")
        #expect(snippet.offset(of: "Outer", filling: []) == 8)
        #expect(snippet.offset(of: "Outer", filling: ["\n", "", "/*é*/", " "]) == 14)
        #expect(snippet.offset(of: "Inner", filling: []) == 14)
        #expect(snippet.offset(of: "Out", filling: []) == nil)
    }
}
