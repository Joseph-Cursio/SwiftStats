import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The cross-check (M7b design §6, §9.4): its items are exactly the
/// one-sided members of each family's two sets, by a set model written
/// from §6.2's words; every item's kind equals the reference written from
/// §6.3's words (`CrossCheckReference`, step 7), through the adapter
/// `CrossCheckFactsGen.reference(_:)`; and permuting every input list
/// leaves the block unchanged. Facts are drawn by `CrossCheckFactsGen`
/// over a small package whose pool reaches every rule; the model's checks
/// are `CrossCheckPBT+Model`, and each property also runs its check on
/// the Coupling fixture's T1 facts and on hand-built facts.
@Suite("Cross-check: properties", .tags(.pbt))
struct CrossCheckPBT {
    /// The set model's base runs, over the engine's 100: a draw costs
    /// about a millisecond. The rarest required antecedent, a test module
    /// item, comes in 123 of `CrossCheckFactsGenTests`' 1,000 draws, so
    /// 300 runs miss it with chance `(1 - 0.123)^300`, about 8 × 10⁻¹⁸
    /// (design D14's 10⁻⁶); a cycle item comes in 272 and a pair, edge,
    /// referrer and module value item in over 900.
    static let modelRuns = 300
    /// The reference's base runs: the rarest required antecedent, an
    /// `implicitMemberCase` item, comes in 29 of the census' 1,000 draws,
    /// so 1,000 runs miss it with chance `(1 - 0.029)^1000`, about
    /// 2 × 10⁻¹³ (design D14's 10⁻⁶, which asks for 470); a free
    /// function's local pair whose index edge takes a kind after rule 13's
    /// (step 11's review) comes in 38, a type named as an attribute and at
    /// a plain site too, which rule 16 must leave unclassified (design
    /// erratum E10), in 45, an attribute's name beside each other site in
    /// 43 or more, `crossModuleCycle`, `implicitOnly` and an
    /// `attributeName` cycle in 48, 49 and 49, every other kind in 76 or
    /// more, and the local placements in 78 or more, an owner step's
    /// counted only when that step gave the owner.
    static let referenceRuns = 1_000

    /// The antecedents the set model must reach at least once each.
    static let modelAntecedents = ["modulePairs", "edges", "referrers", "cycles", "testModules"].map { "a \($0) item" }

    /// The antecedents the reference comparison must reach: every kind
    /// M7b produces, the cases step 7's review added (design erratum E8;
    /// `implicit` beside a plain mention, which rule 27 must not take),
    /// rule 13's syntax-side twin and a free function's local type, which
    /// must explain nothing (step 11, design erratum E5), and each of rule
    /// 13's owner steps, each label counted only when its step gave the
    /// owner (step 11's review; the audit's findings 1, 3 and 5), and rule
    /// 11 before rule 13 (step 11's review); and rule 16 in each family it
    /// reaches and beside each other site and reference, with the plain
    /// mention that stops it (design erratum E10).
    static let referenceAntecedents = [
        "buildConfiguration", "pluginTarget", "noIndexValue", "noSyntaxValue", "identityShared", "crossModuleCycle",
        "crossModule",
        "systemModule", "reexport", "testScope", "extensionPlacement", "nestingFamily", "localTypePlacement",
        "qualifierReference", "signatureExpression", "attributeName", "ownerlessReferrer", "inferredReceiver",
        "implicitMemberCase",
        "typealiasExpansion", "implicitOnly", "unclassified"
    ].map { "a \($0) item" } + [
        "an implicit edge with a plain mention", "a file-scoped type", "an enclosing alias", "a toolchain import",
        "a local twin", "a free function's local pair", "a local placement under extensionPlacement"
    ] + CrossCheckFactsGen.ownerLabels.values.sorted() + CrossCheckFactsGen.attributeLabels

