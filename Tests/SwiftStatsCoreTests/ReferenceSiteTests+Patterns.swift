@testable import SwiftStatsCore
import Testing

/// An enum case pattern's second type mention (M7b, design §5.3, erratum
/// E7): the index files `catch Failure.missing`'s written type once at
/// `Failure` and once more at `missing`. The second is classed at the base
/// `Failure`, not counted as a token not found; the same position outside
/// a pattern, or under another name, still isn't found. The case's own
/// occurrence stands there too, so the base names a case and qualifies no
/// nested type.
extension ReferenceSiteTests {
    /// What the index files at a source's `ordinal`-th (from 0) `word`: a
    /// symbol named `name`, of the raw kind `kind`.
    struct Filing {
        /// The symbol's name.
        let name: String
        /// Its kind, raw.
        let kind: Int
        /// The word it is filed at.
        let word: String
        /// Which of the source's spellings of the word.
        let ordinal: Int

        /// Its occurrence in `source`.
        func occurrence(in source: String) throws -> IndexOccurrenceFact {
            ReferenceSiteTests.occurrence(
                name,
                usr: "s:" + name,
                kind: kind,
                at: try ReferenceSiteTests.position(of: word, ordinal, in: source, shift: 0)
            )
        }
    }

    /// The site of each of `mentions` in `source`, whose file holds the
    /// occurrences `filed`; its structs, enums and constructors are the
    /// package's.
    static func sites(of mentions: [Filing], in source: String, filed: [Filing]) throws -> [ReferenceSite?] {
        let packageKinds = [IndexSymbolKind.struct, IndexSymbolKind.enum, IndexSymbolKind.constructor]
        var classifier = ReferenceSite.Classifier(
            parsed: [path: try parsed(source, marked: false)],
            occurrences: [path: try filed.map { try $0.occurrence(in: source) }]
        ) { packageKinds.contains($0.kind) }
        return try mentions.map { mention in
            classifier.site(of: OccurrenceFacts.Located(file: path, occurrence: try mention.occurrence(in: source)))
        }
    }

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

    @Test("""
        a pattern's base is plain, or a default value's signature, though the index files its type again at \
        the case name; the type it is nested in, and a base before a nested type, are qualifiers
        """)
    func patternBaseFound() throws {
        let source = """
            func check(value: Failure) {
                do {} catch Failure.missing {}
                do {} catch Outer.Failure.gone {}
                _ = Failure.Nested.self
            }
            func late(_ run: (Failure) -> Void = { if case Failure.missing = $0 {} }) {}
            """
        let failure = { (word: String, ordinal: Int) in
            Filing(name: "Failure", kind: IndexSymbolKind.enum, word: word, ordinal: ordinal)
        }
        let places = [("missing", 0), ("gone", 0), ("missing", 1)]
        let cases = places.map { word, ordinal in
            Filing(name: word, kind: IndexSymbolKind.enumConstant, word: word, ordinal: ordinal)
        }
        let mentions = [
            failure("Failure", 1), failure("missing", 0),
            Filing(name: "Outer", kind: IndexSymbolKind.enum, word: "Outer", ordinal: 0),
            failure("Failure", 2), failure("gone", 0), failure("Failure", 3), failure("Failure", 5),
            failure("missing", 1)
        ]
        let nested = Filing(name: "Nested", kind: IndexSymbolKind.struct, word: "Nested", ordinal: 0)

        let found = try Self.sites(of: mentions, in: source, filed: mentions + cases + [nested])

        #expect(found == [.plain, .plain, .qualifier, .plain, .plain, .qualifier, .signature, .signature])
    }

    @Test("""
        a type filed at an enum case pattern's case name is classed at the base's last name whatever that \
        spells, a generic base's or a typealias's; at a static member's name, where no case is filed, it \
        isn't found
        """)
    func patternBaseSpelledOtherwise() throws {
        let source = """
            func check() {
                do {} catch Boxed<Int>.missing {}
                do {} catch Plainly.missing {}
                do {} catch Outer.Away.missing {}
                do {} catch Outer.Boxed<Int>.missing {}
                do {} catch Plainly.usual {}
                _ = Plainly.missing
            }
            func late(_ run: (any Error) -> Void = { if case Boxed<Int>.missing = $0 {} }) {}
            func later(_ run: (any Error) -> Void = { if case Plainly.missing = $0 {} }) {}
            """
        let type = { (name: String, word: String, ordinal: Int) in
            Filing(name: name, kind: IndexSymbolKind.enum, word: word, ordinal: ordinal)
        }
        let cases = (0 ... 6).map { ordinal in
            Filing(name: "missing", kind: IndexSymbolKind.enumConstant, word: "missing", ordinal: ordinal)
        }
        let mentions = [
            type("Boxed", "Boxed", 0), type("Boxed", "missing", 0), type("Plain", "missing", 1),
            type("Plain", "missing", 2), type("Boxed", "missing", 3), type("Plain", "usual", 0),
            type("Plain", "missing", 4), type("Boxed", "missing", 5), type("Plain", "missing", 6)
        ]

        let found = try Self.sites(of: mentions, in: source, filed: mentions + cases)

        #expect(found == [.plain, .plain, .plain, .plain, .plain, nil, nil, .signature, .signature])
    }
}
