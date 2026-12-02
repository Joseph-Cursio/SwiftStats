import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The mutation carry's refusals as a model (design §5.1, M2): held
/// mutation results H and a rescan S of the same tree
/// (`MutationCarryBase`, from the Coverage fixture and recorded run the
/// mutation carry tests use), perturbed by sets of the mutation catalogue
/// (`CarryGen+Mutation.swift`), each perturbation compared or ignored as a
/// function of H. `MutationCarry.refusal(of:git:records:files:)` must give
/// no reason when nothing compared changed (reflexivity, monotonicity), a
/// reason when anything did (soundness), naming the first check that
/// fails in the carry's order, by its field and key or path (order: the
/// state, then the keys a mutant names in sorted order, then the least
/// added production key, then the files holding mapped mutants by NFC
/// path, then the least file now scanned holding unparsed mutants); the
/// snapshot overload must agree with it; and
/// `MutationCarry.carried(_:onto:)` must carry H's results whole under
/// its original run, say when they were collected, keep the warnings
/// describing them, and be a fixed point: holding its carry and carrying
/// that again gives the same snapshot, with no new warning. The property
/// samples sets of three to six perturbations; the walk visits the base,
/// every single perturbation and every ordered pair, on both trees; the
/// held-side walk damages H's stored rows (its run failed, its scan row
/// removed, a mutant row unreadable, the mutant rows of a record removed)
/// and saves S through the store, which reports the damage or carries
/// nothing, or carries exactly what the rows hold. Each has examples
/// calling the shared checks, and meta-tests feed planted defects'
/// reasons to them.
@Suite("Mutation carry refusals: properties", .tags(.pbt))
struct MutationCarryPBT {
    /// The base runs of the property: the engine's 100 (design §5.1). A
    /// run applies its set whole, its ignored perturbations alone and each
    /// compared one with them, asks for the refusals and carries twice,
    /// about two milliseconds in a debug build, most of it the refusals
    /// themselves (each puts every scanned file and held mutant's path in
    /// NFC). The rarest class the property requires, a held key failing
    /// with an added key, fires in 280 of `MutationCarryGenTests`'s 1,000
    /// cases, so 100 runs miss it with chance `(1 - 0.280)^100`, about
    /// 5 x 10^-15 (design D14; 43 runs would still meet 10^-6); a
    /// held-side command fires in 363, a record check with a file check in
    /// 470, a state check with a key check in 498, several checks failing
    /// in 868 and an ignored perturbation in 870. Six classes aren't
    /// required: only ignored perturbations, in 18, as every run with an
    /// ignored perturbation carries those; and five that hang on a specific
    /// pair of perturbations, which the walk visits instead: a mapped file
    /// failing with an unparsed one (116; 100 runs would miss it with
    /// chance about 4 x 10^-6), H holding no mutant in what S edits (53),
    /// both added keys (21), both files of the NFC pair (18) and both files
    /// holding unparsed mutants (12).
    static let modelRuns = 100

    /// The base of `input`'s tree among `bases`.
    static func base(of input: MutationCarryCase, in bases: [MutationCarryBase]) -> MutationCarryBase? {
        bases.first { $0.tree == input.tree }
    }

    // MARK: M2, mutation

