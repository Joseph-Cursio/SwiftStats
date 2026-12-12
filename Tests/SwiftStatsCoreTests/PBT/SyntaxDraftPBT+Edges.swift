//
//  SyntaxDraftPBT+Edges.swift
//  SwiftStatsCoreTests
//
//  `storedEdgesAreTheDraftsReferences` (M7b PBT round 2, R2.2): the syntax
//  type edges and cycles a scan of a drafted package stores are the ones
//  `SyntaxDraftModel` reads off the draft's references, each with its
//  kinds and its first credited reference's place. Its shared check is in
//  `+EdgeChecks`, its named examples in `+EdgeExamples`, and its planted
//  defect meta-tests in `+EdgeValueDefects`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// The base runs of `storedEdgesAreTheDraftsReferences` (design-v2
    /// R2.2, provisional 142, recomputed from the pinned census and only
    /// raised): a run costs about 12 ms. Its rarest required class,
    /// two cycles of one size among the model's cycles, comes in 98 of the
    /// census seed's 1,000 draws (`SyntaxDraftCycleCensusTests.census`),
    /// and no weight draws it (it follows from the references). D14 with
    /// the design's 1.5× margin (design-v2 §2.3, the R2.2 card) asks
    /// ln(10⁻⁶)/ln(1 − 0.0653) = 204.48, so 205 runs; the runs stay at the
    /// 253 first recomputed here, from the draft's own label (80, which
    /// counted 4 draws whose model has no such pair), since a count is
    /// never lowered. Unmargined, 253 runs miss it with chance
    /// `(1 - 0.098)^253`, about 4.6 × 10⁻¹² (D14 asks 134). The 1.5× row for
    /// 253 runs is a count of 80; the next rarest, a twin declaration
    /// (180) and a cycle of three or more among the model's (194), clear
    /// it, as do the card's two new classes, a platform name spelled
    /// `Swift.<Name>` (206) and a local member of form signature (250),
    /// each over its row for 142 (140).
    static let edgeRuns = 253

    /// When the model's cycles hold a 2-cycle.
    static let modelTwoCycle = "a 2-cycle among the model's cycles"
    /// When they hold a cycle of three or more.
    static let modelLongCycle = "a cycle of three or more among the model's cycles"
    /// When two of them have one size (the numbering's tie-break).
    static let modelSameSize = "two of the model's cycles of one size"

    /// The classes `storedEdgesAreTheDraftsReferences` must reach: every
    /// reference form, whose kinds differ; a local member of form
    /// signature, a platform name spelled `Swift.<Name>`, two cycles of one
    /// size (the card's three); a 2-cycle and a longer one; a local type
    /// and two sharing a name (two sources of one three-part key); a
    /// group, whose members credit it; a file-scoped type, which another
    /// file can't name; a reference into another target, which gives no
    /// edge; a twin, whose kinds the model leaves open; and file names
    /// whose orders disagree (the first reference is by code point order).
    /// The cycle classes are the model's (`modelCycleLabels`), which a
    /// passing run's stored cycles equal.
    static let edgeAntecedents = [
        modelSameSize, SyntaxModuleDraft.localSignature, SyntaxModuleDraft.platformSpelled,
        modelLongCycle, modelTwoCycle, SyntaxModuleDraft.localType,
        SyntaxModuleDraft.sharedLocal, SyntaxModuleDraft.groupType, SyntaxModuleDraft.fileScopedType,
        SyntaxModuleDraft.crossTarget, SyntaxModuleDraft.twinType, SyntaxModuleDraft.nfcOrderDiffers
    ] + SyntaxModuleDraft.Form.allCases.map(SyntaxModuleDraft.label)

    /// The cycle classes `cycles`, the model's, fall in. The property
    /// fires these, not the draft's own cycle labels: those are read off
    /// the kept references (`draftCycles`) and miss what the model reads
    /// off the text, so they can count a class the stored cycles lack.
    static func modelCycleLabels(_ cycles: [Set<SyntaxDraftModel.Key>]) -> [String] {
        let sizes = cycles.map(\.count)
        return [
            (sizes.contains(SyntaxModuleDraft.pairCycle), modelTwoCycle),
            (sizes.contains { $0 > SyntaxModuleDraft.pairCycle }, modelLongCycle),
            (Set(sizes).count < sizes.count, modelSameSize)
        ].filter(\.0).map(\.1)
    }

    /// Invariant: the syntax type edges a scan of a drafted package stores
    /// are `SyntaxDraftModel.edges(of:)`, by their endpoints' identities,
    /// none stored twice; each edge's kinds are the model's where it
    /// decides them all and contain them otherwise, each stored once, in
    /// ascending raw value order; its `file` and `line` are one of the
    /// places the model admits for its first credited reference with a
    /// position (none only where the model admits none);
    /// and the stored cycles' member sets are the components of two or
    /// more over the model's edges, not over the stored ones.
    /// Why it holds: Spec §2.2 (nesting families, local types, groups),
    /// §2.4, §7.3 (where names are read, resolution, `Swift.`
    /// qualification), §9.4 (kinds, exclusions, module-local edges), §9.5
    /// and §10.3 (components over all edges), and the Spec's "Changes made
    /// during the v0.3 implementation" (inheritance-clause kinds, a
    /// protocol requirement's `signature`); M7b design §1.3 (a merged
    /// type's kind from its first declaration; SCM's sets sorted by raw
    /// value), §2.4 (kinds, sorted, credited references, the first with a
    /// position by file in code point order, then offset; ruled under Q1)
    /// and §3.3.
    /// Why it might not: an endpoint's `localTo` is SwiftStats' function
    /// key, whose text the sections leave open, so a local is matched to
    /// the model's by target, path, file and line, as R2.1 matches it; an
    /// extension member's kinds, kinds from a twin's declaration not read
    /// first, and the first place where a credit may have no position are
    /// lower bounds or admitted sets in the model, not exact values; files
    /// are compared by Unicode scalars, since a draft may name one in NFD.
    /// Oracle: reference (`SyntaxDraftModel`'s edges and cycles, written
    /// from the Spec and the design by an author who read none of the
    /// builder, attribution, join or identity code; brought up on 11,420
    /// drafts, check 0.1); shares: the Spec's and the design's words,
    /// `NFC.normalized` (pinned by `NFCTests`) through `types(of:)`'s
    /// orders, and `ReachabilityModel` for the components; planted
    /// defects: kinds replaced by the last credited reference's,
    /// `stored_property` and `case_payload` swapped (meta-test), a
    /// group's edges dropped (meta-test), the first reference taken from
    /// the last, kinds stored in descending order or one twice.
    /// Tier: Strict (stop-ship).
    @Test(
        "the stored syntax edges and cycles are the draft model's, with their kinds and first references",
        .timeLimit(PBTBudget.timeLimit)
    )
    func storedEdgesAreTheDraftsReferences() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.edgeRuns), input: SyntaxModuleGen.drafted) { draft in
            PBTTrace.note(draft)
            draft.labels.forEach(tally.fire)
            Self.modelCycleLabels(SyntaxDraftModel.cycles(of: draft)).forEach(tally.fire)
            guard let made = try? CouplingPackage(draft) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            defer { made.remove() }
            let measured = PackageScanner.measure(
                made.targets,
                root: made.root,
                configuration: Self.configuration,
                moduleNames: made.names,
                platformTable: Self.table
            )
            if Self.checkEdges(of: draft, report: measured.coupling.report) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.edgeAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
