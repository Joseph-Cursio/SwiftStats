//
//  CrossCheckTests+LocalOwners.swift
//  SwiftStatsCoreTests
//
//  The owner rule 13 credits a local type to, on hand-built facts (M7b,
//  design §6.3, erratum E5; step 11's review, findings 1–3).
//

@testable import SwiftStatsCore
import Testing

/// Rule 13's owner of a local type L is the type M7 credits with L's
/// stored properties' mentions: the type of L's `localTo` record when the
/// record has a type path (file-scoped too); otherwise the innermost type
/// record enclosing L's own, outside L's own path, when it is a type's (a
/// local type whose method declares L, or the type whose stored property's
/// initial value does, but that type's own owner when it is local itself,
/// `CrossCheckTests+PropertyOwners`); otherwise the first record up the `parentKey`
/// chain with a type path (a nested function, in an extension's method
/// too); otherwise, under an extension's record, the type the extension
/// names (`CrossCheckTests+OwnerBranches`); none for a free function.
/// Rule 11 comes before rule 13.
extension CrossCheckTests {
    /// The syntax type `identity` with its primary record at `line` of
    /// `file`.
    static func placed(_ identity: SyntaxTypeIdentity, file: String, line: Int) -> CrossCheckFacts.SyntaxType {
        CrossCheckFacts.SyntaxType(identity: identity, isTest: false, file: file, line: line)
    }

    /// The function record type of a record in `Core` at `path` (nil for
    /// none), file-scoped to `typeFile`, nested in `parentKey`.
    static func function(_ path: String?, typeFile: String?, parentKey: String?) -> CrossCheckFacts.FunctionType {
        CrossCheckFacts.FunctionType(module: "Core", typePath: path, typeFile: typeFile, parentKey: parentKey)
    }

    /// `Core.Host` and `Core.Ledger` on both sides, the local type `local`
    /// on both sides with its primary record at `line` of `file`, the
    /// syntax edge `local → Ledger` and the index row `owner → Ledger`
    /// (`owner` on both sides when it is no pool type), with a plain mask.
    static func ownedFacts(
        _ local: SyntaxTypeIdentity,
        file: String,
        line: Int,
        owner: SyntaxTypeIdentity
    ) -> CrossCheckFacts {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        var facts = CrossCheckSamples.facts()
        for identity in [host, ledger] + (owner == host ? [] : [owner]) {
            facts.addBoth(identity)
        }
        facts.syntaxTypes.append(Self.placed(local, file: file, line: line))
        facts.addIndex(local, cycle: nil)
        facts.syntaxEdges = [CrossCheckSamples.edge(local, ledger)]
        facts.typeEdges = [CrossCheckSamples.row(owner, ledger, mask: CrossCheckSamples.plainMention)]
        return facts
    }

    /// The index edge `owner → Ledger` and the syntax edge `local → Ledger`,
    /// both of `kind`.
    static func ownedListings(
        _ kind: CrossCheckKind,
        local: SyntaxTypeIdentity,
        owner: SyntaxTypeIdentity
    ) -> [CrossCheckListing] {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        return [Self.edgeListing("index", kind, owner, ledger), Self.edgeListing("syntax", kind, local, ledger)]
    }

