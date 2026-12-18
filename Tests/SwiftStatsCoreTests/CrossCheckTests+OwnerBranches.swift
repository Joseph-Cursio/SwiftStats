//
//  CrossCheckTests+OwnerBranches.swift
//  SwiftStatsCoreTests
//
//  Rule 13's owner in an extension's static stored property's initial
//  value, and the type record on which no single key stands, on hand-built
//  facts (M7b, design §6.3, erratum E5; the audit's findings 1, 2 and 5).
//

@testable import SwiftStatsCore
import Testing

/// When no function record with a type path, no enclosing type record and
/// no record up the `parentKey` chain gives a local type L an owner, and
/// the innermost record holding L's is an extension's, L's owner is the
/// type the extension names, as M7 credits an extension's head: the
/// nominal type of L's target with the record's name as type path,
/// file-scoped in the record's file first; none when L's target has no
/// such type. When the innermost record is a type's, the one key standing
/// on it decides: with none or two the owner is none, and the `parentKey`
/// chain isn't walked.
extension CrossCheckTests {
    /// The SwiftCodeMetrics key of a static stored property's initial value
    /// in an extension of `Core.Host`, which no record has. It has no
    /// `<context>` token, as when the value's closure branches; with one that
    /// doesn't, the key has the token. No rule reads it.
    static let staticContext = "Core::Host::static let value: Int = <initializer>"
    /// Where `Host`'s record is, in `Host.swift`.
    static let hostLines = 1...3
    /// Where the extension record is, in `Host+Ext.swift`.
    static let extensionLines = 1...10
    /// Where `Spark`'s record is, inside the extension record.
    static let sparkLines = 3...5
    /// Where `Host`'s record is when the `parentKey` chain gives the owner.
    static let walkHostLines = 1...2
    /// Where `Deep`'s record is, below `Host`'s.
    static let deepLines = 5...6
    /// Where a type record holding `Deep`'s is.
    static let holdingLines = 4...9

