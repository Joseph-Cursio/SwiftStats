//
//  CrossCheckShapeTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `CrossCheckShape` (M7b PBT round 2, design §4.1: a
//  reference agrees with the fixture and with hand-worked inputs before it
//  judges the product). Here, what the sides have, the excluded pairs and
//  the layout of the counts, each expectation worked out by hand from the
//  M7b design's §6.2 and §6.6; `+Values` holds the module values', `+Keys`
//  the JSON keys', `+Merges` what agrees under a shared key, and
//  `+Fixture` the Coupling fixture's T1 block.
//

import Testing

/// The cross-check's shape reference agrees with hand-worked facts (design
/// D12: a reference has examples of its own).
@Suite("Cross-check shape model")
struct CrossCheckShapeTests {
    /// The package: three production targets, a plugin and a test target.
    static let targets: [CrossCheckReference.Target] = [
        .init(name: "Alpha", isTest: false, isPlugin: false),
        .init(name: "AlphaTests", isTest: true, isPlugin: false),
        .init(name: "Beta", isTest: false, isPlugin: false),
        .init(name: "Gamma", isTest: false, isPlugin: false),
        .init(name: "Plug", isTest: false, isPlugin: true)
    ]
    /// An owner in its own target, one of M7's type edges.
    static let edgeMask = CrossCheckReference.Mask.edge | CrossCheckReference.Mask.sameTarget

    /// Seven items, in no order.
    private static let items = [
        item("unclassified", "cycles", "syntax"), item("crossModule", "referrers", "index"),
        item("systemModule", "moduleValues", nil), item("systemModule", "modulePairs", "syntax"),
        item("identityShared", "edges", "syntax"), item("identityShared", "edges", "index"),
        item("systemModule", "modulePairs", "syntax")
    ]

    /// The package's facts, with nothing else in them.
    static func facts() -> CrossCheckReference.Facts {
        var facts = CrossCheckReference.Facts()
        facts.targets = targets
        return facts
    }

    /// The nominal key `path` of `module`.
    static func key(_ module: String, _ path: String) -> CrossCheckReference.Key {
        CrossCheckReference.Key(module: module, typePath: path, typeFile: "", isGroup: false)
    }

    /// The key of `module`'s extension group `path`.
    static func group(_ module: String, _ path: String) -> CrossCheckReference.Key {
        CrossCheckReference.Key(module: module, typePath: path, typeFile: "", isGroup: true)
    }

    /// The syntax type under `key`, local to the function `function`, ""
    /// for a type that isn't local.
    static func identity(_ key: CrossCheckReference.Key, in function: String) -> CrossCheckReference.Identity {
        CrossCheckReference.Identity(key: key, localTo: function)
    }

    /// A syntax edge between two types that aren't local.
    static func edge(
        _ source: CrossCheckReference.Key,
        _ target: CrossCheckReference.Key
    ) -> CrossCheckReference.SyntaxEdge {
        edge(identity(source, in: ""), identity(target, in: ""))
    }

    /// A syntax edge between two identities.
    static func edge(
        _ source: CrossCheckReference.Identity,
        _ target: CrossCheckReference.Identity
    ) -> CrossCheckReference.SyntaxEdge {
        CrossCheckReference.SyntaxEdge(
            source: source,
            target: target,
            kinds: ["signature"],
            targetClass: nil,
            aliasOnly: false,
            references: 1,
            conditionalReferences: 0,
            file: nil,
            line: nil
        )
    }

    /// An owner row from `source` to `target` with `mask`.
    static func row(
        _ source: CrossCheckReference.Key,
        _ target: CrossCheckReference.Key,
        mask: Int
    ) -> CrossCheckReference.TypeEdgeRow {
        row(to: target, from: source, container: nil, mask: mask)
    }

    /// A row to `target` with `mask` and no place, from the owner `source`
    /// or from `container`.
    private static func row(
        to target: CrossCheckReference.Key,
        from source: CrossCheckReference.Key?,
        container: String?,
        mask: Int
    ) -> CrossCheckReference.TypeEdgeRow {
        CrossCheckReference.TypeEdgeRow(
            target: target,
            source: source,
            container: container,
            mask: mask,
            file: nil,
            line: nil,
            column: nil
        )
    }

    /// The `typeIndex` row of `key` under `usr`, in index cycle `cycle`.
    static func indexType(
        _ key: CrossCheckReference.Key,
        usr: String,
        cycle: Int?
    ) -> CrossCheckReference.IndexType {
        CrossCheckReference.IndexType(key: key, usr: usr, cycle: cycle)
    }