    @Test("rule 13: a nested function's local type is credited to the type its outer record sits in")
    func nestedFunctionOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let deep = CrossCheckSamples.local("Core", "Deep", in: "Core.Host.outer() / inner()")
        var facts = Self.ownedFacts(deep, file: "Host.swift", line: 3, owner: host)
        facts.functionTypes["Core.Host.outer()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.Host.outer() / inner()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.outer()"
        )
        var orphan = facts
        orphan.functionTypes["Core.Host.outer() / inner()"] = Self.function(nil, typeFile: nil, parentKey: nil)

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: deep, owner: host))
        #expect(Self.listings(orphan, in: .edges) == Self.ownedListings(.unclassified, local: deep, owner: host))
    }

    @Test("rule 13: a local type in a local type's method is credited to that local type, not the outer type")
    func localMethodOwner() {
        let middle = CrossCheckSamples.local("Core", "Middle", in: "Core.Host.make()")
        let leaf = CrossCheckSamples.local("Core", "Leaf", in: "Core.Host.make() / Middle.build()")
        var facts = Self.ownedFacts(leaf, file: "Host.swift", line: 5, owner: middle)
        facts.syntaxTypes = facts.syntaxTypes.map { type in
            type.identity == middle ? Self.placed(middle, file: "Host.swift", line: 3) : type
        }
        facts.functionTypes["Core.Host.make()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.Host.make() / Middle.build()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.make()"
        )
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...20, ifConfig: false),
            CrossCheckSamples.record(of: middle, file: "Host.swift", lines: 3...10, ifConfig: false),
            CrossCheckSamples.record(of: leaf, file: "Host.swift", lines: 5...6, ifConfig: false)
        ]
        var unplaced = facts
        unplaced.typeRecords.removeAll { $0.name == "Middle" }

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: leaf, owner: middle))
        #expect(Self.listings(unplaced, in: .edges) == Self.ownedListings(.unclassified, local: leaf, owner: middle))
    }

    /// Both local types are the nested function's, so neither is outside the
    /// property's own path.
    @Test("rule 13 from source: a type nested in a local type is credited to the type around both")
    func nestedInLocalOwner() throws {
        let source = """
            struct Host { func run() { func inner() {
                struct Reed { struct Deep { let alpha: Alpha } }
            } } }
            struct Alpha {}
            """
        let facts = try Self.sourceFacts(source, owner: "Host")

        #expect(Self.edgeKinds(facts) == ["index Host localTypePlacement", "syntax Reed.Deep localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 13: a local type in a stored property's initial value is credited to the property's type")
    func initialValueOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let context = "Core::<context> Core::Host::var value: Int = <initializer>"
        let seed = CrossCheckSamples.local("Core", "Seed", in: context)
        var facts = Self.ownedFacts(seed, file: "Host.swift", line: 3, owner: host)
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...8, ifConfig: false),
            CrossCheckSamples.record(of: seed, file: "Host.swift", lines: 3...5, ifConfig: false)
        ]
        var outside = facts
        outside.typeRecords[0] = CrossCheckSamples.record(
            "Core",
            "Host",
            file: "Host.swift",
            lines: 1...2,
            ifConfig: false
        )

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: seed, owner: host))
        #expect(Self.listings(outside, in: .edges) == Self.ownedListings(.unclassified, local: seed, owner: host))
    }

    /// The local type's `localTo` names no function record, so only its
    /// owner tells the family.
    @Test("nestingFamily: a type and the local type its stored property's initial value declares")
    func initialValueFamily() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let seed = CrossCheckSamples.local(
            "Core",
            "Seed",
            in: "Core::<context> Core::Host::var value: Int = <initializer>"
        )
        var facts = Self.ownedFacts(seed, file: "Host.swift", line: 3, owner: host)
        facts.syntaxEdges = []
        facts.typeEdges = [CrossCheckSamples.row(host, seed, mask: CrossCheckSamples.plainMention)]
        var unplaced = facts
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...8, ifConfig: false),
            CrossCheckSamples.record(of: seed, file: "Host.swift", lines: 3...5, ifConfig: false)
        ]
        unplaced.typeRecords = [facts.typeRecords[1]]

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .nestingFamily, host, seed)])
        #expect(Self.listings(facts, in: .referrers) == [Self.referrerListing("index", .nestingFamily, seed, host)])
        #expect(Self.listings(unplaced, in: .edges) == [Self.edgeListing("index", .unclassified, host, seed)])
    }

    /// The nested function's record has no type. Its parent's says whose
    /// the local type is.
    @Test("nestingFamily: a type and a local type of a function nested in its method")
    func nestedFunctionFamily() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let deep = CrossCheckSamples.local("Core", "Deep", in: "Core.Host.outer() / inner()")
        var facts = Self.ownedFacts(deep, file: "Host.swift", line: 3, owner: host)
        facts.syntaxEdges = []
        facts.typeEdges = [CrossCheckSamples.row(host, deep, mask: CrossCheckSamples.plainMention)]
        facts.functionTypes["Core.Host.outer()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        var orphan = facts
        facts.functionTypes["Core.Host.outer() / inner()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.outer()"
        )
        orphan.functionTypes["Core.Host.outer() / inner()"] = Self.function(nil, typeFile: nil, parentKey: nil)

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .nestingFamily, host, deep)])
        #expect(Self.listings(facts, in: .referrers) == [Self.referrerListing("index", .nestingFamily, deep, host)])
        #expect(Self.listings(orphan, in: .edges) == [Self.edgeListing("index", .unclassified, host, deep)])
        #expect(Self.matchesReference(facts) && Self.matchesReference(orphan))
    }

    /// `Deep` is a private type's, and another file has a private type of
    /// that name, which can't name `Deep`: no scan gives its edge. Two files
    /// are two families (erratum E8), whichever way a type comes to its own.
    @Test("nestingFamily: not for a private type and a local type owned by another file's of the same name")
    func otherFilesOwnerFamily() {
        let hidden = CrossCheckSamples.fileScoped("Core", "Hidden", file: "Host.swift")
        let namesake = CrossCheckSamples.fileScoped("Core", "Hidden", file: "Other.swift")
        let outer = "Core.Hidden.outer() @ Host.swift"
        let deep = CrossCheckSamples.local("Core", "Deep", in: "\(outer) / inner()")
        var facts = Self.ownedFacts(deep, file: "Host.swift", line: 3, owner: hidden)
        facts.addBoth(namesake)
        facts.syntaxEdges = []
        facts.typeEdges = [hidden, namesake].map { source in
            CrossCheckSamples.row(source, deep, mask: CrossCheckSamples.plainMention)
        }
        facts.functionTypes[outer] = Self.function("Hidden", typeFile: "Host.swift", parentKey: nil)
        facts.functionTypes["\(outer) / inner()"] = Self.function(nil, typeFile: nil, parentKey: outer)

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("index", .nestingFamily, hidden, deep),
            Self.edgeListing("index", .unclassified, namesake, deep)
        ])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 13: a nested function's local type in an extension's method walks up to the method's type")
    func extensionMethodOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let lodged = CrossCheckSamples.local("Core", "Lodged", in: "Core.Host.make() / inner()")
        var facts = Self.ownedFacts(lodged, file: "Host+Ext.swift", line: 3, owner: host)
        facts.functionTypes["Core.Host.make()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.Host.make() / inner()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.make()"
        )
        let span = SourceSpan(start: SourcePosition(line: 1, column: 1), end: SourcePosition(line: 10, column: 2))
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...3, ifConfig: false),
            CrossCheckFacts.TypeRecord(
                module: "Core",
                name: "Host",
                file: "Host+Ext.swift",
                isExtension: true,
                isLocal: false,
                range: span,
                hasIfConfig: false
            ),
            CrossCheckSamples.record(of: lodged, file: "Host+Ext.swift", lines: 3...4, ifConfig: false)
        ]

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: lodged, owner: host))
    }

    @Test("rule 13 credits nothing to a local type in a free function's nested function")
    func freeNestedFunctionOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let loose = CrossCheckSamples.local("Core", "Loose", in: "Core.helper() / inner()")
        var facts = Self.ownedFacts(loose, file: "Free.swift", line: 3, owner: host)
        facts.functionTypes["Core.helper()"] = Self.function(nil, typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.helper() / inner()"] = Self.function(nil, typeFile: nil, parentKey: "Core.helper()")
        facts.typeRecords = [
            CrossCheckSamples.record(of: loose, file: "Free.swift", lines: 3...4, ifConfig: false)
        ]

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.unclassified, local: loose, owner: host))
    }

    @Test("rule 13 keys a file-scoped owner by its record's type file: another file's type of that path isn't it")
    func fileScopedOwner() {
        let hidden = CrossCheckSamples.fileScoped("Core", "Hidden", file: "Host.swift")
        let secret = CrossCheckSamples.local("Core", "Secret", in: "Core.Hidden.make() @ Host.swift")
        var facts = Self.ownedFacts(secret, file: "Host.swift", line: 3, owner: hidden)
        facts.functionTypes["Core.Hidden.make() @ Host.swift"] = Self.function(
            "Hidden",
            typeFile: "Host.swift",
            parentKey: nil
        )
        var elsewhere = facts
        elsewhere.functionTypes["Core.Hidden.make() @ Host.swift"] = Self.function(
            "Hidden",
            typeFile: "Other.swift",
            parentKey: nil
        )

        #expect(
            Self.listings(facts, in: .edges)
                == Self.ownedListings(.localTypePlacement, local: secret, owner: hidden)
        )
        #expect(Self.listings(elsewhere, in: .edges) == Self.ownedListings(.unclassified, local: secret, owner: hidden))
    }

    @Test("extensionPlacement (11) before localTypePlacement (13): references all from a foreign extension")
    func extensionBeforeLocal() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let foreign = Self.localFacts([.edge, .otherTarget, .foreignTarget, .typeMention, .siteForeignPlain])
        var placed = foreign
        placed.typeEdges = [CrossCheckSamples.row(host, ledger, mask: CrossCheckSamples.plainMention)]

        #expect(
            Self.listings(foreign, in: .edges).first
                == Self.edgeListing("index", .extensionPlacement, host, ledger)
        )
        #expect(Self.listings(placed, in: .edges).first == Self.edgeListing("index", .localTypePlacement, host, ledger))
    }

    @Test("rule 13 gives no owner to a local identity whose holders' owners disagree")
    func disagreeingOwners() {
        let middle = CrossCheckSamples.local("Core", "Middle", in: "Core.Host.make()")
        let leaf = CrossCheckSamples.local("Core", "Leaf", in: "Core.Host.make() / Middle.build()")
        var facts = Self.ownedFacts(leaf, file: "Host.swift", line: 5, owner: middle)
        facts.syntaxTypes = facts.syntaxTypes.map { type in
            type.identity == middle ? Self.placed(middle, file: "Host.swift", line: 3) : type
        }
        facts.syntaxTypes.append(Self.placed(leaf, file: "Host.swift", line: 15))
        facts.functionTypes["Core.Host.make()"] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes["Core.Host.make() / Middle.build()"] = Self.function(
            nil,
            typeFile: nil,
            parentKey: "Core.Host.make()"
        )
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...20, ifConfig: false),
            CrossCheckSamples.record(of: middle, file: "Host.swift", lines: 3...10, ifConfig: false),
            CrossCheckSamples.record(of: leaf, file: "Host.swift", lines: 5...6, ifConfig: false),
            CrossCheckSamples.record(of: leaf, file: "Host.swift", lines: 15...16, ifConfig: false)
        ]
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .identityShared, leaf, ledger),
            Self.edgeListing("index", .unclassified, middle, ledger)
        ])
    }
}
