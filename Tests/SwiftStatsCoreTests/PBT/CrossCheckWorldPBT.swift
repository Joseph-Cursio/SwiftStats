import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The cross-check judged by what was planted (M7b PBT round 2): a package
/// both sides agree on, some known causes of a difference planted in it, and
/// the items that the design's printed meanings give those causes
/// (`CrossCheckCauses`). No other model of the cross-check is asked. One
/// property for each of the four family groups of causes: this file has
/// module pairs, module values and test targets, `+Edges` type edges and
/// referrers, `+Cycles` cycles, and `+Owners` a local type's stored
/// properties.
///
/// The facts say which local types both sides name the function of, and a
/// world has the product read that from its USRs (`CrossCheckWorld.facts`).
/// No expected item comes from there: an entry states which types share a key.
///
/// The check, `checkItems`, sees a missing, extra, doubled or wrongly keyed
/// item, an item's kind and side, each family's agreements and the pairs left
/// out. It leaves the rest of an item to other models. `explainedBy`, a
/// cycle's `overlapping` ones, the masks, positions and counts of rows are
/// `CrossCheckFieldsModel`'s and `CrossCheckShape`'s, and the order of the
/// items `CrossCheckOrderKey`'s.
@Suite("Cross-check of planted worlds: properties", .tags(.pbt))
struct CrossCheckWorldPBT {
    /// What the property over `group` must reach: each of its entries with
    /// its kind shown, each number of causes, and for modules an `instability`
    /// that a one-sided import moves, at each of its ends.
    static func antecedents(of group: CrossCheckCause.Group) -> [String] {
        let moved = [CrossCheckWorldGen.ownInstabilityLabel, CrossCheckWorldGen.importedInstabilityLabel]
        return CrossCheckCauses.entries(of: group).map(\.name) + [
            CrossCheckWorldGen.noCauseLabel, CrossCheckWorldGen.oneCauseLabel, CrossCheckWorldGen.apartLabel,
            CrossCheckWorldGen.togetherLabel
        ] + (group == .modules ? moved : [])
    }

    /// The items of `block`, a line each as `CrossCheckCausesTests` writes
    /// them (family, side, key and kind), sorted.
    static func itemLines(_ block: CrossCheckReport) -> [String] {
        block.items.map { "\(CrossCheckSlot(of: $0)): \($0.kind.rawValue)" }.sorted()
    }

    /// What `block` says around its items, a line each: the agreements, the
    /// pairs left out and whether the sides were compared.
    static func blockLines(_ block: CrossCheckReport) -> [String] {
        let excluded = block.excluded.map { [$0.selfPairs, $0.implicitModulePairs] }
        return block.agreements.map { "agreements \($0.family.rawValue): \($0.count)" }
            + ["excluded: \(excluded ?? [])", "compared: \(block.notCompared == nil)"]
    }

    /// Whether `given` has the lines of `expected`, each as often, in any
    /// order. Records an issue for each line that one of the two has more
    /// often.
    static func checkLines(_ expected: [String], _ given: [String]) -> Bool {
        var surplus: [String: Int] = [:]
        for line in expected {
            surplus[line, default: 0] += 1
        }
        for line in given {
            surplus[line, default: 0] -= 1
        }
        let failures = surplus.filter { $0.value != 0 }.sorted { $0.key < $1.key }
        for (line, count) in failures {
            Issue.record("\(count > 0 ? "missing" : "not expected"): \(line)")
        }
        return failures.isEmpty
    }

    /// Whether `block` says what `world` must give: exactly its items, each
    /// once and of its kind, its agreements and the pairs left out. Records
    /// what it doesn't.
    static func checkItems(_ world: CrossCheckWorld, _ block: CrossCheckReport) -> Bool {
        let answer = world.answer
        let expected = answer.items.map { "\($0.key): \($0.value.rawValue)" }
            + answer.agreements.map { "agreements \($0.key.rawValue): \($0.value)" }
            + ["excluded: \(world.excluded)", "compared: true"]
        return checkLines(expected, itemLines(block) + blockLines(block))
    }

