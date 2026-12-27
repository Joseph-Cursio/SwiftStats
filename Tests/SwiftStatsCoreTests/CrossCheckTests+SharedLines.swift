//
//  CrossCheckTests+SharedLines.swift
//  SwiftStatsCoreTests
//
//  Two types of one last name starting on one line: which type record is
//  each one's primary (M7b, design §3.2, §6.3, erratum E11), on hand-built
//  facts and on facts read from source.
//

@testable import SwiftStatsCore
import Testing

/// A syntax type's stored file and line can name several type records. Its
/// primary is never an extension, and is a local type's record exactly
/// when the type is local. Of those, it is the one named as the type's
/// path, the leftmost if two local types of one path start there. Only
/// when no record has that name, as for a type nested in an extension that
/// spells its type another way (`extension Core.Two { struct Pair {} }`),
/// does the last name component decide, the leftmost record first. Rule
/// 13's owner and rule 1's `#if` both read that record. Before erratum E11
/// the leftmost record of the last name component was the primary of every
/// type of that name there.
extension CrossCheckTests {
    /// A source with a line on which two types of one last name start, and
    /// a local type.
    struct NamesakeSource: Sendable, CustomTestStringConvertible {
        /// The text of target `Lib`'s one file.
        let text: String
        /// The path of the type that owns the local type.
        let owner: String
        /// The local type's path.
        let local: String

        /// The text's first line.
        var testDescription: String {
            String(text.prefix { $0 != "\n" })
        }
    }

    /// A source whose line 1 declares `One.Pair` and `Two.Pair`, the second
    /// holding the local `Reed`, which names `Alpha`, in a static stored
    /// property's initial value.
    static let namesakeSource = """
        enum One { struct Pair { let here = 1 } }; enum Two { struct Pair {
            static let value: Int = { struct Reed { let alpha: Alpha }; return 1 }()
        } }
        struct Alpha {}

        """
    /// `namesakeSource` with each `Pair` nested in an extension.
    static let extensionNamesakeSource = """
        extension One { struct Pair { let here = 1 } }; extension Two { struct Pair {
            static let value: Int = { struct Reed { let alpha: Alpha }; return 1 }()
        } }
        struct Alpha {}
        enum One {}
        enum Two {}

        """
    /// A source whose line 1 declares `One.Pair`, then `Two`, whose static
    /// stored property's initial value declares a local `Pair` naming
    /// `Alpha`.
    static let localNamesakeSource = """
        enum One { struct Pair {} }; enum Two { static let value: Int = { struct Pair { let alpha: Alpha }
            return 1
        }() }
        struct Alpha {}

        """

    /// The sources, each with the type that owns its local type and the
    /// local type.
    static let namesakeSources = [
        NamesakeSource(text: namesakeSource, owner: "Two.Pair", local: "Reed"),
        NamesakeSource(text: extensionNamesakeSource, owner: "Two.Pair", local: "Reed"),
        NamesakeSource(text: localNamesakeSource, owner: "Two", local: "Pair")
    ]

    /// A source whose line 1 declares `Twin`, then `Holder`, whose static
    /// stored property's initial value declares a local `Twin` naming
    /// `Alpha`: two types of one path.
    static let localTwinSource = """
        struct Twin { let here = 1 }; enum Holder { static let value: Int = { struct Twin { let alpha: Alpha }
            return 1
        }() }
        struct Alpha {}

        """
    /// A source whose line 1 declares `Pair` in a local `Two`, then in the
    /// module's `Two`, the second `Pair` holding the local `Reed`.
    static let nestedTwinSource = """
        func make() { enum Two { struct Pair {} } }; enum Two { struct Pair {
            static let value: Int = { struct Reed { let alpha: Alpha }; return 1 }()
        } }
        struct Alpha {}

        """
    /// A source whose line 3 declares `Two.Pair` in an extension that
    /// spells `Two` by an alias, then `Pair` in a local `Two`, the only
    /// record named `Two.Pair`.
    static let aliasTwinSource = """
        enum Two {}
        typealias Deux = Two
        extension Deux { struct Pair {} }; func make() { enum Two { struct Pair {} } }

        """

