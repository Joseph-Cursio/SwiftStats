//
//  CrossCheckTests+Edges.swift
//  SwiftStatsCoreTests
//
//  The cross-check's edge and referrer rules 7 and 11–27 on hand-built
//  facts (M7b, design §6.3, §9.2 "per-kind rules").
//

@testable import SwiftStatsCore
import Testing

/// Rules 7 and 11–27 (M7b design §6.3) on hand-built facts: an index-only
/// edge between two types of `Core` with distinct outermost names, both on
/// both sides, takes the kind its mask's bits decide, and the referrer it
/// implies the same; an edge across modules is `crossModule`; one only
/// another target's extension makes, `extensionPlacement`; one inside a
/// nesting family, through a nested path, a `nested` bit or a local type's
/// function, or from a private, so file-scoped, member of the family,
/// `nestingFamily`; a container row `ownerlessReferrer`; and a syntax-only
/// edge spelled through a typealias, its own or an enclosing type's,
/// `typealiasExpansion` (design erratum E8). `implicit` beside a plain type
/// mention is not rule 27's "only implicit" (review finding 2).
extension CrossCheckTests {
    /// Index-only edge masks, as bit names added to `edge`, `sameTarget`
    /// and `ownerTarget`, with the kind each decides.
    static let maskKinds: [(names: [String], kind: CrossCheckKind)] = [
        (["typeMention", "siteQualifier"], .qualifierReference),
        (["typeMention", "siteQualifier", "member"], .qualifierReference),
        (["typeMention", "siteSignature", "implicit", "member"], .signatureExpression),
        (["typeMention", "siteExtensionHead"], .signatureExpression),
        (["typeMention", "siteSignature", "siteQualifier"], .signatureExpression),
        (["typeMention", "siteExtensionHead", "siteSignature", "siteQualifier"], .signatureExpression),
        (["typeMention", "siteAttributeName"], .attributeName),
        (["typeMention", "siteAttributeName", "implicit", "member"], .attributeName),
        (["typeMention", "siteAttributeName", "siteSignature"], .attributeName),
        (["typeMention", "siteAttributeName", "siteQualifier"], .attributeName),
        (["typeMention", "siteAttributeName", "siteExtensionHead"], .attributeName),
        (["typeMention", "siteAttributeName", "sitePlain"], .unclassified),
        (["typeMention", "siteAttributeName", "siteSignature", "sitePlain"], .unclassified),
        (["typeMention", "siteQualifier", "sitePlain"], .unclassified),
        (["typeMention", "siteSignature", "sitePlain"], .unclassified),
        (["typeMention"], .unclassified),
        (["typeMention", "sitePlain", "member"], .unclassified),
        (["implicit", "member"], .inferredReceiver),
        (["member"], .inferredReceiver),
        (["member", "memberCase"], .inferredReceiver),
        (["memberCase"], .implicitMemberCase),
        (["memberCase", "implicit"], .implicitMemberCase),
        (["implicit"], .implicitOnly),
        (["implicit", "typeMention", "sitePlain"], .unclassified),
        (["implicit", "typeMention", "sitePlain", "member"], .unclassified),
        (["implicit", "typeMention", "siteQualifier"], .qualifierReference),
        ([], .unclassified),
        (["foreignTarget", "typeMention", "sitePlain"], .unclassified),
        (["foreignTarget", "typeMention", "siteForeignPlain"], .extensionPlacement),
        (["foreignTarget", "typeMention", "siteSignature", "siteForeignPlain"], .extensionPlacement),
        (["foreignTarget", "typeMention", "siteAttributeName", "siteForeignPlain"], .extensionPlacement),
        (["foreignTarget", "implicit", "typeMention", "member", "siteForeignPlain"], .extensionPlacement),
        (["foreignTarget", "typeMention", "sitePlain", "siteForeignPlain"], .unclassified),
        (["foreignTarget", "typeMention", "siteSignature"], .signatureExpression),
        (["nested", "typeMention", "sitePlain"], .nestingFamily),
        (["nested", "typeMention", "siteAttributeName"], .nestingFamily)
    ]