    /// Invariant: on facts of a package that both sides agree on, with none,
    /// one or two planted causes of module differences, the items are exactly
    /// the causes', each of the kind whose printed meaning explains it: the
    /// pair, the values it feeds, or a test target's edges. With no cause
    /// there is none, two on different items give both ones' items, and two
    /// on one item the earlier kind in the list. The agreements are
    /// the world's sizes less the differences.
    /// Why it holds: design §6.3 prints one meaning for each kind, §6.2 says
    /// what is compared, and §6.3.1 how a value takes its pairs' kinds.
    /// Why it might not: an unusual pair (conditional and a system module's,
    /// re-exported, a plugin's) may meet another kind's rule first, and a value
    /// may be explained by pairs that don't feed it or don't make up the
    /// whole difference.
    /// Oracle: model (`CrossCheckCauses` over `CrossCheckWorld`), which shares
    /// the design's sentences and the facts' types with the product, and no
    /// code; its header names the entries that rest on a deciding rule and
    /// not on a meaning; planted defects: `CrossCheckWorldPBT+Defects`.
    /// The runs are `CrossCheckWorldGen.moduleRuns`, 590. The rarest required
    /// label, an `instability` that an import of the target moves, comes in
    /// 2,383 of 50,000 draws (`CrossCheckWorldGenTests`), so 590 runs miss it
    /// with a chance of about 3 × 10⁻¹³ (design D14's 10⁻⁶ asks for 283, and
    /// 428 with a margin of a half).
    /// Tier: Strict (stop-ship).
    @Test(
        "planted module causes give exactly their items, each of the kind its meaning says",
        .timeLimit(PBTBudget.timeLimit)
    )
    func moduleItemsAreThePlantedCauses() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(CrossCheckWorldGen.moduleRuns),
            input: CrossCheckWorldGen.moduleCases
        ) { drawn in
            PBTTrace.note(drawn)
            CrossCheckWorldGen.labels(drawn.planting).forEach(tally.fire)
            let world = drawn.planting.world
            if Self.checkItems(world, CrossCheck.make(world.facts)) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents(of: .modules), unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a stored value that no pair feeds is unclassified, and so is the instability made of it")
    func unfedValueUnclassified() {
        let site = CrossCheckSite(from: "Ext", into: "cePackage", end: .into)
        let world = CrossCheckCauses.unfedValue.planted(in: .sample, at: site)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "moduleValues both Ext > cePackage: unclassified", "moduleValues both Ext > instability: unclassified"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    /// `caDirect` is off by the production target's import and `caTests` by the
    /// test target's, so each takes its own pair's kind.
    @Test("a test target's import and a production target's of one module feed a value each")
    func importersFeedTheirOwnValues() {
        let sites = [("CoreTests", CrossCheckCauses.conditionalImport), ("Core", CrossCheckCauses.strayModuleEdge)]
        let world = sites.reduce(CrossCheckWorld.sample) { world, plant in
            plant.1.planted(in: world, at: CrossCheckSite(from: plant.0, into: "Ext", end: .into))
        }
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block).filter { $0.contains(" Ext > ") } == [
            "moduleValues both Ext > caDirect: unclassified",
            "moduleValues both Ext > caTests: buildConfiguration",
            "moduleValues both Ext > instability: unclassified"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    /// `instability` is "classed when its `cePackage` and `caDirect` are each
    /// equal or classed" (section 6.3.1): `Ext`'s own import is, the one of it
    /// isn't.
    @Test("an instability made of a known value and an unclassified one is unclassified")
    func halfKnownInstabilityUnclassified() {
        let plants = [
            ("Ext", "App", CrossCheckCauses.conditionalImport), ("Core", "Ext", CrossCheckCauses.strayModuleEdge)
        ]
        let world = plants.reduce(CrossCheckWorld.sample) { world, plant in
            plant.2.planted(in: world, at: CrossCheckSite(from: plant.0, into: plant.1, end: .into))
        }
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block).filter { $0.hasPrefix("moduleValues both Ext > ") } == [
            "moduleValues both Ext > caDirect: unclassified",
            "moduleValues both Ext > ceAll: buildConfiguration",
            "moduleValues both Ext > cePackage: buildConfiguration",
            "moduleValues both Ext > instability: unclassified"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a conditional import that the index marks as a system module's is systemModule, not buildConfiguration")
    func conditionalSystemImportIsSystemModule() {
        let site = CrossCheckSite(from: "Core", into: "Darwin", end: .into)
        let world = CrossCheckCauses.conditionalSystemImport.planted(in: .sample, at: site)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "modulePairs syntax Core > Darwin: systemModule", "moduleValues both Core > ceAll: systemModule"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a world with no cause gives no item, and agrees on all it holds")
    func noCauseGivesNoItem() {
        let block = CrossCheck.make(CrossCheckWorld.sample.facts)

        #expect(block.items.isEmpty)
        let isRight = Self.checkItems(.sample, block)
        #expect(isRight)
    }
}
