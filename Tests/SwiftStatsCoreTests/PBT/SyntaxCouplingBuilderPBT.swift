import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the syntax side's edges, cycles and warnings (M7b, design
/// §2.4, §3.2, §3.3, §3.6, §3.7 and erratum E15), as
/// `SyntaxCouplingBuilder` makes them from SwiftCodeMetrics' analysis and
/// SwiftStats' type records. The package is fixed and its analysis is
/// edited (`SyntaxAnalysisGen`), so shapes come that a scan of real source
/// seldom gives: types with no record, two types on one identity, cycles
/// that lose their members, edges that no reference counts for. The answer
/// is `BuilderJoinModel`'s. The check is in `+Checks`, `+Examples` calls it
/// on four draws made by hand, and `+Defects` feeds it planted defects'
/// blocks.
@Suite("Syntax coupling builder: properties", .tags(.pbt))
struct SyntaxCouplingBuilderPBT {
    /// The base runs of `storedJoinMatchesTheModel`, over the engine's 100:
    /// its rarest required label, a reference to the second of two types on
    /// one identity, comes in 122 of `SyntaxAnalysisGenTests`' 1,000 draws,
    /// for which design D14 with a margin of a half asks for
    /// ln(10⁻⁶)/ln(1 − 0.122/1.5) = 162.9, so 163. A run costs about 5 ms
    /// and several labels must meet for some defects, so it is 300, which
    /// miss that label with chance `(1 - 0.122)^300`, about 1.1 × 10⁻¹⁷.
    static let joinRuns = 300

    /// Invariant: the stored types, edges, numbered cycles and warnings of
    /// a package are the reference model's, each list in its order.
    /// Why it holds: design §2.4 (an edge is stored when both ends are, the
    /// others counted in one warning; which references count for it, and
    /// where they are), §3.6 (the second of two types on one identity isn't
    /// stored), §3.7 (what joins nothing is a warning, sorted by file, line
    /// and message) and erratum E15 (`conditionalReferences`).
    /// Why it might not: two shapes of the draws have no SwiftCodeMetrics
    /// output behind them, a second entry for one edge and a reference of
    /// another bucket with a target; the package has no local type, no
    /// file-scoped one and no name in backticks, and is one target.
    /// Oracle: model (`BuilderJoinModel`), which shares with the product
    /// the design's words, `SyntaxTypeIdentity` and `ScanWarning`, and the
    /// readings its header lists, none of its code; planted defects:
    /// `SyntaxCouplingBuilderPBT+Defects`.
    /// Tier: Strict (stop-ship).
    @Test(
        "the stored types, edges, numbered cycles and warnings of an edited analysis are the model's, in order",
        .timeLimit(PBTBudget.timeLimit)
    )
    func storedJoinMatchesTheModel() async throws {
        let harness = try SyntaxAnalysisGen.harness()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.joinRuns), input: SyntaxAnalysisGen.drawn) { drawn in
            PBTTrace.note(drawn)
            SyntaxAnalysisGen.labels(of: drawn).forEach(tally.fire)
            guard let edited = try? SyntaxAnalysisGen.applied(drawn.draw, to: harness) else {
                Issue.record("the package couldn't be edited")
                return
            }
            let built = SyntaxCouplingBuilder.build(
                edited.syntax,
                edited.functions(),
                edited.collected,
                edited.inputs.parsedByTarget,
                names: edited.inputs.names
            )
            if Self.check(built, against: drawn.model) == false {
                PBTTrace.firstFailure(drawn, latch: latch, clauses: Self.faults(of: built, against: drawn.model))
            }
        }
        tally.report()
        tally.requireFired(SyntaxAnalysisGen.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