    /// A syntax pair of `facts` import facts.
    static func pair(_ source: String, _ target: String, facts: Int) -> CrossCheckReference.SyntaxPair {
        CrossCheckReference.SyntaxPair(
            sourceModule: source,
            targetModule: target,
            facts: facts,
            conditionalFacts: 0,
            exportedFacts: 0,
            conditions: [],
            files: 1
        )
    }

    /// A module edge to one of the package's targets, or to another
    /// package's module.
    static func moduleEdge(_ source: String, _ target: String, isPackage: Bool) -> CrossCheckReference.ModuleEdge {
        CrossCheckReference.ModuleEdge(
            sourceModule: source,
            targetModule: target,
            isPackage: isPackage,
            references: nil,
            files: 1
        )
    }

    /// An item of `kind`, `family` and `side`.
    private static func item(_ kind: String, _ family: String, _ side: String?) -> CrossCheckListing {
        CrossCheckListing(family: family, side: side, kind: kind, key: [])
    }

    /// What `facts` agree on in `family`.
    static func agreements(_ facts: CrossCheckReference.Facts, _ family: String) -> Int? {
        CrossCheckShape.agreements(facts).first { $0.family == family }?.count
    }

    @Test("""
        agreements lists the five families the two sides share, in family order, and is all zeros over facts with \
        nothing in them; only testModules, which the index side never has, is left out
        """)
    func agreementsLayout() {
        let agreements = CrossCheckShape.agreements(Self.facts())
        #expect(agreements.map(\.family) == ["modulePairs", "moduleValues", "edges", "referrers", "cycles"])
        #expect(agreements.map(\.count) == Array(repeating: 0, count: agreements.count))
    }

    @Test("""
        a pair on both sides agrees, to a dependency too and from a test target too; self pairs and pairs to the \
        three implicit modules are left out of the syntax side, counted as pairs and not as imports, a self pair of \
        a target named Swift as a self pair; a pair the index has to such a module agrees with nothing
        """)
    func pairs() {
        var facts = Self.facts()
        facts.syntaxPairs = [
            Self.pair("Alpha", "Beta", facts: 2), Self.pair("Beta", "Kit", facts: 1),
            Self.pair("AlphaTests", "Alpha", facts: 1), Self.pair("Alpha", "Foundation", facts: 1),
            Self.pair("Alpha", "Alpha", facts: 3), Self.pair("Swift", "Swift", facts: 1),
            Self.pair("Alpha", "Swift", facts: 5), Self.pair("Alpha", "_Concurrency", facts: 1),
            Self.pair("Beta", "_StringProcessing", facts: 1)
        ]
        facts.moduleEdges = [
            Self.moduleEdge("Alpha", "Beta", isPackage: true), Self.moduleEdge("Beta", "Kit", isPackage: false),
            Self.moduleEdge("AlphaTests", "Alpha", isPackage: true), Self.moduleEdge("Beta", "Alpha", isPackage: true),
            Self.moduleEdge("Alpha", "_Concurrency", isPackage: false)
        ]
        // Alpha → Beta, Beta → Kit, AlphaTests → Alpha.
        #expect(Self.agreements(facts, "modulePairs") == 3)
        // Alpha and Swift themselves; Alpha → Swift and _Concurrency, Beta → _StringProcessing.
        #expect(CrossCheckShape.excluded(facts) == .init(selfPairs: 2, implicitModulePairs: 3))
    }

    @Test("""
        two stored edges under one shared key, and the two rows of their USRs, are one agreement; a row without the \
        edge bit is no edge, and an edge between test types agrees with nothing
        """)
    func edges() {
        let ledger = Self.key("Alpha", "Ledger")
        let collector = Self.key("Alpha", "Collector")
        let shop = Self.key("Alpha", "Shop")
        let helper = Self.key("AlphaTests", "Helper")
        let double = Self.key("AlphaTests", "Double")
        var facts = Self.facts()
        facts.syntaxEdges = [
            Self.edge(Self.identity(collector, in: "first"), Self.identity(ledger, in: "")),
            Self.edge(Self.identity(collector, in: "second"), Self.identity(ledger, in: "")),
            Self.edge(shop, ledger), Self.edge(ledger, shop), Self.edge(helper, double)
        ]
        facts.typeEdges = [
            Self.row(collector, ledger, mask: Self.edgeMask), Self.row(collector, ledger, mask: Self.edgeMask),
            Self.row(shop, ledger, mask: CrossCheckReference.Mask.sameTarget),
            Self.row(helper, double, mask: Self.edgeMask)
        ]
        // Collector → Ledger alone: no row gives Ledger → Shop, and Shop → Ledger's has no edge bit.
        #expect(Self.agreements(facts, "edges") == 1)
    }

