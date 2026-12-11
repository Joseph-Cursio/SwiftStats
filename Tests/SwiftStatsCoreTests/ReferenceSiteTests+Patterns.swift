@testable import SwiftStatsCore
import Testing

/// An enum case pattern's second type mention (M7b, design §5.3, erratum
/// E7): the index files `catch Failure.missing`'s written type once at
/// `Failure` and once more at `missing`. The second is classed at the base
/// `Failure`, not counted as a token not found; the same position outside
/// a pattern, or under another name, still isn't found.
extension ReferenceSiteTests {
    @Test("""
        a type mention filed at an enum case pattern's case name is classed at its base, qualified or bound \
        too; outside a pattern, or under another name, it isn't found
        """)
    func enumCasePatterns() throws {
        let source = """
            func check(value: Failure) {
                do {} catch Failure.missing {
                } catch let Failure.unsupported(name) { _ = name
                } catch Outer.Failure.gone {}
                switch value { case Failure.missing: break; default: break }
                let other = Failure.missing
            }
            """
        let file = try Self.parsed(source, marked: false)
        var classifier = ReferenceSite.Classifier(parsed: [Self.path: file], occurrences: [:]) { _ in false }
        let cases = [("missing", 0), ("unsupported", 0), ("gone", 0), ("missing", 1), ("missing", 2)]
        let found = try cases.map { name, ordinal in
            let position = try Self.position(of: name, ordinal, in: source, shift: 0)
            let mention = Self.occurrence("Failure", usr: "s:Failure", kind: IndexSymbolKind.enum, at: position)
            return classifier.site(of: OccurrenceFacts.Located(file: Self.path, occurrence: mention))
        }
        #expect(found == [.plain, .plain, .plain, .plain, nil])
        let elsewhere = try Self.position(of: "missing", 0, in: source, shift: 0)
        let other = Self.occurrence("Other", usr: "s:Other", kind: IndexSymbolKind.enum, at: elsewhere)
        #expect(classifier.site(of: OccurrenceFacts.Located(file: Self.path, occurrence: other)) == nil)
    }
}
