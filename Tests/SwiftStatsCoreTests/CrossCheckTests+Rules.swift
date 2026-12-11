//
//  CrossCheckTests+Rules.swift
//  SwiftStatsCoreTests
//
//  The cross-check's member rules 1–5 and its scope rules 8–10 on
//  hand-built facts (M7b, design §6.3, §9.2 "per-kind rules").
//

@testable import SwiftStatsCore
import Testing

/// Rules 1–5 and 8–10 (M7b design §6.3), each on hand-built facts where
/// it applies and, beside it, the same facts without the fact it reads:
/// rule 1 through a type's own `#if` and through an enclosing record's,
/// rule 2 for a plugin's types and imports, rule 3 for a type with no
/// index row, rule 4 for an index type no syntax type holds, rule 5 for a
/// key two USRs or two local syntax types hold, rule 8 and rule 1 for
/// syntax-only import pairs (rule 8 also for a module the toolchain
/// implies, conditional imports included: design errata E8 and E9), rule 9 for an index-only pair no file
/// imports, and rule 10 for a test target's edges.
extension CrossCheckTests {
    /// The parts of `identity` as the listings spell an endpoint.
    static func parts(_ identity: SyntaxTypeIdentity) -> [String] {
        [identity.module, identity.typePath, identity.typeFile, identity.kindClass.rawValue]
    }

    /// The edge item listing `source` → `target` on `side` with `kind`.
    static func edgeListing(
        _ side: String,
        _ kind: CrossCheckKind,
        _ source: SyntaxTypeIdentity,
        _ target: SyntaxTypeIdentity
    ) -> CrossCheckListing {
        CrossCheckListing(family: "edges", side: side, kind: kind.rawValue, key: parts(source) + parts(target))
    }

    /// The referrer item listing `source` of `target` on `side` with
    /// `kind`.
    static func referrerListing(
        _ side: String,
        _ kind: CrossCheckKind,
        _ target: SyntaxTypeIdentity,
        _ source: SyntaxTypeIdentity
    ) -> CrossCheckListing {
        CrossCheckListing(family: "referrers", side: side, kind: kind.rawValue, key: parts(target) + parts(source))
    }

    /// The listings of `facts`' cross-check in `family`.
    static func listings(_ facts: CrossCheckFacts, in family: CrossCheckFamily) -> [CrossCheckListing] {
        CrossCheck.make(facts).items.filter { $0.family == family }.map(CrossCheckListing.init)
    }

