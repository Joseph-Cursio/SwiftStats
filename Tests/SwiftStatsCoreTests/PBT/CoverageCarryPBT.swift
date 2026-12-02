import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The coverage carry's refusals as a model (design §5.1, M2): a held
/// snapshot H with coverage and a rescan S of the same tree
/// (`CoverageCarryBase`, from the shapes package the carry tests use),
/// perturbed by sets of the coverage catalogue (`CarryGen+Coverage.swift`),
/// each perturbation compared or ignored as a function of H.
/// `CoverageCarry.refusal(of:git:records:)` must give no reason when
/// nothing compared changed (reflexivity, monotonicity), a reason when
/// anything did (soundness), naming the first check that fails in the
/// carry's order, by its field and key (order: the state, then held keys
/// in sorted order, then the least added production key); the snapshot
/// overload must agree with it; and `CoverageCarry.carried(_:onto:)` must
/// carry H's coverage whole under its original run, say when it was
/// collected, keep the warnings mapping it gave, say in one notice how S's
/// own coverage run ended when it was asked for and failed or was skipped
/// (none otherwise), and be a fixed point: holding its carry and carrying
/// that again gives the same snapshot, with no new warning. The property
/// samples sets of three to six perturbations; the walk visits the base,
/// every single perturbation and every ordered pair, on both trees; the
/// held-side walk damages H's stored rows (its collector failed, a
/// coverage row removed, its line data unreadable) and saves S through
/// the store, which refuses, reports the damage or carries nothing, never
/// coverage with a record missing. Each has examples calling the shared
/// checks, and meta-tests feed planted defects' reasons to them.
@Suite("Coverage carry refusals: properties", .tags(.pbt))
struct CoverageCarryPBT {
    /// The base runs of the property: the engine's 100 (design §5.1). A
    /// run applies its set whole, its ignored perturbations alone and each
    /// compared one with them, asks for the refusals and carries twice,
    /// under a millisecond in a debug build. The rarest class the property
    /// requires, S's own coverage run asked for and skipped (the notice of
    /// a skip), fires in 150 of `CoverageCarryGenTests`'s 1,000 cases, so
    /// 100 runs miss it with chance `(1 - 0.150)^100`, about 9 x 10^-8
    /// (design D14); a held key failing with an added key fires in 436
    /// (about 10^-25), a held-side command in 440, a state check with a key
    /// check in 620, several checks failing in 879 and an ignored
    /// perturbation in 887. Two classes aren't required: only ignored
    /// perturbations, in 20, as every run with an ignored perturbation
    /// carries those; and H holding no coverage of a record S edits, in 47,
    /// which 100 runs miss with chance about 0.008, so the walk visits its
    /// four pairs on each tree instead
    /// (`CoverageCarryGenTests.ignoringIsClosed`). Every run checks the
    /// notice of S's own run: a base S's run is a plain scan's skip, which
    /// gives none, and a failed run (159 cases) gives one.
    static let modelRuns = 100
    /// The base of `input`'s tree among `bases`.
    static func base(of input: CoverageCarryCase, in bases: [CoverageCarryBase]) -> CoverageCarryBase? {
        bases.first { $0.tree == input.tree }
    }

    // MARK: M2, coverage

