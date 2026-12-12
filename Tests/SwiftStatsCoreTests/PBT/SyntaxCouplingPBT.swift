import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the syntax side's coupling (M7b, design §2, §9.4), as a
/// scan measures it (`PackageScanner.measure`): over small drafted
/// packages (`SyntaxModuleGen`), each type's `ceTotal` is its four
/// classes' sum and its stored out-edges, and its `caWithinModule` its
/// stored in-edges' distinct sources; the stored cycles are the strongly
/// connected components of the stored edges by a reachability model, not
/// Tarjan's walk, numbered largest first, then by first member; and
/// handing the targets and files over in any order gives byte-identical
/// JSON. Over the fixture corpus (`+Trivia`), trivia-only edits leave
/// every value, edge and cycle alone, positions left out, and the soak
/// walks the same over SwiftStats' own sources; and every corpus file's
/// records keep SwiftCodeMetrics' parameter counts equal to SwiftStats'
/// own and their receiver counts summing to their fan-out (`+Corpus`).
/// Each property has examples calling its shared check (`+Examples`),
/// and meta-tests feed planted defects' blocks to the checks
/// (`+Defects`).
@Suite("Syntax coupling: properties", .tags(.pbt))
struct SyntaxCouplingPBT {
    /// The configuration every measure takes: the package's defaults.
    static let configuration = SwiftStatsConfiguration()
    /// The platform table every measure takes: the Coupling fixture's
    /// trimmed one, so no value depends on the SDK.
    static let table = SyntaxWalkHarness.fixtureTable
    /// The base runs of `ceIsTheEdgeCount`, over the engine's 100: a
    /// measure costs about 10 ms. Its rarest required class, a twin
    /// declaration (always of another kind), comes in 180 of
    /// `SyntaxModuleGenTests`' 1,000 draws. Design D14's 10⁻⁶ asks for 70
    /// runs; with M7b PBT round 2's 1.5× margin (design-v2 §2.3) it asks
    /// ln(10⁻⁶)/ln(1 − 0.180/1.5) = 108.1, so 109 (100 until round 2's
    /// PR 1). 109 runs miss it with chance `(1 - 0.180)^109`, about
    /// 4.0 × 10⁻¹⁰.
    static let edgeRuns = 109
    /// The base runs of `cyclesAreSCCs`, over the engine's 100: its rarest
    /// required class, two stored cycles of one size (the numbering's
    /// tie-break), is fired from the stored cycles, which a passing run's
    /// equal the model's (`storedEdgesAreTheDraftsReferences`), so it
    /// comes in 98 of the census seed's 1,000 drafts, the model's count
    /// (`SyntaxDraftCycleCensusTests.census`; the drafts' own label, 80,
    /// misreads the cycles of a few). D14 asks for 134 runs; with the 1.5×
    /// margin, ln(10⁻⁶)/ln(1 − 0.098/1.5) = 204.5, so 205 (200 until
    /// round 2's PR 1). 205 runs miss it with chance `(1 - 0.098)^205`,
    /// about 6.6 × 10⁻¹⁰; a cycle of three or more comes in 194, a 2-cycle
    /// in 454.
    static let cycleRuns = 205
    /// The base runs of `walkIsOrderFree`, over the engine's 100: each run
    /// measures twice. Its rarest required class, a twin declaration
    /// (always of another kind), comes in 180 of the census' 1,000 draws;
    /// as `edgeRuns`, D14 with the 1.5× margin asks for 109 (100 until
    /// round 2's PR 1): `(1 - 0.180)^109`, about 4.0 × 10⁻¹⁰.
    static let orderRuns = 109
    /// The base runs of `triviaLeavesCouplingAlone`, the engine's 100, as
    /// P4.1's: each run measures a corpus file twice.
    static let triviaRuns = 100

    /// The classes `ceIsTheEdgeCount` must reach.
    static let edgeAntecedents = SyntaxModuleDraft.Form.allCases.map(SyntaxModuleDraft.label) + [
        SyntaxModuleDraft.nestedType, SyntaxModuleDraft.extensionNested, SyntaxModuleDraft.localType,
        SyntaxModuleDraft.groupType, SyntaxModuleDraft.crossTarget, SyntaxModuleDraft.fileScopedType,
        SyntaxModuleDraft.twinType
    ]
    /// The classes `cyclesAreSCCs` must reach, fired from the stored
    /// cycles (`storedCycleLabels`), not the draft's.
    static let cycleAntecedents = [
        storedTwoCycle, storedLongCycle, storedSameSize
    ]
    /// When a stored cycle has two members.
    static let storedTwoCycle = "a stored 2-cycle"
    /// When a stored cycle has three or more.
    static let storedLongCycle = "a stored cycle of three or more"
    /// When two stored cycles have one size.
    static let storedSameSize = "two stored cycles of one size"
    /// The classes `walkIsOrderFree` must reach.
    static let orderAntecedents = [
        SyntaxModuleDraft.severalTargets, SyntaxModuleDraft.severalFiles, SyntaxModuleDraft.dashedTarget,
        SyntaxModuleDraft.twinType
    ]

