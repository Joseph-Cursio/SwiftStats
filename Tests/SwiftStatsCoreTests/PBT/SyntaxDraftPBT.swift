import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the syntax side against the draft (M7b PBT round 2,
/// PR 1): over small drafted packages (`SyntaxModuleGen.drafted`), what a
/// scan stores is what an independent reference written from the
/// SwiftCodeMetrics Spec and the M7b design, `SyntaxDraftModel`, says the
/// draft's text should give. Here, the stored types: each identity, kind,
/// `isTest` and place, and no join warning. Each property has named
/// examples calling its shared check (`+TypeExamples`), and meta-tests
/// feeding planted defects' output to it (`+Defects`); more examples live
/// in `SyntaxDraftExampleTests`.
@Suite("Syntax draft: properties", .tags(.pbt))
struct SyntaxDraftPBT {
    /// The configuration every measure takes: the package's defaults.
    static let configuration = SwiftStatsConfiguration()
    /// The platform table every measure takes: the Coupling fixture's
    /// trimmed one, as `SyntaxCouplingPBT`'s, so no value depends on the
    /// SDK.
    static let table = SyntaxWalkHarness.fixtureTable
    /// The base runs of `storedTypesAreTheDraftsTypes` (design-v2 R2.1): a
    /// measure costs about 11 ms. Its rarest required class, two facts of
    /// one group in two files, comes in 168 of `SyntaxModuleGenTests`'
    /// 1,000 draws, so 160 runs miss it with chance `(1 - 0.168)^160`,
    /// about 1.7 × 10⁻¹³ (design D14's 10⁻⁶ asks for 76; the card's 160,
    /// with its 1.5× margin, asks for a count of 125). The next rarest, a
    /// test target (175), a twin declaration (180) and NFC order differing
    /// from raw-byte order (339), clear 125 too. Two local types sharing a
    /// name, the rarest at 166 before sibling locals took the named slot
    /// of the one before them (`SyntaxModuleGen.siblingLocalRate`), come
    /// in 292.
    static let typeRuns = 160

    /// The classes `storedTypesAreTheDraftsTypes` must reach: each kind of
    /// stored type the model derives (a nested type, one through an
    /// extension, a file-scoped family, a local type and two sharing a
    /// name, a group, its nested struct and a group in two files, a twin),
    /// the dashed and the test target, and the file names whose orders
    /// disagree.
    static let typeAntecedents = [
        SyntaxModuleDraft.sharedLocal, SyntaxModuleDraft.groupNested, SyntaxModuleDraft.testTarget,
        SyntaxModuleDraft.nfdFileName, SyntaxModuleDraft.nfcOrderDiffers, SyntaxModuleDraft.groupTwoFiles,
        SyntaxModuleDraft.twinType, SyntaxModuleDraft.fileScopedType, SyntaxModuleDraft.localType,
        SyntaxModuleDraft.groupType, SyntaxModuleDraft.nestedType, SyntaxModuleDraft.extensionNested,
        SyntaxModuleDraft.dashedTarget
    ]

    /// Invariant: the syntax types a scan of a drafted package stores are
    /// `SyntaxDraftModel.types(of:)`, each with its identity (target name,
    /// path, `typeFile`, kind class, `localTo`), kind, `isTest`, file and
    /// line, and the scan gives no warning.
    /// Why it holds: Spec §2.2 (keys, a file only for a `private` type,
    /// local types, extension merging and groups, nesting families), §2.5
    /// and §7.3; M7b design §1.2 (target names out), §1.3 (the walk's
    /// order), §2.3 (`kind`, `isTest`, `file`, `line`), §3.2 (expected path,
    /// the primary record in the walk's order, ruled 2026-12-11), §3.3
    /// (one group per module and extended type, at its first fact by code
    /// point order), §3.4, §3.6 (identity; a local's `typeFile` is `''`
    /// unless it is itself `private`, ruled 2026-12-11) and §3.7 (a join
    /// that leaves anything out warns; drafts leave nothing out).
    /// Why it might not: a `localTo` is SwiftStats' function key, whose
    /// text the sections leave open, so a stored local is matched to the
    /// model's by target, path, file and line and its texts must name the
    /// model's functions one to one; module and path texts are ASCII, but
    /// a `localTo` ends in its file's name for a file-scoped family's
    /// function, so `localTo`s, files and `typeFile`s, which may be NFD,
    /// are compared by Unicode scalars, not by `String`'s canonical
    /// equivalence (each draft spells a file name one way only,
    /// `SyntaxModuleDraft.fileNames(of:)`, so this is not yet needed, but a
    /// widening that spells it both ways would merge texts); drafts reach no
    /// unresolved extension, no qualified or aliased extension head and no
    /// head in another target.
    /// Oracle: reference (`SyntaxDraftModel`, written from the Spec and the
    /// design by an author who read none of the join, identity or builder
    /// code; brought up on 21,600 drafts); shares: the Spec's and the
    /// design's words, the normaliser `NFC.normalized` (pinned by
    /// `NFCTests`), and, for a group of a `private` type extended from
    /// another file, SwiftCodeMetrics' behaviour seen at the r2p1-07
    /// bring-up; planted defects: the path ignoring the outermost
    /// extension, the twin's kind from the last declaration (meta-test),
    /// `localTo` from the host type (meta-test), the dashed target under
    /// its C99 name (meta-test), a group at its last file (meta-test), a
    /// group's facts in two files ordered by offset (round 1's OL29,
    /// OL30), a local given its `private` family's file.
    /// Tier: Strict (stop-ship).
    @Test(
        "the stored syntax types are the draft model's, identities, kinds, isTest and places, with no join warning",
        .timeLimit(PBTBudget.timeLimit)
    )
    func storedTypesAreTheDraftsTypes() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.typeRuns), input: SyntaxModuleGen.drafted) { draft in
            PBTTrace.note(draft)
            draft.labels.forEach(tally.fire)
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
            if Self.checkTypes(of: draft, stored: measured.coupling.report.types, warnings: measured.warnings)
                == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.typeAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