    /// Facts holding `Core.Alpha` and `Core.Beta` on both sides, the index
    /// alone holding the edge `Alpha → Beta` with `mask`.
    static func pairFacts(_ mask: TypeEdgeMask) -> CrossCheckFacts {
        let alpha = CrossCheckSamples.nominal("Core", "Alpha")
        let beta = CrossCheckSamples.nominal("Core", "Beta")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(alpha)
        facts.addBoth(beta)
        facts.typeEdges = [CrossCheckSamples.row(alpha, beta, mask: mask)]
        return facts
    }

    @Test("an index-only edge's mask decides its kind, and its referrer's", arguments: maskKinds)
    func maskKind(names: [String], kind: CrossCheckKind) throws {
        let mask = try #require(TypeEdgeMask(names: names)).union([.edge, .sameTarget, .ownerTarget])
        let alpha = CrossCheckSamples.nominal("Core", "Alpha")
        let beta = CrossCheckSamples.nominal("Core", "Beta")

        #expect(CrossCheckListing.listings(CrossCheck.make(Self.pairFacts(mask))) == [
            Self.edgeListing("index", kind, alpha, beta),
            Self.referrerListing("index", kind, beta, alpha)
        ])
    }

    @Test("rule 7: an index-only edge across production modules, with no referrer when no row is same-target")
    func crossModule() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        facts.typeEdges = [
            CrossCheckSamples.row(auditor, ledger, mask: [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain])
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .crossModule, auditor, ledger)
        ])
    }

    /// A scan's row of a type that names another in its target has `edge` too,
    /// and the edge's kind is then the referrer's. With no such bit the rule's
    /// own words for a referrer decide.
    @Test("rule 7: an index-only referrer in another module, with no edge that says so")
    func crossModuleReferrer() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        facts.typeEdges = [
            CrossCheckSamples.row(auditor, ledger, mask: [.sameTarget, .foreignTarget, .typeMention, .siteForeignPlain])
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.referrerListing("index", .crossModule, ledger, auditor)
        ])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 11: an index-only edge only another target's extension makes, foreignTarget and not ownerTarget")
    func extensionPlacementIndex() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let shop = CrossCheckSamples.nominal("Core", "Shop")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(shop)
        facts.typeEdges = [
            CrossCheckSamples.row(
                ledger,
                shop,
                mask: [.edge, .otherTarget, .foreignTarget, .typeMention, .siteForeignPlain]
            )
        ]
        var owned = facts
        owned.typeEdges = [
            CrossCheckSamples.row(
                ledger,
                shop,
                mask: [
                    .edge, .otherTarget, .foreignTarget, .ownerTarget, .typeMention, .sitePlain, .siteForeignPlain
                ]
            )
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .extensionPlacement, ledger, shop)
        ])
        #expect(CrossCheckListing.listings(CrossCheck.make(owned)) == [
            Self.edgeListing("index", .unclassified, ledger, shop)
        ])
    }

    @Test("rule 12: an index-only edge inside one nesting family, by path or by a local type's function")
    func nestingFamily() {
        let inner = CrossCheckSamples.nominal("Core", "Outer.InnerA")
        let other = CrossCheckSamples.nominal("Core", "Outer.InnerB")
        let host = CrossCheckSamples.nominal("Core", "Host")
        let collector = CrossCheckSamples.local("Core", "Collector", in: "Core.Host.make()")
        var facts = CrossCheckSamples.facts()
        for identity in [inner, other, host, collector] {
            facts.addBoth(identity)
        }
        facts.functionTypes["Core.Host.make()"] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Host",
            typeFile: nil
        )
        facts.typeEdges = [
            CrossCheckSamples.row(inner, other, mask: CrossCheckSamples.plainMention),
            CrossCheckSamples.row(host, collector, mask: CrossCheckSamples.plainMention)
        ]
        var unrelated = facts
        unrelated.functionTypes = [:]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .nestingFamily, host, collector),
            Self.edgeListing("index", .nestingFamily, inner, other),
            Self.referrerListing("index", .nestingFamily, collector, host),
            Self.referrerListing("index", .nestingFamily, other, inner)
        ])
        #expect(Self.listings(unrelated, in: .edges) == [
            Self.edgeListing("index", .nestingFamily, inner, other),
            Self.edgeListing("index", .unclassified, host, collector)
        ])
    }

    @Test("rule 12: a private, file-scoped member meets its outer type's family; two files that differ don't")
    func nestingFamilyPrivate() {
        let hidden = CrossCheckSamples.fileScoped("Core", "Outer.Hidden", file: "Sources/Core/Outer.swift")
        let shown = CrossCheckSamples.nominal("Core", "Outer.Shown")
        let stray = CrossCheckSamples.fileScoped("Core", "Outer.Stray", file: "Sources/Core/Other.swift")
        var facts = CrossCheckSamples.facts()
        for identity in [hidden, shown, stray] {
            facts.addBoth(identity)
        }
        facts.typeEdges = [
            CrossCheckSamples.row(hidden, shown, mask: CrossCheckSamples.plainMention),
            CrossCheckSamples.row(stray, hidden, mask: CrossCheckSamples.plainMention)
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            Self.edgeListing("index", .nestingFamily, hidden, shown),
            Self.edgeListing("index", .unclassified, stray, hidden),
            Self.referrerListing("index", .nestingFamily, shown, hidden),
            Self.referrerListing("index", .unclassified, hidden, stray)
        ])
    }

    @Test("rule 17: a container row of a type's own target is an ownerlessReferrer, and no edge")
    func ownerlessReferrer() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let container = "record:Core::func makeLedger() -> Ledger"
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.typeEdges = [
            CrossCheckSamples.containerRow(container, ledger, mask: [.sameTarget, .typeMention, .sitePlain]),
            CrossCheckSamples.containerRow("file:Other.swift", ledger, mask: [.otherTarget, .typeMention, .sitePlain])
        ]

        #expect(CrossCheckListing.listings(CrossCheck.make(facts)) == [
            CrossCheckListing(
                family: "referrers",
                side: "index",
                kind: "ownerlessReferrer",
                key: Self.parts(ledger) + [container]
            )
        ])
    }

    @Test("rule 25: a syntax-only edge with a typealias kind, or spelled only through one, is typealiasExpansion")
    func typealiasExpansion() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let archive = CrossCheckSamples.nominal("Core", "Archive")
        let report = CrossCheckSamples.nominal("Core", "Report")
        let plain = CrossCheckSamples.nominal("Core", "Plain")
        var facts = CrossCheckSamples.facts()
        for identity in [ledger, archive, report, plain] {
            facts.addBoth(identity)
        }
        facts.syntaxEdges = [
            CrossCheckSamples.edge(archive, ledger, kinds: ["stored_property", "typealias"], aliasOnly: false),
            CrossCheckSamples.edge(report, ledger, kinds: ["stored_property"], aliasOnly: true),
            CrossCheckSamples.edge(plain, ledger, kinds: ["stored_property"], aliasOnly: false)
        ]

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .typealiasExpansion, archive, ledger),
            Self.edgeListing("syntax", .typealiasExpansion, report, ledger),
            Self.edgeListing("syntax", .unclassified, plain, ledger)
        ])
        #expect(Self.listings(facts, in: .referrers).map(\.kind) == [
            "typealiasExpansion", "typealiasExpansion", "unclassified"
        ])
    }

    @Test("rule 25: a syntax-only edge into a type an enclosing type's typealias edge reaches is typealiasExpansion")
    func typealiasThroughEnclosing() {
        let seed = CrossCheckSamples.nominal("Core", "Stub.Seed")
        let emitter = CrossCheckSamples.nominal("Core", "Emitter")
        let inputs = CrossCheckSamples.nominal("Core", "Emitter.Inputs")
        let lookalike = CrossCheckSamples.nominal("Core", "EmitterTwo.Inputs")
        let holder = CrossCheckSamples.nominal("Core", "Holder")
        let part = CrossCheckSamples.nominal("Core", "Holder.Part")
        var facts = CrossCheckSamples.facts()
        for identity in [seed, emitter, inputs, lookalike, holder, part] {
            facts.addBoth(identity)
        }
        facts.syntaxEdges = [
            CrossCheckSamples.edge(emitter, seed, kinds: ["typealias"], aliasOnly: false),
            CrossCheckSamples.edge(inputs, seed),
            CrossCheckSamples.edge(lookalike, seed),
            CrossCheckSamples.edge(holder, seed),
            CrossCheckSamples.edge(part, seed)
        ]
        facts.typeEdges = [
            CrossCheckSamples.row(emitter, seed, mask: CrossCheckSamples.plainMention),
            CrossCheckSamples.row(holder, seed, mask: CrossCheckSamples.plainMention)
        ]

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .typealiasExpansion, inputs, seed),
            Self.edgeListing("syntax", .unclassified, lookalike, seed),
            Self.edgeListing("syntax", .unclassified, part, seed)
        ])
        #expect(Self.listings(facts, in: .referrers) == [
            Self.referrerListing("syntax", .typealiasExpansion, seed, inputs),
            Self.referrerListing("syntax", .unclassified, seed, lookalike),
            Self.referrerListing("syntax", .unclassified, seed, part)
        ])
    }

    @Test("rule 25: a plain type encloses a private one of any file, a private type only one of its own file")
    func typealiasThroughEnclosingPrivate() {
        let seed = CrossCheckSamples.nominal("Core", "Stub.Seed")
        let emitter = CrossCheckSamples.nominal("Core", "Emitter")
        let hidden = CrossCheckSamples.fileScoped("Core", "Emitter.Hidden", file: "Emitter.swift")
        let box = CrossCheckSamples.fileScoped("Core", "Box", file: "Box.swift")
        let inner = CrossCheckSamples.fileScoped("Core", "Box.Inner", file: "Box.swift")
        let stray = CrossCheckSamples.fileScoped("Core", "Box.Stray", file: "Other.swift")
        var facts = CrossCheckSamples.facts()
        for identity in [seed, emitter, hidden, box, inner, stray] {
            facts.addBoth(identity)
        }
        facts.syntaxEdges = [emitter, box].map { outer in
            CrossCheckSamples.edge(outer, seed, kinds: ["typealias"], aliasOnly: false)
        } + [hidden, inner, stray].map { CrossCheckSamples.edge($0, seed) }
        facts.typeEdges = [emitter, box].map { outer in
            CrossCheckSamples.row(outer, seed, mask: CrossCheckSamples.plainMention)
        }

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .typealiasExpansion, inner, seed),
            Self.edgeListing("syntax", .typealiasExpansion, hidden, seed),
            Self.edgeListing("syntax", .unclassified, stray, seed)
        ])
        #expect(Self.matchesReference(facts))
    }

    @Test("an index edge's rows merge under its key: the masks OR-ed, the rows counted, the first position kept")
    func mergedRows() throws {
        let alpha = CrossCheckSamples.nominal("Core", "Alpha")
        let beta = CrossCheckSamples.nominal("Core", "Beta")
        var facts = Self.pairFacts([.edge, .sameTarget, .ownerTarget, .implicit])
        facts.indexTypes.append(CrossCheckSamples.indexType(alpha, usr: "s:Alpha2", cycle: nil))
        facts.typeEdges.append(CrossCheckFacts.TypeEdge(
            target: CrossCheckSamples.key(beta),
            source: CrossCheckSamples.key(alpha),
            container: nil,
            mask: [.edge, .sameTarget, .ownerTarget, .member],
            file: "Alpha.swift",
            line: 2,
            column: 9
        ))
        let block = CrossCheck.make(facts)
        guard case .indexEdge(let edge) = try #require(block.items.first).detail else {
            Issue.record("the first item isn't an index edge")
            return
        }

        #expect(block.items.first?.kind == .identityShared)
        #expect(edge.rows == 2 && edge.line == 2 && edge.column == 9 && edge.file == "Alpha.swift")
        #expect(edge.mask == ["edge", "sameTarget", "ownerTarget", "implicit", "member"])
    }
}
