//
//  CrossCheckShapePBT+Kinds.swift
//  SwiftStatsCoreTests
//
//  The stated order's example over the whole kind list (M7b, design §6.3,
//  §6.7). Two kinds next to each other in the list show their order only in
//  a block with an item of each in one family. Drawn blocks hold some such
//  pairs too seldom for the property's runs to be sure of them: of 4,000,
//  about 22 in 1,000 held `attributeName` and `ownerlessReferrer`, 11
//  `identityShared` and `crossModuleCycle`, and none `crossModuleCycle` and
//  `crossModule`. These facts give every such pair: module pairs, edges and
//  referrers of every kind their rules can give, and cycles of the three
//  kinds around `crossModuleCycle`, which no other family has. Kinds that
//  no family shares, as `crossModule` and `systemModule`, or `testScope`
//  and any other, show no order between their items; `countsBySide`, which
//  goes by kind before family, shows theirs, and every kind is in it here.
//  The edges' names run against the list's order, so keys alone would list
//  them the other way round.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// The kinds of a module pair, and of a module value its pairs explain,
    /// in list order.
    static let pairKinds: [CrossCheckKind] = [
        .buildConfiguration, .pluginTarget, .systemModule, .reexport, .unclassified
    ]
    /// The kinds of a type edge, in list order.
    static let edgeKinds: [CrossCheckKind] = [
        .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared, .crossModule,
        .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference, .signatureExpression,
        .attributeName, .inferredReceiver, .implicitMemberCase, .typealiasExpansion, .implicitOnly, .unclassified
    ]
    /// The kinds of a referrer, in list order: an edge's, and the one of a
    /// container.
    static let referrerKinds: [CrossCheckKind] = [
        .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared, .crossModule,
        .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference, .signatureExpression,
        .attributeName, .ownerlessReferrer, .inferredReceiver, .implicitMemberCase, .typealiasExpansion,
        .implicitOnly, .unclassified
    ]
    /// The kinds of `everyKindFacts()`' cycles, in list order.
    static let cycleKinds: [CrossCheckKind] = [.identityShared, .crossModuleCycle, .crossModule]

    /// The types of `Core` with an edge to `Ledger` that only the index has
    /// and whose mask decides its kind, in the order of their kinds, rule 11
    /// first, and `Poppy`'s, which rule 13 takes for its local `Petal`.
    static let maskedSources: [(path: String, mask: TypeEdgeMask)] = [
        ("Sage", [.edge, .sameTarget, .foreignTarget, .typeMention, .siteForeignPlain]),
        ("Rose", CrossCheckSamples.plainMention.union(.nested)),
        ("Poppy", CrossCheckSamples.plainMention),
        ("Orchid", [.edge, .sameTarget, .ownerTarget, .typeMention, .siteQualifier]),
        ("Nettle", [.edge, .sameTarget, .ownerTarget, .typeMention, .siteSignature]),
        ("Mallow", [.edge, .sameTarget, .ownerTarget, .typeMention, .siteAttributeName]),
        ("Lilac", [.edge, .sameTarget, .ownerTarget, .member]),
        ("Iris", [.edge, .sameTarget, .ownerTarget, .memberCase]),
        ("Fern", [.edge, .sameTarget, .ownerTarget, .implicit]),
        ("Daisy", CrossCheckSamples.plainMention)
    ]

    /// Adds a module pair of each kind, each from a target of its own whose
    /// `ceAll` it explains, `App` a fifth target.
    private static func addPairs(to facts: inout CrossCheckFacts) {
        facts.targets.append(CrossCheckFacts.Target(name: "App", isTest: false, isPlugin: false))
        facts.syntaxPairs = [
            CrossCheckSamples.pair("Plug", "PackagePlugin", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Ext", "Glibc", facts: 1, conditional: 1),
            CrossCheckSamples.pair("CoreTests", "Mystery", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Core", "Foundation", facts: 1, conditional: 0)
        ]
        facts.systemModules = [IndexSystemModule(module: "Core", systemModule: "Foundation")]
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "App", toModule: "Base", kind: .dependency, references: nil, files: 0)
        ]
        for target in facts.targets {
            let imported = facts.syntaxPairs.filter { $0.fromModule == target.name }.count
            facts.moduleValues[target.name] = CrossCheckSamples.values(
                ceAll: imported,
                cePackage: 0,
                caDirect: 0,
                caTests: 0
            )
        }
    }

    /// Adds an edge, with its referrer, for each rule that reads its ends (1
    /// to 5, and 7 across modules), the local `Petal`'s and an alias' (rule
    /// 25), a container's reference (rule 17) and a test target's edge (rule
    /// 10).
    private static func addEndRules(to facts: inout CrossCheckFacts) {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        let local = CrossCheckSamples.local("Core", "Petal", in: "Core.Poppy.make()")
        let conditional = CrossCheckSamples.nominal("Core", "Zinnia")
        let plugin = CrossCheckSamples.nominal("Plug", "Yarrow")
        let unindexed = CrossCheckSamples.nominal("Core", "Willow")
        let indexed = CrossCheckSamples.nominal("Core", "Violet")
        let shared = CrossCheckSamples.nominal("Core", "Umbel")
        let crossing = CrossCheckSamples.nominal("Core", "Tulip")
        let aliased = CrossCheckSamples.nominal("Core", "Holly")
        let tested = CrossCheckSamples.nominal("CoreTests", "Helper")
        for type in [ledger, auditor, local, shared, crossing, aliased] {
            facts.addBoth(type)
        }
        for type in [conditional, plugin, unindexed, tested] {
            facts.addSyntax(type)
        }
        facts.addIndex(indexed, cycle: nil)
        facts.indexTypes.append(CrossCheckSamples.indexType(shared, usr: "s:Core.Umbel again", cycle: nil))
        facts.typeRecords = [
            CrossCheckSamples.record(of: conditional, file: "Zinnia.swift", lines: 1...1, ifConfig: true)
        ]
        facts.functionTypes[local.localTo] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Poppy",
            typeFile: nil
        )
        facts.syntaxEdges += [conditional, plugin, unindexed, local, tested].map { CrossCheckSamples.edge($0, ledger) }
        facts.syntaxEdges.append(CrossCheckSamples.edge(aliased, ledger, kinds: ["typealias"], aliasOnly: false))
        facts.typeEdges += [indexed, shared].map { source in
            CrossCheckSamples.row(source, ledger, mask: CrossCheckSamples.plainMention)
        }
        facts.typeEdges += [
            CrossCheckSamples.row(crossing, auditor, mask: maskedSources[0].mask),
            CrossCheckSamples.containerRow("free()", ledger, mask: [.sameTarget, .typeMention, .sitePlain])
        ]
    }

    /// Adds a cycle of `Ant` and `Bee` that both sides' edges close and an
    /// index cycle through them and `Ext.Cat`, so `crossModule` on the
    /// syntax side and `crossModuleCycle` on the index's, and an index cycle
    /// of `Dog`, which two USRs hold, and `Elk`.
    private static func addCycles(to facts: inout CrossCheckFacts) {
        let (ant, bee) = (CrossCheckSamples.nominal("Core", "Ant"), CrossCheckSamples.nominal("Core", "Bee"))
        let cat = CrossCheckSamples.nominal("Ext", "Cat")
        let (dog, elk) = (CrossCheckSamples.nominal("Core", "Dog"), CrossCheckSamples.nominal("Core", "Elk"))
        let rings = [[ant, bee, cat], [dog, elk]]
        for (number, ring) in rings.enumerated() {
            for type in ring {
                facts.addSyntax(type)
                facts.addIndex(type, cycle: number + 1)
            }
        }
        facts.indexTypes.append(CrossCheckSamples.indexType(dog, usr: "s:Core.Dog again", cycle: rings.count))
        facts.addBothEdge(ant, bee)
        facts.addBothEdge(bee, ant)
        facts.syntaxCycles = [[ant, bee]]
        let crossing: TypeEdgeMask = [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain]
        facts.typeEdges += [(bee, cat), (cat, ant)].map { CrossCheckSamples.row($0, $1, mask: crossing) }
        facts.typeEdges += [(dog, elk), (elk, dog)].map { source, target in
            CrossCheckSamples.row(source, target, mask: CrossCheckSamples.plainMention)
        }
    }

    /// Facts that give each family an item of each kind listed above.
    static func everyKindFacts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        addPairs(to: &facts)
        addEndRules(to: &facts)
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        for (path, mask) in maskedSources {
            let source = CrossCheckSamples.nominal("Core", path)
            facts.addBoth(source)
            facts.typeEdges.append(CrossCheckSamples.row(source, ledger, mask: mask))
        }
        addCycles(to: &facts)
        return facts
    }

    /// `family`'s kinds in `block`, in its order, each once while it lasts.
    static func kinds(of family: CrossCheckFamily, in block: CrossCheckReport) -> [CrossCheckKind] {
        block.items.filter { $0.family == family }.reduce(into: []) { found, item in
            if found.last != item.kind {
                found.append(item.kind)
            }
        }
    }

    @Test("a block with an item of every kind, most of them in one family, lists each family's in the list's order")
    func everyKindInListOrder() {
        let facts = Self.everyKindFacts()
        let block = CrossCheck.make(facts)
        let held: [CrossCheckFamily: [CrossCheckKind]] = [
            .modulePairs: Self.pairKinds, .moduleValues: Self.pairKinds, .edges: Self.edgeKinds,
            .referrers: Self.referrerKinds, .cycles: Self.cycleKinds, .testModules: [.testScope]
        ]

        #expect(Self.checkEmpty(Self.orderFailures(block)))
        for family in CrossCheckFamily.allCases {
            #expect(Self.kinds(of: family, in: block) == held[family])
        }
        #expect(Set(block.items.map(\.kind)) == Set(CrossCheckKind.produced))
        #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts)), block))
    }
}