    /// The file of the hand-built records.
    static let pairsFile = "Pairs.swift"
    /// Where `One.Pair`'s record is on line 1.
    static let firstPairColumns = 12...40
    /// Where `Two.Pair`'s record starts on line 1; it ends on line 3.
    static let secondPairColumn = 55
    /// The lines of `Two.Pair`'s record.
    static let secondPairLines = 1...3
    /// The line `Reed`'s record is on.
    static let reedLine = 2
    /// Where `Reed`'s record is on that line.
    static let reedColumns = 31...62
    /// `Reed`, local to the initial value of `Two.Pair`'s static stored
    /// property, whose key no function record has.
    static let reed = CrossCheckSamples.local(
        "Core",
        "Reed",
        in: "Core::Two.Pair::static let value: Int = <initializer>"
    )

    /// Facts whose `One.Pair` and `Two.Pair` start on one line, the records
    /// in that order: rule 13's owner, and rule 1 with the `#if` on each
    /// record in turn.
    static let namesakeSamples = [
        namesakeFacts([firstPair(ifConfig: false), secondPair(ifConfig: false)]),
        unindexedNamesakeFacts([firstPair(ifConfig: false), secondPair(ifConfig: true)]),
        unindexedNamesakeFacts([firstPair(ifConfig: true), secondPair(ifConfig: false)])
    ]

