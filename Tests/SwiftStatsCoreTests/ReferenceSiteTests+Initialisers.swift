//
//  ReferenceSiteTests+Initialisers.swift
//  SwiftStatsCoreTests
//
//  The site class of a type before an explicit `init` (M7b, design §5.3,
//  erratum E18): the index files the constructor at `init`, which names no
//  nested type, so `Ledger` in `Ledger.init(count: 1)` is classed as in
//  `Ledger(count: 1)`.
//

@testable import SwiftStatsCore
import Testing

/// Explicit initialisers among the site classes.
extension ReferenceSiteTests {
    @Test("""
        a type before an explicit init has the class it has in a plain call, a default value's or a plain one; \
        the type it is nested in is a qualifier, and so is a base before a member spelled init in backticks
        """)
    func explicitInitialisers() throws {
        let source = """
            func run(size: Int = Ledger.init(count: 1).count, same: Int = Ledger(count: 1).count) {
                _ = Ledger.init(count: 1)
                _ = Outer.Ledger.init(count: 1)
                _ = Ledger<Int>.init(count: 1)
                _ = Ledger.`init`.self
            }
            """
        let ledger = { (ordinal: Int) in
            Filing(name: "Ledger", kind: IndexSymbolKind.struct, word: "Ledger", ordinal: ordinal)
        }
        let outer = Filing(name: "Outer", kind: IndexSymbolKind.enum, word: "Outer", ordinal: 0)
        let constructors = (0 ... 3).map { ordinal in
            Filing(name: "init(count:)", kind: IndexSymbolKind.constructor, word: "init", ordinal: ordinal)
        }
        let escaped = Filing(name: "init", kind: IndexSymbolKind.struct, word: "`init`", ordinal: 0)
        let mentions = [ledger(0), ledger(1), ledger(2), outer, ledger(3), ledger(4), ledger(5)]

        let found = try Self.sites(of: mentions, in: source, filed: mentions + constructors + [escaped])

        #expect(found == [.signature, .signature, .plain, .qualifier, .plain, .plain, .qualifier])
    }
}
