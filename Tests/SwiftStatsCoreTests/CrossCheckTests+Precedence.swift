//
//  CrossCheckTests+Precedence.swift
//  SwiftStatsCoreTests
//
//  The cross-check's precedence pairs on hand-built facts (M7b, design
//  §6.3, §9.2 "per-kind rules": C2, C4, C10).
//

@testable import SwiftStatsCore
import Testing

/// Where two rules apply, the first in list order wins (M7b design §6.3):
/// cross-module before extension placement, for an edge and its referrer;
/// `crossModuleCycle` before `crossModule` for a cycle; nesting family
/// before qualifier; an extension group, skipping rules 1–5 (C4), to rule
/// 11; a qualifier with members still a qualifier (C2); a system module
/// imported under `canImport` `systemModule`, not `buildConfiguration`
/// (C10); and a plugin's type under an `#if` `buildConfiguration`.
extension CrossCheckTests {
    @Test("crossModule (7) before extensionPlacement (11): an edge both crossing modules and from a foreign extension")
    func crossModuleBeforePlacement() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        facts.typeEdges = [
            CrossCheckSamples.row(
                ledger,
                auditor,
                mask: [.edge, .sameTarget, .foreignTarget, .typeMention, .siteForeignPlain]
            )
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .crossModule, ledger, auditor),
            Self.referrerListing("index", .crossModule, auditor, ledger)
        ])
    }

    @Test("crossModuleCycle (6) before crossModule (7): an index cycle across modules, its edges crossModule")
    func crossModuleCycleFirst() throws {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        var facts = CrossCheckSamples.facts()
        facts.addSyntax(ledger)
        facts.addSyntax(auditor)
        facts.addIndex(ledger, cycle: 1)
        facts.addIndex(auditor, cycle: 1)
        facts.typeEdges = [
            CrossCheckSamples.row(auditor, ledger, mask: [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain]),
            CrossCheckSamples.row(
                ledger,
                auditor,
                mask: [.edge, .sameTarget, .foreignTarget, .typeMention, .siteForeignPlain]
            )
        ]
        let block = CrossCheck.make(facts)
        let cycle = try #require(block.items.last)

        #expect(CrossCheckListing.listings(block) == [
            Self.edgeListing("index", .crossModule, ledger, auditor),
            Self.edgeListing("index", .crossModule, auditor, ledger),
            Self.referrerListing("index", .crossModule, auditor, ledger),
            CrossCheckListing(
                family: "cycles",
                side: "index",
                kind: "crossModuleCycle",
                key: Self.parts(ledger) + Self.parts(auditor)
            )
        ])
        guard case .cycle(let detail, _) = cycle.detail else {
            Issue.record("the last item isn't a cycle")
            return
        }
        #expect(detail.overlapping.isEmpty)
        #expect(block.agreements.map(\.count) == [0, 20, 0, 0, 0])
    }

    @Test("nestingFamily (12) before qualifierReference (14): a qualifier edge inside one family")
    func familyBeforeQualifier() {
        let inner = CrossCheckSamples.nominal("Core", "Outer.InnerA")
        let other = CrossCheckSamples.nominal("Core", "Outer.InnerB")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(inner)
        facts.addBoth(other)
        facts.typeEdges = [
            CrossCheckSamples.row(inner, other, mask: [.edge, .sameTarget, .ownerTarget, .typeMention, .siteQualifier])
        ]

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .nestingFamily, inner, other)])
    }

    @Test("an extension group source skips rules 1–5 to rule 11, though no index row holds it (C4)")
    func groupToPlacement() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let array = CrossCheckSamples.group("Core", "Array")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addSyntax(array)
        facts.syntaxEdges = [CrossCheckSamples.edge(array, ledger, kinds: ["constraint"], aliasOnly: false)]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("syntax", .extensionPlacement, array, ledger),
            Self.referrerListing("syntax", .extensionPlacement, ledger, array)
        ])
    }

    @Test("a qualifier edge whose members come through inferred receivers stays qualifierReference (C2)")
    func qualifierWithMembers() {
        let checkout = CrossCheckSamples.nominal("Core", "CheckoutTwo")
        let shop = CrossCheckSamples.nominal("Core", "Shop")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(checkout)
        facts.addBoth(shop)
        facts.typeEdges = [
            CrossCheckSamples.row(
                checkout,
                shop,
                mask: [.edge, .sameTarget, .ownerTarget, .implicit, .typeMention, .siteQualifier, .member]
            )
        ]

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .qualifierReference, checkout, shop)])
    }

    @Test("a system module imported only under canImport is systemModule, not buildConfiguration (C10)")
    func conditionalSystemModule() {
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [CrossCheckSamples.pair("Core", "Darwin", facts: 1, conditional: 1)]
        let listing = { (kind: String) in
            CrossCheckListing(family: "modulePairs", side: "syntax", kind: kind, key: ["Core", "Darwin"])
        }

        #expect(Self.listings(facts, in: .modulePairs) == [listing("buildConfiguration")])
        facts.systemModules = [IndexSystemModule(module: "Core", systemModule: "Darwin")]
        #expect(Self.listings(facts, in: .modulePairs) == [listing("systemModule")])
    }

    @Test("buildConfiguration (1) before pluginTarget (2) before noIndexValue (3), for a plugin type under an #if")
    func memberRuleOrder() {
        let helper = CrossCheckSamples.nominal("Plug", "Helper")
        let config = CrossCheckSamples.nominal("Plug", "Config")
        var facts = CrossCheckSamples.facts()
        facts.addSyntax(helper)
        facts.addSyntax(config)
        facts.syntaxEdges = [CrossCheckSamples.edge(helper, config)]
        let plugin = Self.listings(facts, in: .edges)
        facts.typeRecords = [
            CrossCheckSamples.record("Plug", "Helper", file: "Helper.swift", lines: 1...4, ifConfig: true)
        ]

        #expect(plugin == [Self.edgeListing("syntax", .pluginTarget, helper, config)])
        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("syntax", .buildConfiguration, helper, config)])
    }
}