    /// `Core.Host`'s record in `Host.swift`, an extension record of `name`
    /// over lines 1–10 of `Host+Ext.swift`, and `Spark`'s record inside it.
    static func extensionRecords(named name: String) -> [CrossCheckFacts.TypeRecord] {
        let spark = CrossCheckSamples.local("Core", "Spark", in: staticContext)
        return [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: hostLines, ifConfig: false),
            CrossCheckFacts.TypeRecord(
                module: "Core",
                name: name,
                file: "Host+Ext.swift",
                isExtension: true,
                isLocal: false,
                range: SourceSpan(
                    start: SourcePosition(line: extensionLines.lowerBound, column: 1),
                    end: SourcePosition(line: extensionLines.upperBound, column: CrossCheckSamples.recordEndColumn)
                ),
                hasIfConfig: false
            ),
            CrossCheckSamples.record(of: spark, file: "Host+Ext.swift", lines: sparkLines, ifConfig: false)
        ]
    }

    /// The local `Spark` declared in `scope`, on both sides with its record
    /// at line 3 of `Host+Ext.swift` inside an extension record of `name`,
    /// naming `Ledger`, with the index row `owner → Ledger`.
    static func extensionFacts(in scope: String, named name: String, owner: SyntaxTypeIdentity) -> CrossCheckFacts {
        let spark = CrossCheckSamples.local("Core", "Spark", in: scope)
        var facts = Self.ownedFacts(spark, file: "Host+Ext.swift", line: sparkLines.lowerBound, owner: owner)
        facts.typeRecords = Self.extensionRecords(named: name)
        return facts
    }

    /// `Deep`, local to a function nested in `Core.Host.outer()`, with its
    /// record at line 5 of `Host.swift` and `Host`'s at lines 1–2, so the
    /// `parentKey` chain gives `Host`, plus `extra` records.
    static func walkFacts(_ extra: [CrossCheckFacts.TypeRecord]) -> CrossCheckFacts {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let deep = CrossCheckSamples.local("Core", "Deep", in: "Core.Host.outer() / inner()")
        var facts = Self.ownedFacts(deep, file: "Host.swift", line: deepLines.lowerBound, owner: host)
        facts.functionTypes["Core.Host.outer()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.Host.outer() / inner()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.outer()"
        )
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: walkHostLines, ifConfig: false),
            CrossCheckSamples.record(of: deep, file: "Host.swift", lines: deepLines, ifConfig: false)
        ] + extra
        return facts
    }

    /// The index edges from both `Pair` keys to `Ledger`, of `kind`.
    static func pairListings(_ kind: CrossCheckKind) -> Set<CrossCheckListing> {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        return [
            Self.edgeListing("index", kind, CrossCheckSamples.nominal("Core", "Pair"), ledger),
            Self.edgeListing("index", kind, CrossCheckSamples.fileScoped("Core", "Pair", file: "Host.swift"), ledger)
        ]
    }

    @Test("rule 13: a local type in an extension's static stored property's initial value goes to the extended type")
    func extensionInitialValueOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let spark = CrossCheckSamples.local("Core", "Spark", in: Self.staticContext)
        let facts = Self.extensionFacts(in: Self.staticContext, named: "Host", owner: host)
        let external = Self.extensionFacts(in: Self.staticContext, named: "Int", owner: host)
        var unheld = facts
        unheld.typeRecords.removeAll(where: \.isExtension)

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: spark, owner: host))
        #expect(Self.listings(external, in: .edges) == Self.ownedListings(.unclassified, local: spark, owner: host))
        #expect(Self.listings(unheld, in: .edges) == Self.ownedListings(.unclassified, local: spark, owner: host))
    }

    @Test("rule 13: a local type in a function nested in an extension's static initializer goes to the extended type")
    func extensionNestedFunctionOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let helper = Self.staticContext + " / helper()"
        let spark = CrossCheckSamples.local("Core", "Spark", in: helper)
        var facts = Self.extensionFacts(in: helper, named: "Host", owner: host)
        facts.functionTypes[helper] = Self.function(nil, typeFile: nil, parentKey: nil)
        var external = facts
        external.typeRecords = Self.extensionRecords(named: "Int")

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: spark, owner: host))
        #expect(Self.listings(external, in: .edges) == Self.ownedListings(.unclassified, local: spark, owner: host))
    }

    /// The extended type is a nominal type that isn't local: an extension
    /// record named `Gadget` gives no owner when `Core`'s only `Gadget` is
    /// a local type, though its key is the one step 4 looks up.
    @Test("rule 13 takes an extension's type only in L's target, file-scoped in the extension's file before plain")
    func extendedTypeResolution() {
        let spark = CrossCheckSamples.local("Core", "Spark", in: Self.staticContext)
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let remote = CrossCheckSamples.nominal("Ext", "Remote")
        let foreign = Self.extensionFacts(in: Self.staticContext, named: "Remote", owner: remote)
        let hidden = CrossCheckSamples.fileScoped("Core", "Hidden", file: "Host+Ext.swift")
        let scoped = Self.extensionFacts(in: Self.staticContext, named: "Hidden", owner: hidden)
        let distant = CrossCheckSamples.fileScoped("Core", "Hidden", file: "Other.swift")
        let elsewhere = Self.extensionFacts(in: Self.staticContext, named: "Hidden", owner: distant)
        var both = scoped
        both.addBoth(CrossCheckSamples.nominal("Core", "Hidden"))
        let gadget = CrossCheckSamples.local("Core", "Gadget", in: "Core.make()")
        let local = Self.extensionFacts(in: Self.staticContext, named: "Gadget", owner: gadget)

        #expect(Self.listings(foreign, in: .edges).filter { $0.side == "syntax" } == [
            Self.edgeListing("syntax", .unclassified, spark, ledger)
        ])
        let placed = Self.ownedListings(.localTypePlacement, local: spark, owner: hidden)

        #expect(Self.listings(foreign, in: .edges).allSatisfy { $0.kind != CrossCheckKind.localTypePlacement.rawValue })
        #expect(Self.listings(scoped, in: .edges) == placed)
        #expect(Self.listings(elsewhere, in: .edges) == Self.ownedListings(.unclassified, local: spark, owner: distant))
        #expect(Self.listings(both, in: .edges) == placed)
        #expect(Self.listings(local, in: .edges) == Self.ownedListings(.unclassified, local: spark, owner: gadget))
    }

    @Test("rule 13: a type record holding L's on which no key stands gives no owner, and the chain isn't walked")
    func unheldTypeRecordOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let deep = CrossCheckSamples.local("Core", "Deep", in: "Core.Host.outer() / inner()")
        let ghost = CrossCheckSamples.record(
            "Core",
            "Ghost",
            file: "Host.swift",
            lines: Self.holdingLines,
            ifConfig: false
        )

        #expect(
            Self.listings(Self.walkFacts([]), in: .edges)
                == Self.ownedListings(.localTypePlacement, local: deep, owner: host)
        )
        #expect(Self.listings(Self.walkFacts([ghost]), in: .edges) == Self.ownedListings(
            .unclassified,
            local: deep,
            owner: host
        ))
    }

    /// Each `Pair` key, plain and file-scoped to `Host.swift`, stands on a
    /// `Pair` record holding `Deep`'s and has the index row `Pair → Ledger`,
    /// so an owner of either key would make one of those edges
    /// `localTypePlacement`.
    @Test("rule 13: a type record holding L's on which two keys stand gives no owner, and the chain isn't walked")
    func doublyHeldTypeRecordOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let deep = CrossCheckSamples.local("Core", "Deep", in: "Core.Host.outer() / inner()")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let lines = Self.holdingLines
        let pair = CrossCheckSamples.record("Core", "Pair", file: "Host.swift", lines: lines, ifConfig: false)
        var twice = Self.walkFacts([pair])
        let pairs = [
            (CrossCheckSamples.nominal("Core", "Pair"), "s:Core.Pair"),
            (CrossCheckSamples.fileScoped("Core", "Pair", file: "Host.swift"), "s:Core.Pair.Host")
        ]
        for (identity, usr) in pairs {
            twice.syntaxTypes.append(Self.placed(identity, file: "Host.swift", line: lines.lowerBound))
            twice.indexTypes.append(CrossCheckSamples.indexType(identity, usr: usr, cycle: nil))
            twice.typeEdges.append(CrossCheckSamples.row(identity, ledger, mask: CrossCheckSamples.plainMention))
        }
        var unheld = twice
        unheld.typeRecords.removeAll { $0.name == "Pair" }
        let owned = Set(Self.ownedListings(.unclassified, local: deep, owner: host))
        let walked = Set(Self.ownedListings(.localTypePlacement, local: deep, owner: host))

        #expect(Set(Self.listings(twice, in: .edges)) == owned.union(Self.pairListings(.unclassified)))
        #expect(Set(Self.listings(unheld, in: .edges)) == walked.union(Self.pairListings(.unclassified)))
    }
}
