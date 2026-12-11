import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The index carry's refusals as a model (design §5.1, M2): held T1
/// results H and a rescan S of the same tree (`IndexCarryBase`, from the
/// package and hand-made blocks the index carry tests use), perturbed by
/// sets of the index catalogue (`CarryGen+Index.swift`), each perturbation
/// compared or ignored as a function of H.
/// `IndexCarry.refusal(of:git:records:types:files:)` must give no reason
/// when nothing compared changed (reflexivity, monotonicity), a reason
/// when anything did (soundness), naming the first check that fails in the
/// carry's order, by its field and key, family or file (order: the state
/// and each ran reader's rules, then each held key in sorted order and its
/// fields in order, then the least added key, then the least gone family,
/// then the types gone or moved by file and name and the types added, then the
/// scanned files by path and the files no longer scanned); the snapshot
/// overload must agree with it; and `IndexCarry.carried(_:onto:)` must
/// carry H's three blocks, totals and `swiftc` findings whole under its
/// original runs, its report's statuses theirs and S's others, say when
/// they were collected, keep the warnings
/// describing them and S's other findings, and be a fixed point: holding
/// its carry and carrying that again gives the same snapshot, with no new
/// warning. The property samples sets of three to six perturbations; the
/// walk visits the base, every single perturbation and every ordered
/// pair; the held-side walk damages H's stored rows (its build failed, its
/// index failed with its rows gone, a row unreadable, a type-check total
/// removed) and saves S through the store, which reports the damage or
/// carries nothing, or carries exactly what the rows hold, never with
/// zeros for what is missing. Each has examples calling the shared checks,
/// and meta-tests feed planted defects' reasons to them.
@Suite("Index carry refusals: properties", .tags(.pbt))
struct IndexCarryPBT {
    /// The base runs of the property: 110, a tenth more than the engine's
    /// 100 (design §5.1), as design D14 asks. A run applies its set whole,
    /// its ignored perturbations alone and each compared one with them,
    /// asks for the refusals and carries twice, about one and a half
    /// milliseconds in a debug build, most of it the refusals themselves
    /// (each groups S's records into families). The rarest class the
    /// property requires, a record check failing with a family check,
    /// fires in 143 of `IndexCarryGenTests`'s 1,000 cases, so 110 runs miss
    /// it with chance `(1 - 0.143)^110`, about 4 x 10^-8 (design D14; 110
    /// were set when it fired in 122, and are kept: 100 would now miss it
    /// with chance 2 x 10^-7); a held key with an added key fires in 188, a
    /// held-side command in 275, a state check with a key check in 448, an
    /// ignored perturbation in 757 and several checks failing in 917 (M7b
    /// step 6b's `indexEdgesRule` redrew the census).
    /// Fourteen classes aren't required: only ignored perturbations, in
    /// 13, as every run with an ignored perturbation carries those; and
    /// thirteen that hang on a specific pair of perturbations or checks,
    /// which the walk visits instead: a type check with a file check
    /// (120), a type gone or moved with a type added (85), a failed or
    /// skipped reader emptying another perturbation (96), two rules (105),
    /// a family check with a type check (63), a scanned file with one no
    /// longer scanned (23), two fields of one key (15), two types added
    /// (15), two types of one file (12), two files no longer scanned (6),
    /// two gone families (18), the types `Box` and `Alpha` (6) and both
    /// added production keys (5).
    static let modelRuns = 110

    /// The base of `input`'s tree among `bases`.
    static func base(of input: IndexCarryCase, in bases: [IndexCarryBase]) -> IndexCarryBase? {
        bases.first { $0.tree == input.tree }
    }

    // MARK: M2, index

