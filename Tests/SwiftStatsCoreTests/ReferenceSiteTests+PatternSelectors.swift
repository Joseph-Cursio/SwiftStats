//
//  ReferenceSiteTests+PatternSelectors.swift
//  SwiftStatsCoreTests
//
//  The site class of an enum case pattern's base before a module selector
//  (`catch Plain.Core::missing`, M7b, design §5.3, errata E7 and E18): the
//  index files the type again at the selector's module, `Core`, and the
//  case at its name, `missing`. The occurrences are those a scan's index
//  store holds.
//

@testable import SwiftStatsCore
import Testing

/// Case names after a module selector among the site classes.
extension ReferenceSiteTests {
    /// The type `name` filed at the `ordinal`-th `word`, which `Plainly`
    /// holds too when it is `Plain`.
    private static func type(_ name: String, at word: String, _ ordinal: Int) -> Filing {
        Filing(name: name, kind: IndexSymbolKind.enum, word: word, ordinal: ordinal)
    }

    /// A case `missing` filed at each of the first `count` words that spell
    /// it.
    private static func cases(_ count: Int) -> [Filing] {
        (0 ..< count).map { ordinal in
            Filing(name: "missing", kind: IndexSymbolKind.enumConstant, word: "missing", ordinal: ordinal)
        }
    }

    @Test("""
        a pattern's base before a module selector is plain, or a default value's signature, whatever it \
        spells, at its own place and at the selector's module
        """)
    func patternCaseAfterSelector() throws {
        let source = """
            func check() {
                do {} catch Plain.Core::missing {}
                do {} catch Boxed<Int>.Core::missing {}
                do {} catch Plainly.Core::missing {}
                do {} catch Outer.Plain.Core::missing {}
            }
            func late(_ run: (any Error) -> Void = { if case Plainly.Core::missing = $0 {} }) {}
            """
        let mentions = [
            Self.type("Plain", at: "Plain", 0), Self.type("Plain", at: "Core", 0),
            Self.type("Boxed", at: "Boxed", 0), Self.type("Boxed", at: "Core", 1),
            Self.type("Plain", at: "Core", 2),
            Self.type("Outer", at: "Outer", 0), Self.type("Plain", at: "Plain", 2), Self.type("Plain", at: "Core", 3),
            Self.type("Plain", at: "Core", 4)
        ]

        let found = try Self.sites(of: mentions, in: source, filed: mentions + Self.cases(5))

        #expect(found == [.plain, .plain, .plain, .plain, .plain, .qualifier, .plain, .plain, .signature])
    }

    @Test("""
        a nested type after a module selector still makes its base a qualifier beside such patterns, and a \
        case after one outside a pattern gives a typealias no token
        """)
    func selectorsOutsideCasePatterns() throws {
        let source = """
            func check() {
                _ = Outer.Core::Plain.self
                do {} catch Outer.Core::Plain.Core::missing {}
                _ = Plainly.Core::missing
            }
            """
        let mentions = [
            Self.type("Outer", at: "Outer", 0), Self.type("Plain", at: "Core", 0),
            Self.type("Outer", at: "Outer", 1), Self.type("Plain", at: "Core", 1), Self.type("Plain", at: "Core", 2),
            Self.type("Plain", at: "Core", 3)
        ]

        let found = try Self.sites(of: mentions, in: source, filed: mentions + Self.cases(2))

        #expect(found == [.qualifier, .plain, .qualifier, .plain, .plain, nil])
    }
}