    /// A type record named and local as `identity` is, in `Pairs.swift`,
    /// over `lines` and from the first of `columns` to the last.
    static func pairsRecord(
        of identity: SyntaxTypeIdentity,
        lines: ClosedRange<Int>,
        columns: ClosedRange<Int>,
        isExtension: Bool,
        ifConfig: Bool
    ) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: identity.module,
            name: identity.typePath,
            file: pairsFile,
            isExtension: isExtension,
            isLocal: identity.localTo.isEmpty == false,
            range: SourceSpan(
                start: SourcePosition(line: lines.lowerBound, column: columns.lowerBound),
                end: SourcePosition(line: lines.upperBound, column: columns.upperBound)
            ),
            hasIfConfig: ifConfig
        )
    }

    /// `One.Pair`'s record, on line 1.
    static func firstPair(ifConfig: Bool) -> CrossCheckFacts.TypeRecord {
        firstRecord("One.Pair", isExtension: false, ifConfig: ifConfig)
    }

    /// `Two.Pair`'s record, right of `One.Pair`'s on line 1.
    static func secondPair(ifConfig: Bool) -> CrossCheckFacts.TypeRecord {
        secondRecord("Two.Pair", ifConfig: ifConfig)
    }

    /// A record named `name` where `One.Pair`'s is.
    static func firstRecord(_ name: String, isExtension: Bool, ifConfig: Bool) -> CrossCheckFacts.TypeRecord {
        pairsRecord(
            of: CrossCheckSamples.nominal("Core", name),
            lines: 1...1,
            columns: firstPairColumns,
            isExtension: isExtension,
            ifConfig: ifConfig
        )
    }

    /// A record named `name` where `Two.Pair`'s is.
    static func secondRecord(_ name: String, ifConfig: Bool) -> CrossCheckFacts.TypeRecord {
        pairsRecord(
            of: CrossCheckSamples.nominal("Core", name),
            lines: secondPairLines,
            columns: secondPairColumn...(secondPairColumn + 1),
            isExtension: false,
            ifConfig: ifConfig
        )
    }

    /// `Core.One.Pair` and `Core.Two.Pair`, both stored at line 1 of
    /// `Pairs.swift`, and `Reed`, local to `Two.Pair`'s static stored
    /// property's initial value, naming `Ledger`, with the index row
    /// `Two.Pair → Ledger`; the type records are `records` and `Reed`'s.
    static func namesakeFacts(_ records: [CrossCheckFacts.TypeRecord]) -> CrossCheckFacts {
        let first = CrossCheckSamples.nominal("Core", "One.Pair")
        let second = CrossCheckSamples.nominal("Core", "Two.Pair")
        var facts = Self.ownedFacts(reed, file: pairsFile, line: reedLine, owner: second)
        facts.syntaxTypes.removeAll { $0.identity == second }
        for identity in [first, second] {
            facts.syntaxTypes.append(Self.placed(identity, file: pairsFile, line: 1))
        }
        facts.addIndex(first, cycle: nil)
        let inner = Self.pairsRecord(
            of: reed,
            lines: reedLine...reedLine,
            columns: reedColumns,
            isExtension: false,
            ifConfig: false
        )
        facts.typeRecords = records + [inner]
        return facts
    }

    /// The listings of `namesakeFacts`' edges, both of `kind`.
    static func namesakeListings(_ kind: CrossCheckKind) -> [CrossCheckListing] {
        Self.ownedListings(kind, local: reed, owner: CrossCheckSamples.nominal("Core", "Two.Pair"))
    }

    /// `Core.Two.Pair`, at line 1 of `Pairs.swift` with no index row,
    /// naming `Ledger`; the type records are `records`.
    static func unindexedNamesakeFacts(_ records: [CrossCheckFacts.TypeRecord]) -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let second = CrossCheckSamples.nominal("Core", "Two.Pair")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.syntaxTypes.append(Self.placed(second, file: pairsFile, line: 1))
        facts.syntaxEdges = [CrossCheckSamples.edge(second, ledger)]
        facts.typeRecords = records
        return facts
    }

    /// The facts of `source`, the one file of target `Lib`: the syntax
    /// types, edges and records a scan reads from it, a `typeIndex` row for
    /// each nominal type, and the one index row `owner → Alpha`, the edges
    /// a `scan --index` of such a package gave.
    static func sourceFacts(_ source: String, owner: String) throws -> CrossCheckFacts {
        let harness = try SyntaxCouplingHarness.single(source)
        let built = harness.built().report
        var facts = CrossCheckSamples.facts()
        facts.targets.append(CrossCheckFacts.Target(name: "Lib", isTest: false, isPlugin: false))
        for type in built.types {
            facts.syntaxTypes.append(Self.placed(type.identity, file: type.file, line: type.line))
            facts.addIndex(type.identity, cycle: nil)
        }
        facts.syntaxEdges = built.typeEdges.map(CrossCheckFacts.SyntaxEdge.init)
        facts.typeRecords = harness.collected.types.map(CrossCheckFacts.TypeRecord.init)
        let alpha = CrossCheckSamples.nominal("Lib", "Alpha")
        facts.typeEdges = [
            CrossCheckSamples.row(
                CrossCheckSamples.nominal("Lib", owner),
                alpha,
                mask: CrossCheckSamples.plainMention
            )
        ]
        return facts
    }

    /// The kinds of `facts`' edge items, by side and source, as
    /// "<side> <source's path> <kind>".
    static func edgeKinds(_ facts: CrossCheckFacts) -> [String] {
        Self.listings(facts, in: .edges).map { "\($0.side ?? "-") \($0.key[1]) \($0.kind)" }
    }

    /// Both readings of a type's primary record, the product's and the
    /// reference's: the name of the record they give to the type at
    /// `path` that is local, or that isn't.
    static func primaryNames(_ facts: CrossCheckFacts, path: String, isLocal: Bool) -> [String?] {
        let starts = Dictionary(grouping: facts.typeRecords) { record in
            CrossCheck.RecordPlace(module: record.module, file: record.file, line: record.range.start.line)
        }
        let run = CrossCheckReferenceRun(facts: CrossCheckFactsGen.reference(facts))
        let product = facts.syntaxTypes
            .filter { $0.identity.typePath == path && $0.identity.localTo.isEmpty != isLocal }
            .map { CrossCheck.primaryRecord(of: $0, key: CrossCheckKey($0.identity), starts: starts)?.name }
        let reference = run.facts.syntaxTypes
            .filter { $0.identity.key.typePath == path && $0.identity.localTo.isEmpty != isLocal }
            .map { run.primaryRecord(of: $0)?.name }
        return product + reference
    }

    @Test("rule 13: of two types of one last name starting on one line, the owner is the one whose record holds L")
    func namesakeOwner() {
        let beside = Self.namesakeSamples[0]
        var extended = Self.namesakeFacts([
            Self.firstRecord("Two.Pair", isExtension: true, ifConfig: false),
            Self.secondPair(ifConfig: false)
        ])
        extended.syntaxTypes.removeAll { $0.identity.typePath == "One.Pair" }

        #expect(Self.listings(beside, in: .edges) == Self.namesakeListings(.localTypePlacement))
        #expect(Self.listings(extended, in: .edges) == Self.namesakeListings(.localTypePlacement))
    }

    /// A `#if` takes its own line, so source that parses gives the records
    /// of one line the same conditions. Source in a block Swift doesn't
    /// parse can differ.
    @Test("rule 1: of two types of one last name starting on one line, the type's own record's #if decides")
    func namesakeCondition() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let second = CrossCheckSamples.nominal("Core", "Two.Pair")
        let inside = Self.namesakeSamples[1]
        let outside = Self.namesakeSamples[2]

        #expect(Self.listings(inside, in: .edges) == [Self.edgeListing("syntax", .buildConfiguration, second, ledger)])
        #expect(Self.listings(outside, in: .edges) == [Self.edgeListing("syntax", .noIndexValue, second, ledger)])
    }

    @Test("with no record named as the type's path, the leftmost of its last name component is its primary")
    func lastComponentFallback() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let second = CrossCheckSamples.nominal("Core", "Two.Pair")
        let qualified = Self.unindexedNamesakeFacts([
            Self.secondRecord("Other.Pair", ifConfig: false),
            Self.firstRecord("Core.Two.Pair", isExtension: false, ifConfig: true)
        ])
        let unnamed = Self.unindexedNamesakeFacts([
            Self.firstRecord("Two.Pair", isExtension: true, ifConfig: true),
            Self.secondRecord("Two.Other", ifConfig: true)
        ])

        #expect(
            Self.listings(qualified, in: .edges) == [Self.edgeListing("syntax", .buildConfiguration, second, ledger)]
        )
        #expect(Self.listings(unnamed, in: .edges) == [Self.edgeListing("syntax", .noIndexValue, second, ledger)])
    }

    @Test(
        "rule 13 from source: a local type is credited to the type that holds it, not to a namesake left on its line",
        arguments: namesakeSources
    )
    func namesakeOwnerFromSource(source: NamesakeSource) throws {
        let facts = try Self.sourceFacts(source.text, owner: source.owner)
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))

        #expect(Self.edgeKinds(facts) == [
            "index \(source.owner) localTypePlacement",
            "syntax \(source.local) localTypePlacement"
        ])
        #expect(CrossCheckPBT.checkReference(items, CrossCheck.make(facts)))
    }

    @Test("rule 13 from source: a local type's record isn't the primary of a type of its path that isn't local")
    func twinOwnerFromSource() throws {
        let beside = try Self.sourceFacts(Self.localTwinSource, owner: "Holder")
        let nested = try Self.sourceFacts(Self.nestedTwinSource, owner: "Two.Pair")

        #expect(Self.edgeKinds(beside) == ["syntax Twin identityShared", "index Holder localTypePlacement"])
        #expect(Self.edgeKinds(nested) == ["index Two.Pair identityShared", "syntax Reed localTypePlacement"])
        for facts in [beside, nested] {
            let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
            #expect(CrossCheckPBT.checkReference(items, CrossCheck.make(facts)))
        }
    }

    /// The names alone would give both types the local one's record.
    @Test("a type nested in an extension spelled by an alias keeps its record beside a local type of its path")
    func aliasTwinPrimaries() throws {
        let facts = try Self.sourceFacts(Self.aliasTwinSource, owner: "Two")

        #expect(Self.primaryNames(facts, path: "Two.Pair", isLocal: false) == ["Deux.Pair", "Deux.Pair"])
        #expect(Self.primaryNames(facts, path: "Two.Pair", isLocal: true) == ["Two.Pair", "Two.Pair"])
    }
}
