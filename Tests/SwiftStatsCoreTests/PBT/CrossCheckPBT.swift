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
    /// about five milliseconds. The rarest required antecedent, an edge
    /// merged from rows of two spellings, comes in 94 of
    /// `CrossCheckFactsGenTests`' 1,000 draws, so 300 runs miss it with chance
    /// `(1 - 0.094)^300`, about 1 × 10⁻¹³ (design D14's 10⁻⁶, which asks for
    /// 140). Of the rest a cycle matched across an overlap group comes in 115,
    /// a container row in 117, its description in two spellings each time, a
    /// `ceAll` that differs by one more than its pairs, beside a pair that
    /// feeds another value, in 124, and every other in 184 or more.
    static let modelRuns = 300
    /// The reference's base runs: the rarest required antecedents, an
    /// `implicitMemberCase` item and a `typealias` edge from another target's
    /// type of the enclosing type's name, which must explain nothing, each
    /// come in 24 of the census' 1,000 draws, so 1,000 runs miss one with
    /// chance `(1 - 0.024)^1000`, about 3 × 10⁻¹¹ (design D14's 10⁻⁶, which
    /// asks for 569). Every other one comes in 30 or more. Of the other
    /// kinds, `crossModuleCycle` and `implicitOnly` come in 32 and 45, and an
    /// `attributeName` cycle in 59; of the local types whose owner is easily
    /// mistaken, the rarest, one in an extension of another target's type,
    /// comes in 30, and one in a record no key stands on in 44.
    static let referenceRuns = 1_000

    /// The antecedents the set model must reach at least once each: an item
    /// of each family, the cases that change a family's two sets, and each
    /// counted module value one more than its pairs.
    static let modelAntecedents = CrossCheckFamily.allCases.map { "a \($0.rawValue) item" }
        + CrossCheckFactsGen.itemSetLabels

    /// The antecedents the reference comparison must reach: every kind
    /// M7b produces, the cases step 7's review added (design erratum E8;
    /// `implicit` beside a plain mention, which rule 27 must not take),
    /// rule 13's syntax-side twin and a free function's local type, which
    /// must explain nothing (step 11, design erratum E5), and each of rule
    /// 13's owner steps, each label counted only when its step gave the
    /// owner (step 11's review; the audit's findings 1, 3 and 5), and rule
    /// 11 before rule 13 (step 11's review); and rule 16 in each family it
    /// reaches and beside each other site and reference, with the plain
    /// mention that stops it (design erratum E10); and `drawnAntecedents`.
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
    ] + CrossCheckFactsGen.ownerLabels.values.sorted() + CrossCheckFactsGen.attributeLabels + drawnAntecedents

    /// The shapes the generator draws on purpose beyond the kinds: rows and
    /// stored edges that merge, references inside an `#if`, mixed masks, names that nearly match, type
    /// records on one line, cycles drawn whole, module values off by one,
    /// and local types whose owner is easily mistaken. Requiring them shows
    /// that they were compared, not that each decides a kind. Where a merged
    /// item is, and the order of keys that nearly tie, show here only in the
    /// shuffle. A merged edge that both sides hold shows in no item. And an
    /// earlier rule takes a merged edge with mixed `aliasOnly` (rule 5
    /// before 25) and one outermost name in two modules (rule 7 before 12).
    static let drawnAntecedents = CrossCheckFactsGen.positionLabels + CrossCheckFactsGen.maskLabels
        + CrossCheckFactsGen.conditionalLabels + CrossCheckFactsGen.nameLabels + CrossCheckFactsGen.spellingLabels
        + CrossCheckFactsGen.crowdingLabels + CrossCheckFactsGen.cycleLabels
        + CrossCheckFactsGen.valueLabels + CrossCheckFactsGen.ownerShapeLabels

    /// Invariant: the items are exactly the one-sided members of each
    /// family's two sets: module pairs less self and implicit ones;
    /// production edges by key, the index's `edge` rows with an owner;
    /// referrers per production nominal type, syntax sources against
    /// `sameTarget` owners and containers; cycles by member keys; test
    /// targets with syntax edges; and each target's module values whose
    /// sides' bits differ, with both sides.
    /// Why it holds: §6.2 defines each family as a symmetric difference,
    /// and `CrossCheck` lists one item per one-sided member and one per
    /// differing value.
    /// Why it might not: merging under a shared key, the test-scope split,
    /// a container row, a cycle matched across an overlap group and a pair
    /// left out each change the sets; a value may be counted from the wrong
    /// edges, by kind, direction, the importer's target or whether the
    /// imported one is scanned (design erratum E13); the draws reach
    /// each, and the tally requires it.
    /// Oracle: model (`CrossCheckPBT+Model`, a set model from §6.2's words,
    /// not the product's merges or counts); shares the facts' adapter and
    /// the mask's bits with `CrossCheckReference`, and the reading of §6.2's
    /// words, none of their code, with `CrossCheckFieldsModel` and
    /// `CrossCheckShape`, so a sentence misread alike passes all three;
    /// planted defect: `testImporterCounted`.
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

    /// No draw has an instability of -0, or a module whose counts with
    /// re-exports, which aren't compared, differ from those without.
    @Test("each module value counts the edges its definition names, by hand, and an instability of -0 isn't 0")
    func valuesByHand() {
        let edges = [("Core", "Ext"), ("CoreTests", "Core"), ("Plug", "Core")].map { source, target in
            IndexModuleEdge(fromModule: source, toModule: target, kind: .package, references: 1, files: 1)
        }
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = edges + [
            IndexModuleEdge(fromModule: "Core", toModule: "Glibc", kind: .dependency, references: nil, files: 1)
        ]
        for importer in ["CoreTests", "Plug"] {
            facts.moduleValues[importer] = CrossCheckSamples.values(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0)
        }
        facts.moduleValues["Ext"] = SyntaxModuleValues(
            ceAll: 0,
            cePackage: 0,
            ceWithReexports: 2,
            caDirect: 1,
            caWithReexports: 3,
            caTests: 0,
            instability: -0.0,
            importPairs: 0
        )
        let expected = [
            "Core | ceAll | syntax 0.0 | index 2.0", "Core | cePackage | syntax 0.0 | index 1.0",
            "Core | caDirect | syntax 0.0 | index 1.0", "Core | caTests | syntax 0.0 | index 1.0",
            "Core | instability | syntax none | index 0.5", "Ext | instability | syntax -0.0 | index 0.0"
        ].map { "moduleValues - " + $0 }

        #expect(Self.valueLines(CrossCheckFactsGen.reference(facts)) == expected)
        #expect(Self.checkModel(CrossCheckFactsGen.reference(facts), CrossCheck.make(facts)))
    }

    /// Invariant: every item has exactly one kind, a kind M7b produces;
    /// the items and their kinds equal the reference's
    /// (`CrossCheckReference.items(of:)`, written from §6.3's words by
    /// another agent), item for item; and permuting every input list, and
    /// each cycle's members, leaves the block equal, scalar for scalar.
    /// Why it holds: `CrossCheck` takes the first kind in list order whose
    /// rule applies, with §6.3.1's derivations, from facts it reads by key
    /// and sorts its items by family, kind, side and key (§6.7).
    /// Why it might not: a rule read in another order, a derivation's
    /// condition missed, a local type given another's owner, a first
    /// position taken from a list's order, or a dictionary's order reaching
    /// the items; the pool reaches every kind M7b produces and each of
    /// `drawnAntecedents`' shapes, and the tally requires them. Some ways
    /// to misread a cycle's derivation show in too few draws, or none:
    /// `CrossCheckPBT+CycleExamples` has those.
    /// Oracle: reference (a table of predicates and the three
    /// derivations), which shares with the product §6.3's words as the
    /// independent checker reads them, none of its code, so a shared
    /// misreading passes; and metamorphic (the shuffle), which shares all
    /// but the lists' order; planted defects: `CrossCheckPBT+Defects`.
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