    @Test("""
        a referrer agrees by its key when its row's container is in the referred type's target, edge bit or not; a \
        row from another target, a container row and a type that is an extension group or a test type don't count
        """)
    func referrers() {
        let ledger = Self.key("Alpha", "Ledger")
        let shop = Self.key("Alpha", "Shop")
        let till = Self.key("Alpha", "Till")
        let note = Self.key("Alpha", "Note")
        let array = Self.group("Alpha", "Array")
        let helper = Self.key("AlphaTests", "Helper")
        let double = Self.key("AlphaTests", "Double")
        let mask = CrossCheckReference.Mask.self
        var facts = Self.facts()
        facts.syntaxEdges = [
            Self.edge(shop, ledger), Self.edge(note, ledger), Self.edge(array, ledger), Self.edge(shop, array),
            Self.edge(helper, double), Self.edge(till, ledger)
        ]
        facts.typeEdges = [
            Self.row(shop, ledger, mask: mask.sameTarget),
            Self.row(till, ledger, mask: mask.sameTarget | mask.nested),
            Self.row(note, ledger, mask: mask.edge | mask.otherTarget),
            Self.row(to: ledger, from: nil, container: "record:Alpha::func makeLedger()", mask: mask.sameTarget),
            Self.row(shop, array, mask: Self.edgeMask), Self.row(helper, double, mask: Self.edgeMask)
        ]
        // Shop and Till, of Ledger.
        #expect(Self.agreements(facts, "referrers") == 2)
    }

    @Test("""
        a cycle agrees when the other side has its member set, once however many stored cycles merge into it; \
        cycles that overlap with other members don't, nor does a set inside a larger one
        """)
    func cycles() {
        let keys = ["One", "Two", "Three", "Four", "Five", "Six", "Seven"].map { Self.key("Alpha", $0) }
        let plain = keys.map { Self.identity($0, in: "") }
        let twice = ["first", "second"].map { function in
            keys[5...].map { Self.identity($0, in: function) }
        }
        var facts = Self.facts()
        facts.syntaxCycles = [[plain[1], plain[0]], [plain[2], plain[3]]] + twice
        facts.indexTypes = zip(keys, [1, 1, 2, 2, 2, 3, 3]).map { key, cycle in
            Self.indexType(key, usr: "s:" + key.typePath, cycle: cycle)
        }
            + [Self.indexType(keys[5], usr: "s:Six2", cycle: 3), Self.indexType(keys[6], usr: "s:Seven2", cycle: 3)]
            + [Self.indexType(Self.key("Alpha", "Eight"), usr: "s:Eight", cycle: nil)]
        // {One, Two} and {Six, Seven}; {Three, Four} meets {Three, Four, Five}.
        #expect(Self.agreements(facts, "cycles") == 2)
    }

    @Test("""
        counts lists the 21 kinds M7b can produce and then unclassified, zeros included, attributeName sixteenth \
        and before ownerlessReferrer, with no kind of notProducedInM7b
        """)
    func counts() {
        let counts = CrossCheckShape.counts(of: Self.items)
        #expect(counts.map(\.kind) == [
            "buildConfiguration", "pluginTarget", "noIndexValue", "noSyntaxValue", "identityShared",
            "crossModuleCycle", "crossModule", "systemModule", "reexport", "testScope", "extensionPlacement",
            "nestingFamily", "localTypePlacement", "qualifierReference", "signatureExpression", "attributeName",
            "ownerlessReferrer", "inferredReceiver", "implicitMemberCase", "typealiasExpansion", "implicitOnly",
            "unclassified"
        ])
        #expect(counts.map(\.count) == [0, 0, 0, 0, 2, 0, 1, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        #expect(CrossCheckShape.counts(of: []).map(\.count) == Array(repeating: 0, count: counts.count))
    }

    @Test("""
        countsBySide lists only what some item is, by kind in list order, then family, then side with index before \
        syntax and a module value's null
        """)
    func countsBySide() {
        #expect(CrossCheckShape.countsBySide(of: Self.items) == [
            .init(kind: "identityShared", family: "edges", side: "index", count: 1),
            .init(kind: "identityShared", family: "edges", side: "syntax", count: 1),
            .init(kind: "crossModule", family: "referrers", side: "index", count: 1),
            .init(kind: "systemModule", family: "modulePairs", side: "syntax", count: 2),
            .init(kind: "systemModule", family: "moduleValues", side: nil, count: 1),
            .init(kind: "unclassified", family: "cycles", side: "syntax", count: 1)
        ])
        #expect(CrossCheckShape.countsBySide(of: []).isEmpty)
    }
}
