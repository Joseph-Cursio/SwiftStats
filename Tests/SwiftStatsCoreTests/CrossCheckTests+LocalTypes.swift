//
//  CrossCheckTests+LocalTypes.swift
//  SwiftStatsCoreTests
//
//  The cross-check's rule 13, `localTypePlacement`, on hand-built facts
//  (M7b, design §6.3, erratum E5, decided 2026-12-10; step 11).
//

@testable import SwiftStatsCore
import Testing

/// Rule 13 (M7b design §6.3, erratum E5): a local type's stored properties
/// lie in no record of the local type, so M7 credits their mentions to the
/// enclosing function's type and SwiftCodeMetrics to the local type. An
/// index-only edge A → B is `localTypePlacement` when a syntax edge L → B
/// exists, by full identity, from a local type L whose owner is A,
/// whatever the edge's mask; its referrer follows the edge. Here L's
/// `localTo` record has a type path, which gives the owner; the other
/// owner steps are `CrossCheckTests+LocalOwners` and
/// `CrossCheckTests+OwnerBranches`. The syntax-side twin, a
/// syntax-only L → B from an unshared local key, takes the kind when L's
/// owner has an index edge to B. A local type in a free function, or one
/// whose record is unknown, explains nothing. Rules 11, 12 and the rules
/// before them come first; rule 13 comes before the site, reference-class
/// and alias rules.
extension CrossCheckTests {
    /// The masks rule 13 wins over, as bit names added to `edge`,
    /// `sameTarget` and `ownerTarget`, with the kind each gives without a
    /// local type (rules 14, 15, 20, 21, 26, and none for the fixture's
    /// own mask).
    static let localMasks: [(names: [String], alone: CrossCheckKind)] = [
        (["typeMention", "siteQualifier"], .qualifierReference),
        (["typeMention", "siteSignature"], .signatureExpression),
        (["implicit", "member"], .inferredReceiver),
        (["memberCase"], .implicitMemberCase),
        (["implicit"], .implicitOnly),
        (["implicit", "typeMention", "sitePlain", "member"], .unclassified)
    ]

    /// `Core.Host`, `Core.Ledger` and a local `Core.Collector` in
    /// `Core.Host.make()` on both sides, the function record's type `Host`;
    /// the syntax side has `Collector → Ledger`, the index `Host → Ledger`
    /// with `mask`.
    static func localFacts(_ mask: TypeEdgeMask) -> CrossCheckFacts {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        var facts = CrossCheckSamples.facts()
        for identity in [host, ledger, collector] {
            facts.addBoth(identity)
        }
        facts.functionTypes["Core.Host.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Host",
            typeFile: nil
        )
        facts.syntaxEdges = [CrossCheckSamples.edge(collector, ledger)]
        facts.typeEdges = [CrossCheckSamples.row(host, ledger, mask: mask)]
        return facts
    }

    @Test("rule 13: an index edge from a local type's owner to what it names, its referrer and the twin")
    func localTypePlacement() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")

