//
//  ReferenceSiteTests+Aliases.swift
//  SwiftStatsCoreTests
//
//  The site class of the type a typealias is nested in (M7b, design §5.3,
//  erratum E18): `Depot` in `Depot.Away.make()` is a qualifier, as it is in
//  the type `Depot.Away`, whatever the alias stands for.
//

@testable import SwiftStatsCore
import Testing

/// Nested typealiases among the site classes.
extension ReferenceSiteTests {
    @Test("""
        a type before a typealias nested in it is a qualifier in an expression, in a pattern and as a chain's \
        middle part; before a static member it isn't
        """)
    func nestedAliases() throws {
        let source = """
            func run() {
                _ = Depot.Away.make()
                _ = Depot.Away.self
                do {} catch Depot.Away.missing {}
                _ = Outer.Depot.Away.make()
                _ = Depot.shared
            }
            """
        let depot = { (ordinal: Int) in
            Filing(name: "Depot", kind: IndexSymbolKind.enum, word: "Depot", ordinal: ordinal)
        }
        let aliases = (0 ... 3).map { ordinal in
            Filing(name: "Away", kind: IndexSymbolKind.typealias, word: "Away", ordinal: ordinal)
        }
        let others = [
            Filing(name: "missing", kind: IndexSymbolKind.enumConstant, word: "missing", ordinal: 0),
            Filing(name: "shared", kind: IndexSymbolKind.staticProperty, word: "shared", ordinal: 0)
        ]
        let outer = Filing(name: "Outer", kind: IndexSymbolKind.enum, word: "Outer", ordinal: 0)
        let mentions = [depot(0), depot(1), depot(2), outer, depot(3), depot(4)]

        let found = try Self.sites(of: mentions, in: source, filed: mentions + aliases + others)

        #expect(found == [.qualifier, .qualifier, .qualifier, .qualifier, .qualifier, .plain])
    }
}