    /// Invariant: the mutation carry refuses exactly when a compared field
    /// of H or S changed, naming the first check that fails in its order,
    /// the snapshot overload agreeing, and refuses each compared change
    /// among the ignored ones naming it; what it ignores it carries whole,
    /// and carrying its carry again changes nothing and adds no warning.
    /// Why it holds: `MutationCarry`'s header ("both scans saw a commit
    /// and the same tree ..., the results were mapped by the rule this
    /// build maps by, every record a stored mutant names is a production
    /// record of the scan in the same file over the same lines, every
    /// production record of the scan was one of the held scan's ..., every
    /// scanned file holding mapped mutants has the bytes they were tested
    /// on, and no mutant left unmapped because its file wasn't parsed lies
    /// in a file the scan now parses"; "a carried result keeps the
    /// original runs, identity, version, options and duration, state
    /// `ran`, a reason saying when the results were collected, each
    /// mutant's own `carried` flag and the warnings describing it");
    /// `recordsRefusal`'s, `filesRefusal`'s and `unparsedRefusal`'s
    /// docstrings ("naming the first such key", "the first such path",
    /// "Paths are compared in NFC"); design §5.1's order; `HeldMutation`'s
    /// header for what a carry is held as; `carried`'s docstring (a
    /// warning "which a later carry doesn't repeat").
    /// Why it might not: the bases are one package's records (40
    /// production records in twelve files, eight test records) and its
    /// recorded run's 43 mutants, with four added (two attached, for the
    /// NFC order, one placed in a type in a file of its own, and one
    /// unmapped as not parsed); each compared perturbation of a record or
    /// file of S's has its own record or file, so no two of a set cancel;
    /// the held-side commands remove mutants of three of them (`anyLarge(_:)`'s,
    /// `secondSecret()`'s, the excluded file's), which the carry can't see
    /// but which make ignored what S does to them; a held-side command the
    /// pure carry can't see (a failed run, a missing scan row, unreadable
    /// rows) is walked through the store instead (`heldSideCommands`); the
    /// order is checked by the field's words and the key or path named,
    /// not the reason's text.
    /// Oracle: model (`CarryGen.MutationPerturbation.effects(in:among:)`,
    /// from the header's sentence and the design's order) and
    /// postconditions; planted defects (step 24b): a record's first line,
    /// last line or file left out of the comparison, the added-key check
    /// skipped, added keys before held ones, files before records, the
    /// tree checked before the commit, the dirty hash, H's commit or H's
    /// `map:` rule not compared, the held keys checked in reverse, a
    /// file's bytes not compared, an unscanned file passed, dropped
    /// mutants counted as unparsed, the `not parsed` reason or the file
    /// place left out, records no mutant names or test records compared,
    /// the snapshot overload comparing H's git with itself, the warnings
    /// describing H, the notice of S's own run or a mutant dropped from
    /// the carry, a carried run's date repeated, mutants placed in a type
    /// left out of the files check, and the notice of an own run asked for
    /// and skipped left out, each detected in 20 of 20 runs. Three order
    /// defects are pair-specific, so the walk and meta-tests calibrate
    /// them: unparsed files checked before mapped ones (the property 15 of
    /// 20), the greatest added key named (3 of 20) and the files checked
    /// in byte order, not NFC (6 of 20), as a set must hold both
    /// perturbations of the pair and nothing failing earlier; the walk
    /// detects each, 1 of 1, and so does a meta-test in
    /// `MutationCarryPBT+Defects`. The review's: an own run a backfill
    /// without tools skipped read as asked for (its notice given), 20 of 20.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        the mutation carry refuses exactly when a compared field changed, naming the first check that fails, carries \
        what it ignores whole, and carrying its carry again changes nothing and adds no warning
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func refusalsFollowTheModel() async throws {
        let bases = try MutationCarryBase.all()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: CarryGen.mutationCases) { input in
            PBTTrace.note(input)
            guard let base = Self.base(of: input, in: bases) else {
                Issue.record("no base for the \(input.tree) tree")
                return
            }
            input.labels(in: base).forEach(tally.fire)
            let all = base.applying(input.perturbations)
            let (held, git, report) = (all.held, all.scan.info.git, all.scan.report)
            let reason = MutationCarry.refusal(of: held, git: git, records: report.records, files: report.files)
            let snapshotReason = MutationCarry.refusal(of: held, onto: all.scan)
            let alone = base.alone(input).map { ($0.0, MutationCarry.refusal(of: $0.1.held, onto: $0.1.scan)) }
            let ignored = base.applying(input.ignored(in: base))
            let carried = MutationCarry.carried(ignored.held, onto: ignored.scan)
            let reheld = MutationCarryBase.hold(carried)
            let carry = Carry(
                perturbed: ignored,
                reason: MutationCarry.refusal(of: ignored.held, onto: ignored.scan),
                carried: carried,
                reheld: reheld,
                reheldReason: reheld.flatMap { MutationCarry.refusal(of: $0, onto: ignored.scan) },
                recarried: reheld.map { MutationCarry.carried($0, onto: ignored.scan) }
            )
            let kept = [
                Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason),
                Self.checkAlone(alone, base: base),
                Self.checkCarry(carry)
            ]
            if kept.contains(false) {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(MutationCarryCase.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