    /// Invariant: the edge, referrer, pair, cycle and test module items
    /// are exactly the one-sided members of each family's two sets: module
    /// pairs less self and implicit ones; production edges by key, the
    /// index's `edge` rows with an owner; referrers per production nominal
    /// type, syntax sources against `sameTarget` owners and containers;
    /// cycles by member keys; and test targets with syntax edges.
    /// Why it holds: §6.2 defines each family as a symmetric difference,
    /// and `CrossCheck` lists one item per one-sided member.
    /// Why it might not: merging under a shared key, the test-scope split,
    /// a container row, a cycle matched across an overlap group and a pair
    /// left out each change the sets; the pool reaches each.
    /// Oracle: model (`CrossCheckPBT+Model`, a set model from §6.2's words,
    /// not the product's merges); planted defects: step 9.
    /// Tier: Strict (stop-ship).
    @Test(
        "the cross-check's items are exactly the one-sided members of each family's two sets",
        .timeLimit(PBTBudget.timeLimit)
    )
    func itemsAreTheSymmetricDifference() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: CrossCheckFactsGen.drawn) { drawn in
            PBTTrace.note(drawn)
            for label in CrossCheckFactsGen.labels(of: drawn) {
                tally.fire(label)
            }
            if Self.checkModel(drawn.reference, CrossCheck.make(drawn.facts)) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.modelAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the Coupling fixture's T1 items are the one-sided members of its sets")
    func fixtureModel() async throws {
        var facts: CrossCheckFacts?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            facts = CrossCheckFacts(report: outcome.report)
        }
        let read = try #require(facts)

        #expect(Self.checkModel(CrossCheckFactsGen.reference(read), CrossCheck.make(read)))
    }

    @Test("hand-built nested cycles, an import set and a shared key give the one-sided members of their sets")
    func handBuiltModel() {
        let samples = [
            CrossCheckTests.nestedCycleFacts([.edge, .sameTarget, .ownerTarget, .implicit]),
            CrossCheckTests.importFacts(ceAll: 3),
            CrossCheckTests.pairFacts([.edge, .sameTarget, .ownerTarget, .typeMention, .siteQualifier])
        ]
        for facts in samples {
            #expect(Self.checkModel(CrossCheckFactsGen.reference(facts), CrossCheck.make(facts)))
        }
    }

    /// Invariant: every item has exactly one kind, a kind M7b produces;
    /// the items and their kinds equal the reference's
    /// (`CrossCheckReference.items(of:)`, written from §6.3's words by
    /// another agent), item for item; and permuting every input list, and
    /// each cycle's members, leaves the block equal.
    /// Why it holds: `CrossCheck` takes the first kind in list order whose
    /// rule applies, with §6.3.1's derivations, from facts it reads by key
    /// and sorts its items by family, kind, side and key (§6.7).
    /// Why it might not: a rule read in another order, a derivation's
    /// condition missed, a first position taken from a list's order, or a
    /// dictionary's order reaching the items; the pool reaches every kind
    /// M7b produces, and the tally requires each.
    /// Oracle: reference (a table of predicates and the three
    /// derivations), and metamorphic (the shuffle); planted defects: step
    /// 9.
    /// Tier: Strict (stop-ship).
    @Test(
        "every item's kind equals the reference's, and a shuffle of every input list changes nothing",
        .timeLimit(PBTBudget.timeLimit)
    )
    func classificationMatchesReference() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.referenceRuns), input: CrossCheckFactsGen.drawn) { drawn in
            PBTTrace.note(drawn)
            let expected = CrossCheckReference.items(of: drawn.reference)
            for label in CrossCheckFactsGen.labels(of: drawn, items: expected) {
                tally.fire(label)
            }
            let block = CrossCheck.make(drawn.facts)
            let classified = Self.checkReference(expected, block)
            let unmoved = Self.checkShuffle(block, CrossCheck.make(drawn.shuffled))
            if classified == false || unmoved == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.referenceAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the Coupling fixture's T1 kinds equal the reference's, crossModuleCycle among them")
    func fixtureReference() async throws {
        var facts: CrossCheckFacts?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            facts = CrossCheckFacts(report: outcome.report)
        }
        let read = try #require(facts)
        let block = CrossCheck.make(read)

        #expect(Self.checkReference(CrossCheckReference.items(of: CrossCheckFactsGen.reference(read)), block))
        #expect(block.items.contains { $0.kind == .crossModuleCycle })
    }

    @Test("hand-built facts for each derivation give the reference's kinds, shuffled or not")
    func handBuiltReference() {
        let samples = [
            CrossCheckTests.nestedCycleFacts(CrossCheckSamples.plainMention),
            CrossCheckTests.importFacts(ceAll: 4),
            CrossCheckTests.flaggedFacts()
        ] + CrossCheckTests.namesakeSamples
        let keys = Array(0..<CrossCheckFactsGen.shuffleKeys).reversed().map(\.self)
        for facts in samples {
            let block = CrossCheck.make(facts)

            #expect(Self.checkReference(CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts)), block))
            #expect(Self.checkShuffle(block, CrossCheck.make(CrossCheckFactsGen.shuffled(facts, keys: keys))))
        }
    }
}