    /// Invariant: the coverage carry refuses exactly when a compared field
    /// of H or S changed, naming the first check that fails in its order,
    /// the snapshot overload agreeing, and refuses each compared change
    /// among the ignored ones naming it; what it ignores it carries whole,
    /// with the warnings mapping it gave and a notice of S's own run when
    /// it was asked for and didn't run, and carrying its carry again
    /// changes nothing and adds no warning.
    /// Why it holds: `CoverageCarry`'s header ("both scans saw a commit
    /// ... and the same tree ..., the coverage was mapped by the rule this
    /// build maps by and its public functions linked to tests by the rule
    /// this build links by, and its records are exactly the new scan's
    /// production records, each over the same lines"; "a carried run keeps
    /// the original's identity, version, options and duration, and says
    /// when its coverage was collected"; "the warnings mapping it gave come
    /// with it"; "a rescan whose run was asked for and failed or was
    /// skipped ... says so in a warning", the reasons of an unasked skip
    /// restated from their constants' docstrings, `unaskedReasons`);
    /// `recordsRefusal`'s docstring
    /// ("naming the first key that differs"); `HeldCoverage`'s header for
    /// what a carry is held as; `CollectorRunInfo+Carry`'s header (a date
    /// an earlier carry put there isn't repeated); `carried`'s docstring (a
    /// warning "which a later carry doesn't repeat").
    /// Why it might not: the bases are one package's records (eight
    /// production records in two files, one test record); each compared
    /// perturbation of a record of S's has its own record, so no two of a
    /// set cancel, and the held-side commands remove rows of three of them
    /// (the setter's alone, `helper()`'s and `makeIterator()`'s beside S
    /// removing them from its production records); a held-side command the pure carry can't see (a failed
    /// collector, unreadable rows) is walked through the store instead
    /// (`heldSideCommands`); the order is checked by the field's words and
    /// the key named, not the reason's text.
    /// Oracle: model (`CarryGen.CoveragePerturbation.effects(in:among:)`,
    /// from the header's sentence and the design's order) and
    /// postconditions; planted defects (step 24a and its review): a
    /// record's first line, last line or file left out of the comparison,
    /// H's spans iterated in place of its coverage rows, the added-key
    /// check skipped, the held keys checked in reverse, the tree checked
    /// before the commit, added keys before held ones, the dirty hash or
    /// H's commit not compared, test records compared, the snapshot
    /// overload comparing H's git with itself, a record dropped from the
    /// carried coverage and a carried run's date repeated, each detected in
    /// 20 of 20 runs; and (the SwiftMutator review) the notice reading
    /// another collector's run, never given, not given for a failed run or
    /// an asked-for skip, or given for an unasked skip in place of an asked
    /// one, and H's mapping warnings left out of the carry. Two order defects are pair-specific, so the walk and
    /// meta-tests calibrate them: the links rule checked before the map
    /// rule (the property 17 of 20) and the greatest added key named (12
    /// of 20), as a set must hold both perturbations of the pair; the walk
    /// detects each, 1 of 1, and so does a meta-test in
    /// `CoverageCarryPBT+Defects`.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        the coverage carry refuses exactly when a compared field changed, naming the first check that fails, carries \
        what it ignores whole, and carrying its carry again changes nothing and adds no warning
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func refusalsFollowTheModel() async throws {
        let bases = try CoverageCarryBase.all()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: CarryGen.coverageCases) { input in
            PBTTrace.note(input)
            guard let base = Self.base(of: input, in: bases) else {
                Issue.record("no base for the \(input.tree) tree")
                return
            }
            input.labels(in: base).forEach(tally.fire)
            let all = base.applying(input.perturbations)
            let reason = CoverageCarry.refusal(of: all.held, git: all.scan.info.git, records: all.scan.report.records)
            let snapshotReason = CoverageCarry.refusal(of: all.held, onto: all.scan)
            let alone = base.alone(input).map { sub, state in
                (sub, CoverageCarry.refusal(of: state.held, onto: state.scan))
            }
            let ignored = base.applying(input.ignored(in: base))
            let carried = CoverageCarry.carried(ignored.held, onto: ignored.scan)
            let reheld = CoverageCarryBase.hold(carried, collectedAt: ignored.held.coverage.collectedAt)
            let kept = [
                Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason),
                Self.checkAlone(alone, base: base),
                Self.checkCarry(Carry(
                    perturbed: ignored,
                    reason: CoverageCarry.refusal(of: ignored.held, onto: ignored.scan),
                    carried: carried,
                    reheld: reheld,
                    reheldReason: reheld.flatMap { CoverageCarry.refusal(of: $0, onto: ignored.scan) },
                    recarried: reheld.map { CoverageCarry.carried($0, onto: ignored.scan) }
                ))
            ]
            if kept.contains(false) {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(CoverageCarryCase.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