    /// Facts holding `Core.Ledger` on both sides and the syntax type
    /// `Core.Flagged`, with no index row, naming it.
    static func flaggedFacts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        facts.addBoth(CrossCheckSamples.nominal("Core", "Ledger"))
        let flagged = CrossCheckSamples.nominal("Core", "Flagged")
        facts.addSyntax(flagged)
        facts.syntaxEdges = [CrossCheckSamples.edge(flagged, CrossCheckSamples.nominal("Core", "Ledger"))]
        return facts
    }

    @Test("rule 1: a type with no index row whose primary record, or a record enclosing it, is under an #if")
    func buildConfiguration() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let flagged = CrossCheckSamples.nominal("Core", "Flagged")
        var own = Self.flaggedFacts()
        own.typeRecords = [
            CrossCheckSamples.record("Core", "Flagged", file: "Flagged.swift", lines: 1...3, ifConfig: true)
        ]
        var enclosed = Self.flaggedFacts()
        enclosed.typeRecords = [
            CrossCheckSamples.record("Core", "Wrapper", file: "Flagged.swift", lines: 1...9, ifConfig: true),
            CrossCheckSamples.record("Core", "Flagged", file: "Flagged.swift", lines: 1...3, ifConfig: false)
        ]
        var plain = Self.flaggedFacts()
        plain.typeRecords = [
            CrossCheckSamples.record("Core", "Flagged", file: "Flagged.swift", lines: 1...3, ifConfig: false)
        ]
        let expected = [
            Self.edgeListing("syntax", .buildConfiguration, flagged, ledger),
            Self.referrerListing("syntax", .buildConfiguration, ledger, flagged)
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(own)) == expected)
        #expect(CrossCheckListing.listings(CrossCheck.make(enclosed)) == expected)
        #expect(CrossCheckListing.listings(CrossCheck.make(plain)) == [
            Self.edgeListing("syntax", .noIndexValue, flagged, ledger),
            Self.referrerListing("syntax", .noIndexValue, ledger, flagged)
        ])
    }

    @Test("rule 2: a plugin's types and imports, before rule 3 for types the index doesn't read")
    func pluginTarget() {
        let helper = CrossCheckSamples.nominal("Plug", "Helper")
        let config = CrossCheckSamples.nominal("Plug", "Config")
        var facts = CrossCheckSamples.facts()
        facts.addSyntax(helper)
        facts.addSyntax(config)
        facts.syntaxEdges = [CrossCheckSamples.edge(helper, config)]
        facts.syntaxPairs = [CrossCheckSamples.pair("Plug", "PackagePlugin", facts: 1, conditional: 0)]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            CrossCheckListing(
                family: "modulePairs",
                side: "syntax",
                kind: "pluginTarget",
                key: ["Plug", "PackagePlugin"]
            ),
            Self.edgeListing("syntax", .pluginTarget, helper, config),
            Self.referrerListing("syntax", .pluginTarget, config, helper)
        ])
    }

    @Test("rule 3: a nominal type with no index row for another reason")
    func noIndexValue() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let lonely = CrossCheckSamples.nominal("Core", "Lonely")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addSyntax(lonely)
        facts.syntaxEdges = [CrossCheckSamples.edge(lonely, ledger)]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("syntax", .noIndexValue, lonely, ledger),
            Self.referrerListing("syntax", .noIndexValue, ledger, lonely)
        ])
    }

    @Test("rule 4: an index type whose key no syntax type holds")
    func noSyntaxValue() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let ghost = CrossCheckSamples.nominal("Core", "Ghost")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addIndex(ghost, cycle: nil)
        facts.typeEdges = [CrossCheckSamples.row(ghost, ledger, mask: CrossCheckSamples.plainMention)]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .noSyntaxValue, ghost, ledger),
            Self.referrerListing("index", .noSyntaxValue, ledger, ghost)
        ])
    }

    @Test("rule 5: a key two USRs hold, or two local syntax types, its endpoint naming how many")
    func identityShared() throws {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let twin = CrossCheckSamples.nominal("Core", "Twin")
        let first = CrossCheckSamples.local("Core", "Collector", in: "Core.Locals.first()")
        let second = CrossCheckSamples.local("Core", "Collector", in: "Core.Locals.second()")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addSyntax(twin)
        facts.indexTypes += [
            CrossCheckSamples.indexType(twin, usr: "s:Twin1", cycle: nil),
            CrossCheckSamples.indexType(twin, usr: "s:Twin2", cycle: nil)
        ]
        facts.typeEdges = [CrossCheckSamples.row(twin, ledger, mask: CrossCheckSamples.plainMention)]
        facts.addSyntax(first)
        facts.addSyntax(second)
        facts.addIndex(first, cycle: nil)
        facts.syntaxEdges = [CrossCheckSamples.edge(first, ledger), CrossCheckSamples.edge(second, ledger)]
        let block = CrossCheck.make(facts)
        let edges = block.items.filter { $0.family == .edges }

        #expect(CrossCheckListing.listings(block) == [
            Self.edgeListing("index", .identityShared, twin, ledger),
            Self.edgeListing("syntax", .identityShared, first, ledger),
            Self.referrerListing("index", .identityShared, ledger, twin),
            Self.referrerListing("syntax", .identityShared, ledger, first)
        ])
        guard case .indexEdge(let indexEdge) = try #require(edges.first).detail,
              case .syntaxEdge(let syntaxEdge) = try #require(edges.last).detail else {
            Issue.record("the edge items aren't an index edge and a syntax edge")
            return
        }
        #expect(indexEdge.source.sharedBy == 2 && indexEdge.source.localTo == nil && indexEdge.target.sharedBy == nil)
        #expect(syntaxEdge.source.sharedBy == 2 && syntaxEdge.source.localTo == nil && syntaxEdge.references == 2)
    }

    @Test("rules 8 and 1: a syntax-only system import is systemModule, under canImport too; other conditional ones not")
    func syntaxPairs() {
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [
            CrossCheckSamples.pair("Core", "Foundation", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Core", "Darwin", facts: 1, conditional: 1),
            CrossCheckSamples.pair("Ext", "Glibc", facts: 1, conditional: 1),
            CrossCheckSamples.pair("Core", "Mystery", facts: 2, conditional: 1),
            CrossCheckSamples.pair("Core", "Core", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Core", "Swift", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Ext", "_Concurrency", facts: 1, conditional: 0)
        ]
        facts.systemModules = [
            IndexSystemModule(module: "Core", systemModule: "Darwin"),
            IndexSystemModule(module: "Core", systemModule: "Foundation")
        ]
        let block = CrossCheck.make(facts)
        let listing = { (kind: String, key: [String]) in
            CrossCheckListing(family: "modulePairs", side: "syntax", kind: kind, key: key)
        }

        #expect(Self.listings(facts, in: .modulePairs) == [
            listing("buildConfiguration", ["Ext", "Glibc"]),
            listing("systemModule", ["Core", "Darwin"]),
            listing("systemModule", ["Core", "Foundation"]),
            listing("unclassified", ["Core", "Mystery"])
        ])
        #expect(block.excluded == CrossCheckReport.Excluded(selfPairs: 1, implicitModulePairs: 2))
        #expect(block.agreements.first == CrossCheckReport.Agreement(family: .modulePairs, count: 0))
    }

    @Test("""
        rule 8: a syntax-only import of a module the toolchain implies is systemModule, conditional or not \
        (rule 1 leaves it alone, erratum E9), unless a target is so named
        """)
    func toolchainModules() {
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [
            CrossCheckSamples.pair("Core", "SwiftShims", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Ext", "Builtin", facts: 3, conditional: 3),
            CrossCheckSamples.pair("Ext", "SwiftShims", facts: 1, conditional: 1),
            CrossCheckSamples.pair("Core", "BuiltinKit", facts: 1, conditional: 1),
            CrossCheckSamples.pair("Core", "SwiftShimsKit", facts: 1, conditional: 0)
        ]
        var named = facts
        named.targets.append(CrossCheckFacts.Target(name: "SwiftShims", isTest: false, isPlugin: false))
        let listing = { (kind: String, key: [String]) in
            CrossCheckListing(family: "modulePairs", side: "syntax", kind: kind, key: key)
        }

        #expect(Self.listings(facts, in: .modulePairs) == [
            listing("buildConfiguration", ["Core", "BuiltinKit"]),
            listing("systemModule", ["Core", "SwiftShims"]),
            listing("systemModule", ["Ext", "Builtin"]),
            listing("systemModule", ["Ext", "SwiftShims"]),
            listing("unclassified", ["Core", "SwiftShimsKit"])
        ])
        #expect(Self.listings(named, in: .modulePairs) == [
            listing("buildConfiguration", ["Core", "BuiltinKit"]),
            listing("buildConfiguration", ["Ext", "SwiftShims"]),
            listing("systemModule", ["Ext", "Builtin"]),
            listing("unclassified", ["Core", "SwiftShims"]),
            listing("unclassified", ["Core", "SwiftShimsKit"])
        ])
    }

    @Test("rule 9: an index-only pair no file imports is reexport; one a file imports is unclassified")
    func indexPairs() {
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Ext", toModule: "coupling_base", kind: .dependency, references: nil, files: 0),
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 3, files: 2),
            IndexModuleEdge(fromModule: "Core", toModule: "Shared", kind: .dependency, references: 1, files: 1)
        ]
        facts.syntaxPairs = [CrossCheckSamples.pair("Core", "Shared", facts: 1, conditional: 0)]
        let listing = { (kind: String, key: [String]) in
            CrossCheckListing(family: "modulePairs", side: "index", kind: kind, key: key)
        }

        #expect(Self.listings(facts, in: .modulePairs) == [
            listing("reexport", ["Ext", "coupling_base"]),
            listing("unclassified", ["Core", "Ext"])
        ])
        #expect(CrossCheck.make(facts).agreements.first?.count == 1)
    }

    @Test("rule 10: a test target's syntax edges are one testModules item with their count, never edges or referrers")
    func testScope() throws {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let helperA = CrossCheckSamples.nominal("CoreTests", "HelperA")
        let helperB = CrossCheckSamples.nominal("CoreTests", "HelperB")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addSyntax(helperA)
        facts.addSyntax(helperB)
        facts.syntaxEdges = [
            CrossCheckSamples.edge(helperA, helperB),
            CrossCheckSamples.edge(helperB, helperA),
            CrossCheckSamples.edge(helperA, ledger)
        ]
        facts.syntaxCycles = [[helperA, helperB]]
        let block = CrossCheck.make(facts)

        #expect(CrossCheckListing.listings(block) == [
            CrossCheckListing(family: "testModules", side: "syntax", kind: "testScope", key: ["CoreTests"])
        ])
        guard case .testModule(let module) = try #require(block.items.first).detail else {
            Issue.record("the item isn't a testModules item")
            return
        }
        #expect(module.syntaxEdges == 3)
    }
}
