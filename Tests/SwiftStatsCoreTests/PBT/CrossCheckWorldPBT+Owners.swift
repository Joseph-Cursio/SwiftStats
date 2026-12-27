//
//  CrossCheckWorldPBT+Owners.swift
//  SwiftStatsCoreTests
//
//  The planted worlds' property for family group (d): a local type's
//  stored properties and the type M7 credits them to (rule 13), with its
//  examples and its planted defects.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// `localInExtensionAbroad` in the sample: a local type in `Core`'s
    /// extension of `Ext`'s `Cup`.
    private static let inExtensionAbroad = CrossCheckCauses.localInExtensionAbroad.planted(
        in: .sample,
        at: CrossCheckSite(from: "Ext/Cup", into: "Core/Lamp", end: .into)
    )

    /// Invariant: on facts of a package that both sides agree on, with none,
    /// one or two planted causes about a function's local type, the items are
    /// exactly the causes'. A stored property of the local type gives the
    /// syntax side the local type's edge and M7 its enclosing type's, each
    /// with its referrer, and both are `localTypePlacement` exactly when that
    /// enclosing type is one of the package's that M7 credits. Of several
    /// local types of one name, those that share a key are `identityShared`,
    /// and those that both sides name the functions of are apart.
    /// Why it holds: design §6.3's meaning of the kind ("SwiftCodeMetrics
    /// credits the local type, M7 its enclosing type"), and the owner's
    /// decision of 2026-12-10 on which type encloses it
    /// (`Docs/m7b-decisions.md`), and §3.5 on which of them share a key.
    /// Why it might not: the enclosing type is found in turn by the function's
    /// record, by the innermost type record around the local type, by the
    /// function's parents and by an extension's name, so an outer, another
    /// target's, a private or a same-named local type may be taken for it, or
    /// none; and a USR may be put to the wrong function, or to none.
    /// Oracle: model (`CrossCheckCauses` over `CrossCheckWorld`, where each
    /// entry states the owner of the code it plants), which shares the
    /// design's sentences and the facts' types with the product, and no code;
    /// its header names the entries that rest on a decision and not on a
    /// meaning; planted defects: `ownerInAnotherTargetDetected`,
    /// `anyOwnerOfTwoDetected`, `localsToldApartWronglyDetected` and
    /// `CrossCheckWorldPBT+Defects`.
    /// The runs are `CrossCheckWorldGen.localRuns`, 870. The rarest required
    /// label, `localMissedByIndex`, comes in 1,218 of 50,000 draws
    /// (`CrossCheckWorldGenTests`), so 870 runs miss it with a chance of about
    /// 5 × 10⁻¹⁰ (design D14's 10⁻⁶ asks for 561, and 844 with a margin of a
    /// half).
    /// Tier: Strict (stop-ship).
    @Test(
        "planted causes about a local type give exactly their items, explained when its enclosing type is M7's owner",
        .timeLimit(PBTBudget.timeLimit)
    )
    func localItemsAreThePlantedCauses() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(CrossCheckWorldGen.localRuns),
            input: CrossCheckWorldGen.localCases
        ) { drawn in
            PBTTrace.note(drawn)
            CrossCheckWorldGen.labels(drawn.planting).forEach(tally.fire)
            let world = drawn.planting.world
            if Self.checkItems(world, CrossCheck.make(world.facts)) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents(of: .locals), unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a local type in an extension of another target's type has no owner, so nothing explains its edge")
    func ownerStep4AcrossTargetsGivesNoOwner() {
        let world = Self.inExtensionAbroad
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "edges index Ext/Cup > Core/Lamp: crossModule",
            "edges syntax Core/Local in Core::Cup.value > Core/Lamp: unclassified",
            "referrers index Core/Lamp > Ext/Cup: crossModule",
            "referrers syntax Core/Lamp > Core/Local in Core::Cup.value: unclassified"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a local type in the extension of a private type belongs to that one, not to the visible type of its name")
    func ownerIsTheTypeOfTheExtensionsFile() {
        let site = CrossCheckSite(from: "unused", into: "Core/Lamp", end: .into)
        let world = CrossCheckCauses.localInExtensionOfPrivateType.planted(in: .sample, at: site)
        let block = CrossCheck.make(world.facts)
        let owner = "Core/Quill@Sources/Core/Nib.swift"
        let local = "Core/Local in Core::Quill.value @ Sources/Core/Nib.swift"

        #expect(Self.itemLines(block) == [
            "edges index \(owner) > Core/Lamp: localTypePlacement",
            "edges syntax \(local) > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > \(owner): localTypePlacement",
            "referrers syntax Core/Lamp > \(local): localTypePlacement"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a planted defect's block fails the planted worlds' check: an owner taken from another target")
    func ownerInAnotherTargetDetected() {
        Self.expectDetected(
            "a local type's owner from another target",
            in: Self.inExtensionAbroad,
            sourceLocation: #_sourceLocation
        ) { block in
            CrossCheckPBT.relabelling(block, .unclassified, as: .localTypePlacement)
        }
    }

    @Test("a planted defect's block fails the planted worlds' check: an owner though two types stand on the record")
    func anyOwnerOfTwoDetected() {
        let site = CrossCheckSite(from: "unused", into: "Core/Lamp", end: .into)
        let world = CrossCheckCauses.localOnTwoTypesRecord.planted(in: .sample, at: site)

        Self.expectDetected("any owner of two on a record", in: world, sourceLocation: #_sourceLocation) { block in
            CrossCheckPBT.relabelling(block, .unclassified, as: .localTypePlacement)
        }
    }

    @Test("a planted defect's block fails the planted worlds' check: no local type, or every one, told apart")
    func localsToldApartWronglyDetected() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let named = CrossCheckCauses.localsOfOneName.planted(in: .sample, at: site)
        let unnamed = CrossCheckCauses.localsOfUnnamedFunctions.planted(in: .sample, at: site)
        let locals = unnamed.syntaxTypes.map(\.identity).filter { $0.localTo.isEmpty == false }
        let rows = unnamed.indexNodes.filter { $0.usr.contains("/Local#") }

        Self.expectDetected("no local type told apart", in: named, sourceLocation: #_sourceLocation) { _ in
            var facts = named.facts
            facts.localTypes = CrossCheckFacts.LocalTypes()
            return CrossCheck.make(facts)
        }
        #expect(locals.count == 2 && rows.count == 2)
        Self.expectDetected("every local type told apart", in: unnamed, sourceLocation: #_sourceLocation) { _ in
            var facts = unnamed.facts
            facts.tellApart(Dictionary(uniqueKeysWithValues: zip(rows.map { SpelledName($0.usr) }, locals)))
            return CrossCheck.make(facts)
        }
    }
}