        #expect(CrossCheckListing.listings(CrossCheck.make(Self.localFacts(CrossCheckSamples.plainMention))) == [
            Self.edgeListing("index", .localTypePlacement, host, ledger),
            Self.edgeListing("syntax", .localTypePlacement, collector, ledger),
            Self.referrerListing("index", .localTypePlacement, ledger, host),
            Self.referrerListing("syntax", .localTypePlacement, ledger, collector)
        ])
    }

    @Test("rule 13 as on the fixture: two local Collectors share a key, so the twin is identityShared (rule 5)")
    func localTypePlacementShared() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let first = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        let second = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.other()")
        var facts = Self.localFacts([.edge, .sameTarget, .ownerTarget, .implicit, .typeMention, .sitePlain, .member])
        facts.addSyntax(second)
        facts.functionTypes["Core.Host.other()"] = facts.functionTypes["Core.Host.make()"]
        facts.syntaxEdges.append(CrossCheckSamples.edge(second, ledger))

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("syntax", .identityShared, first, ledger),
            Self.edgeListing("index", .localTypePlacement, host, ledger),
            Self.referrerListing("syntax", .identityShared, ledger, first),
            Self.referrerListing("index", .localTypePlacement, ledger, host)
        ])
    }

    @Test("rule 13 reads no mask: it comes before the site, reference-class and alias rules", arguments: localMasks)
    func localBeforeMaskRules(names: [String], alone: CrossCheckKind) throws {
        let mask = try #require(TypeEdgeMask(names: names)).union([.edge, .sameTarget, .ownerTarget])
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        var unexplained = Self.localFacts(mask)
        unexplained.functionTypes = [:]

        #expect(Self.listings(Self.localFacts(mask), in: .edges).first
            == Self.edgeListing("index", .localTypePlacement, host, ledger))
        #expect(Self.listings(unexplained, in: .edges).first == Self.edgeListing("index", alone, host, ledger))
    }

    @Test("nestingFamily (12) before localTypePlacement (13): a local type naming a type of its owner's family")
    func familyBeforeLocal() {
        let outer = CrossCheckSamples.nominal("Core", "Outer")
        let inner = CrossCheckSamples.nominal("Core", "Outer.Inner")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Outer.make()")
        var facts = CrossCheckSamples.facts()
        for identity in [outer, inner, collector] {
            facts.addBoth(identity)
        }
        facts.functionTypes["Core.Outer.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Outer",
            typeFile: nil
        )
        facts.syntaxEdges = [CrossCheckSamples.edge(collector, inner)]
        facts.typeEdges = [CrossCheckSamples.row(outer, inner, mask: CrossCheckSamples.plainMention)]

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("index", .nestingFamily, outer, inner),
            Self.edgeListing("syntax", .localTypePlacement, collector, inner)
        ])
    }

    @Test("crossModule (7) before localTypePlacement (13): the local type's owner in another module")
    func crossModuleBeforeLocal() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        let collector = CrossCheckSamples.local("Ext", "Collector", in: "Ext.Auditor.make()")
        var facts = CrossCheckSamples.facts()
        for identity in [ledger, auditor, collector] {
            facts.addBoth(identity)
        }
        facts.functionTypes["Ext.Auditor.make()"] = CrossCheckFacts.FunctionType(
            module: "Ext",
            typePath: "Auditor",
            typeFile: nil
        )
        facts.syntaxEdges = [CrossCheckSamples.edge(collector, ledger)]
        facts.typeEdges = [
            CrossCheckSamples.row(auditor, ledger, mask: [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain])
        ]

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("index", .crossModule, auditor, ledger),
            Self.edgeListing("syntax", .localTypePlacement, collector, ledger)
        ])
    }

    @Test("rule 13's twin comes before typealiasExpansion (24): a local type's edge spelled through an alias")
    func twinBeforeAlias() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        var facts = Self.localFacts(CrossCheckSamples.plainMention)
        facts.syntaxEdges = [CrossCheckSamples.edge(collector, ledger, kinds: ["typealias"], aliasOnly: true)]
        var alone = facts
        alone.typeEdges = []

        let twin = Self.edgeListing("syntax", .localTypePlacement, collector, ledger)
        let aliased = Self.edgeListing("syntax", .typealiasExpansion, collector, ledger)

        #expect(Self.listings(facts, in: .edges).last == twin)
        #expect(Self.listings(alone, in: .edges) == [aliased])
    }

    @Test("""
        rule 13 explains nothing for a local type of a free function, an unknown record, another type's local type \
        or a twin whose owner has no index edge
        """)
    func localTypePlacementNot() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        var free = Self.localFacts(CrossCheckSamples.plainMention)
        free.functionTypes["Core.Host.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: nil,
            typeFile: nil
        )
        var unknown = Self.localFacts(CrossCheckSamples.plainMention)
        unknown.functionTypes = [:]
        var other = Self.localFacts(CrossCheckSamples.plainMention)
        other.functionTypes["Core.Host.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Other",
            typeFile: nil
        )
        var noIndexEdge = Self.localFacts(CrossCheckSamples.plainMention)
        noIndexEdge.typeEdges = []
        let neither = [
            Self.edgeListing("index", .unclassified, host, ledger),
            Self.edgeListing("syntax", .unclassified, collector, ledger)
        ]

        #expect(Self.listings(free, in: .edges) == neither)
        #expect(Self.listings(unknown, in: .edges) == neither)
        #expect(Self.listings(other, in: .edges) == neither)
        #expect(Self.listings(noIndexEdge, in: .edges) == [neither[1]])
    }

    @Test("rule 13 reads syntax edges by full identity: one of two local types sharing a key explains only its owner")
    func localTypePlacementByIdentity() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let other = CrossCheckSamples.nominal("Core", "Other")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let hosted = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        let elsewhere = CrossCheckSamples.local("Core", "Collector", in: "Core.Other.make()")
        var facts = Self.localFacts(CrossCheckSamples.plainMention)
        facts.addBoth(other)
        facts.addSyntax(elsewhere)
        facts.functionTypes["Core.Other.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Other",
            typeFile: nil
        )
        facts.syntaxEdges = [CrossCheckSamples.edge(elsewhere, ledger)]
        facts.typeEdges.append(CrossCheckSamples.row(other, ledger, mask: CrossCheckSamples.plainMention))

        #expect(hosted.typePath == elsewhere.typePath)
        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .identityShared, elsewhere, ledger),
            Self.edgeListing("index", .localTypePlacement, other, ledger),
            Self.edgeListing("index", .unclassified, host, ledger)
        ])
    }
}
