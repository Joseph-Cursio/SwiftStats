//
//  CrossCheckWorldPBT+Rename.swift
//  SwiftStatsCoreTests
//
//  What the cross-check says of a planted world hangs on no name: with its
//  modules and types renamed, the items are the same ones renamed. Unlike the
//  rest of the suite this asks nothing of `CrossCheckCauses`, which only makes
//  worlds with items in them.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// The rename's base runs: the rarest required antecedent, an item across
    /// modules of which one is renamed, comes in 1,561 of 50,000 draws
    /// (`CrossCheckRenameGenTests`), so 670 runs miss it with a chance of about
    /// 6 × 10⁻¹⁰ (design D14's 10⁻⁶ asks for 436, and 657 with a margin of a
    /// half).
    static let renameRuns = 670
    /// What the rename property must reach.
    static let renameAntecedents = [
        CrossCheckWorldGen.plantedLabel, CrossCheckWorldGen.renamedModuleLabel, CrossCheckWorldGen.renamedNestedLabel,
        CrossCheckWorldGen.pastASCIILabel, CrossCheckWorldGen.reorderedLabel, CrossCheckWorldGen.nearFamiliesLabel,
        CrossCheckWorldGen.caseFamiliesLabel, CrossCheckWorldGen.underscoreLabel, CrossCheckWorldGen.crossingLabel
    ] + CrossCheckCause.Group.allCases.map { "group \($0.rawValue)" }

    /// The names of the sample's targets and a few of its types, renamed: the
    /// first target comes last, and three names are past ASCII, one of them
    /// spelled with a combining accent.
    static let sampleMap = CrossCheckRenameMap(names: [
        "Core": "Zo\u{EB}", "Ext": "\u{65E5}\u{672C}", "App": "Base", "Alpha": "E\u{301}cho", "Outer": "inner",
        "Left": "Zebra", "Desk": "Lamp", "Lamp": "Desk"
    ])

    /// The sample with `crossModuleCycle`, which has items of `Core` and `Ext`.
    static let crossModuleWorld = CrossCheckCauses.crossModuleCycle.planted(
        in: .sample,
        at: CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
    )

    /// Whether `renamed`, the block of facts renamed by `map`, says what
    /// `block`, that of the facts themselves, does: the same items with every
    /// name mapped, each field of theirs included, and the same agreements,
    /// pairs left out and counts. The order of the items isn't compared, since
    /// it follows the names. Records an issue for each line that one of the two
    /// has more often.
    static func checkRename(
        _ block: CrossCheckReport,
        _ renamed: CrossCheckReport,
        by map: CrossCheckRenameMap
    ) -> Bool {
        let isCompared = block.notCompared == nil && renamed.notCompared == nil
        return checkLines(
            block.items.map(map.line) + summaries(block) + ["both compared: true"],
            renamed.items.map(CrossCheckRenameMap.unchanged.line) + summaries(renamed)
                + ["both compared: \(isCompared)"]
        )
    }

    /// What `block` says around its items, a line each. The counts are worked
    /// out from the items, so blocks whose items agree differ in them only
    /// where the counting itself goes by a name.
    private static func summaries(_ block: CrossCheckReport) -> [String] {
        let counts = (block.counts + block.countsBySide).map { count in
            "\(count.kind) \(count.family?.rawValue ?? "") \(count.side?.rawValue ?? ""): \(count.count)"
        }
        return blockLines(block) + counts.map { "count " + $0 }
    }

    /// Invariant: renaming the modules and types of a package, each name to
    /// one new name everywhere, renames the items and changes nothing else:
    /// no kind, side, field, agreement or count.
    /// Why it holds: design §6.3's rules ask whether two names are equal, or
    /// one path begins another, and never what a name is, but for the modules
    /// §6.2 and errata E8 and E9 write out, which keep theirs here.
    /// Why it might not: a rule may know a module by its name or a file by a
    /// type's, a name past ASCII may be cut or respelled, a prefix may be taken
    /// for a whole component, two names that differ in case for one, a leading
    /// underscore for a module the design leaves out, and new names sort
    /// otherwise, so whatever takes the first of several by name takes another
    /// one.
    /// Oracle: metamorphic; shares the facts' and items' types with the
    /// product, and the names of those modules; planted defects:
    /// `changedFieldDetected`, `exchangedKindsDetected`,
    /// `exchangedSidesDetected`, `nothingComparedDetected`,
    /// `classifierByNameDetected`, `excludedByNameDetected` and
    /// `respelledNameDetected`.
    /// Tier: Strict (stop-ship).
    @Test(
        "renaming a package's modules and types renames the cross-check's items and changes nothing else",
        .timeLimit(PBTBudget.timeLimit)
    )
    func renamingTheWorldMapsTheItems() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(Self.renameRuns),
            input: CrossCheckWorldGen.renameCases
        ) { drawn in
            PBTTrace.note(drawn)
            CrossCheckWorldGen.labels(of: drawn).forEach(tally.fire)
            let facts = drawn.planting.world.facts
            let block = CrossCheck.make(facts)
            let renamed = CrossCheck.make(drawn.map.facts(facts))
            if Self.checkRename(block, renamed, by: drawn.map) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.renameAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