    /// Invariant: every stored type's `ceTotal` is its four classes' sum
    /// and the number of its stored out-edges, and its `caWithinModule` the
    /// number of distinct sources of its stored in-edges; no edge is
    /// dropped.
    /// Why it holds: design §2.3 (`ceTotal` = the sum of the four, every
    /// edge having a target class) and §2.4 (one row per SwiftCodeMetrics
    /// edge whose two endpoints joined; `caWithinModule`, distinct module
    /// types with an edge to it); SwiftCodeMetrics counts both from the
    /// edges it lists (`TypeEdges.edges`).
    /// Why it might not: an edge with an unjoined endpoint isn't stored
    /// (§2.4's warning), so the law is stated with none dropped; drafts
    /// declare no type SwiftStats can't record; nested, local and extension
    /// types, groups, typealiases, cross-target names and twins are drawn.
    /// Oracle: postconditions; planted defects: `ceNamespace` left out of
    /// the sum, an edge left unstored, an in-edge source counted twice
    /// (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "every type's ceTotal is its classes' sum and its stored out-edges, caWithinModule its in-edge sources",
        .timeLimit(PBTBudget.timeLimit)
    )
    func ceIsTheEdgeCount() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.edgeRuns), input: SyntaxModuleGen.drafted) { draft in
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
            if Self.checkEdgeCounts(measured.coupling) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.edgeAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    /// Invariant: the stored cycles are exactly the strongly connected
    /// components of two or more stored types under the stored edges,
    /// numbered from 1, largest first, then by first member, members in
    /// identity order; each type's `cycle` is its cycle's number.
    /// Why it holds: design §2.4 (SwiftCodeMetrics' Tarjan SCCs over all
    /// edge kinds, the nesting family excluded, as its edges are; mapped to
    /// stored types; numbered as `TypeCycles` numbers USR cycles).
    /// Why it might not: a cycle member that joined no type record would
    /// leave a cycle no stored SCC gives, which drafts never declare; the
    /// model is a transitive closure, not Tarjan's walk, and its order
    /// compares Unicode scalars itself.
    /// Oracle: model (`ReachabilityModel`); planted defects: the
    /// numbering's tie-break reversed, a cycle's members in reverse order,
    /// a 2-cycle left out (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "the stored cycles are the stored edges' SCCs by reachability, numbered largest first, then by first member",
        .timeLimit(PBTBudget.timeLimit)
    )
    func cyclesAreSCCs() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.cycleRuns), input: SyntaxModuleGen.drafted) { draft in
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
            Self.storedCycleLabels(measured.coupling.report).forEach(tally.fire)
            if Self.checkCycles(measured.coupling.report) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.cycleAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    /// Invariant: measuring a package with its targets, and each target's
    /// files, handed over in any order gives byte-identical
    /// `syntaxCoupling` JSON, module values and coupling warnings.
    /// Why it holds: design §1.3 (the walk orders targets by name in code
    /// point order and files by NFC bytes before SwiftCodeMetrics sees
    /// them, since its output depends on input order) and every list of
    /// the block is sorted by stated keys (`SyntaxCouplingBuilder`).
    /// Why it might not: SwiftCodeMetrics takes a merged type's kind from
    /// its first declaration, so a twin under `#if` shows a walk that
    /// follows the input's order; several targets, files and the dashed
    /// target are drawn.
    /// Oracle: metamorphic (the package in the resolver's order); planted
    /// defects: step 9's calibration (the walk's file order dropped).
    /// Tier: Strict (stop-ship).
    @Test(
        "measuring a package's targets and files in any order gives byte-identical syntaxCoupling JSON",
        .timeLimit(PBTBudget.timeLimit)
    )
    func walkIsOrderFree() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.orderRuns), input: SyntaxModuleGen.ordered) { ordered in
            PBTTrace.note(ordered)
            ordered.draft.labels.forEach(tally.fire)
            guard let made = try? CouplingPackage(ordered.draft) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            defer { made.remove() }
            let original = PackageScanner.measure(
                made.targets,
                root: made.root,
                configuration: Self.configuration,
                moduleNames: made.names,
                platformTable: Self.table
            )
            let permuted = PackageScanner.measure(
                made.reordered(by: ordered.keys),
                root: made.root,
                configuration: Self.configuration,
                moduleNames: made.names,
                platformTable: Self.table
            )
            if Self.checkOrderFree(original: Self.json(original.coupling), permuted: Self.json(permuted.coupling))
                == false {
                PBTTrace.firstFailure(ordered, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.orderAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