    /// Invariant: the index carry refuses exactly when a compared field of
    /// H or S changed, naming the first check that fails in its order, the
    /// snapshot overload agreeing, and refuses each compared change among
    /// the ignored ones naming it; what it ignores it carries whole, and
    /// carrying its carry again changes nothing and adds no warning.
    /// Why it holds: `IndexCarry`'s header ("checked in this order: both
    /// scans saw a commit; the tree is the same ...; every rule the results
    /// were collected under is this build's ...; a reader that was skipped
    /// or failed has none to compare); the records are the same, of every
    /// role, each over the same full span, in the same family and owned by
    /// the same type, every family the held family and family-type
    /// references name being a family of the rescan ..., and so are the
    /// type records with their spans; and every scanned file has the bytes
    /// the build hashed ..."; "a carried group keeps each collector's
    /// original identity, version, options, duration and state, its reason
    /// saying when the results were collected; the `swiftc` findings and
    /// the warnings describing the results come with them, ... the
    /// type-check totals read back from their roll-up rows");
    /// `recordsRefusal`'s, `typesRefusal`'s and `filesRefusal`'s docstrings
    /// ("naming the first key in order that differs", "naming the first in
    /// order", "naming the first path in order"); design §5.1's order;
    /// `HeldIndex`'s header for what a carry is held as; `carried`'s
    /// docstring (a warning "which a later carry doesn't repeat").
    /// Why it might not: the bases are one small package's records (eleven
    /// production records in three files, two of the test target), four
    /// types (three in one file, declared in an order other than their
    /// names') and six files, with hand-made blocks; each compared
    /// perturbation of S has its own record field, type or file, so no two
    /// of a set cancel; the held-side commands fail or skip H's index or
    /// periphery run, which makes ignored the rules, family references and
    /// hash that reader gave; a held-side command the pure carry can't see (a failed
    /// build, a total's row removed, unreadable rows) is walked through the
    /// store instead (`heldSideCommands`); the order is checked by the
    /// field's words and the key, family or file named, not the reason's
    /// text.
    /// Oracle: model (`CarryGen.IndexPerturbation.effects(in:among:)`, from
    /// the header's sentence and the design's order) and postconditions;
    /// planted defects (step 24c and its review): a held key's file, start
    /// column, family, owning type or owning type's file left out of the
    /// comparison, each of the nine rules left out, a skipped reader's
    /// rules compared, either end of a family reference left out, the
    /// added-key check skipped, the types checked before the records, the
    /// types added checked before the types gone or moved, the rules in
    /// reverse, a moved type read as added, H's commit or the dirty hash
    /// not compared, a file H's index has no hash for passed, the
    /// family-type references left out, the snapshot overload comparing
    /// H's git with itself, and the notice of a build asked for and
    /// skipped, the `swiftc` findings, the warnings describing H, H's
    /// type-check totals (carried as zeros) or a carried reader's failed
    /// state left out of the carry, each detected in 20 of 20 runs. Eleven
    /// order defects are pair-specific, so the walk and meta-tests
    /// calibrate them: the files checked before the types (the property 12
    /// of 20), a gone family before an added key (11 of 20), the greatest
    /// added key named (5 of 20), the greatest gone family named (3 of
    /// 20), its owning type before its family (3 of 20), a held key's span
    /// before its file (2 of 20), the types by name, not file (2 of 20), a
    /// held key's family before its span (1 of 20), the greatest added
    /// type named (1 of 20), and the files no longer scanned before the
    /// scanned ones and the greatest file no longer scanned named (0 of
    /// 20), as a set must hold both perturbations of the pair and nothing
    /// failing earlier; and a failed reader's rule compared (20 of 20),
    /// which needs the reader's failure and its rule's change in one set.
    /// The walk detects each, 1 of 1, and so does a meta-test in
    /// `IndexCarryPBT+Defects`. The review's: a build a backfill without
    /// tools skipped read as asked for (its notice given), a type moved into
    /// another file worded as moved rather than gone, and such a type left
    /// out of the types gone, each 20 of 20. The SwiftMutator review's: a
    /// carried status taken from another run (20 of 20), and the types
    /// compared by file alone, by start in place of name, with no name
    /// order, or with the last type of the least file named, each by the
    /// walk's pairs of `Shapes.swift`'s types, 1 of 1 (`typeGone` with
    /// `typeRefiled` names `Alpha`, `typeRefiled` with `typeGoneLater`
    /// names `Beta`), and by examples; and the types added compared with no
    /// file order, by the walk's pair of the types added (S's added types
    /// come after its own, not in file order).
    /// Tier: Strict (stop-ship).
    @Test(
        """
        the index carry refuses exactly when a compared field changed, naming the first check that fails, carries \
        what it ignores whole, and carrying its carry again changes nothing and adds no warning
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func refusalsFollowTheModel() async throws {
        let bases = try IndexCarryBase.all()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.modelRuns), input: CarryGen.indexCases) { input in
            PBTTrace.note(input)
            guard let base = Self.base(of: input, in: bases) else {
                Issue.record("no base for the \(input.tree) tree")
                return
            }
            input.labels(in: base).forEach(tally.fire)
            let all = base.applying(input.perturbations)
            let (held, git, report) = (all.held, all.scan.info.git, all.scan.report)
            let reason = IndexCarry.refusal(
                of: held,
                git: git,
                records: report.records,
                types: report.types,
                files: report.files
            )
            let snapshotReason = IndexCarry.refusal(of: held, onto: all.scan)
            let alone = base.alone(input).map { ($0.0, IndexCarry.refusal(of: $0.1.held, onto: $0.1.scan)) }
            let ignored = base.applying(input.ignored(in: base))
            let carry = Self.carry(of: ignored, carried: IndexCarry.carried(ignored.held, onto: ignored.scan))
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
        tally.requireFired(IndexCarryCase.required, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
