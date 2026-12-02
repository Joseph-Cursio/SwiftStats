//
//  MutationCarryPBT+Walks.swift
//  SwiftStatsCoreTests
//
//  M2's walks for the mutation carry (design §5.1, D14): the base and
//  every single perturbation of the catalogue on both trees, and every
//  ordered pair on the clean tree, through the property's checks (the carry checked on each list
//  the carry ignores whole: the ignored perturbations of any list are
//  such a list, as held-side commands, the only ones that make another
//  ignored, are ignored themselves), among them the pairs where H holds
//  no mutant in what S edits; and each
//  held-side command on the store, where a rescan's save reads H back:
//  the run failed or the scan row gone (H holds nothing, so nothing
//  carries), a mutant row unreadable (the damage reported), the mutant
//  rows of a record removed (carried as the rows now hold them, which the
//  carry can't tell from results that never named the record), or nothing
//  done (carried whole). The intact and rows-removed commands also check
//  that the store reads back the H the model perturbs
//  (`MutationCarryBase.hold`, the pure `largeRowsRemoved`), and that a
//  carry is held as `hold` says.
//

@testable import SwiftStatsCore
import Testing

extension MutationCarryPBT {
    /// What the store gave for a held-side command.
    struct HeldOutcome {
        /// H read back after the command.
        let read: Result<HeldMutation?, any Error>
        /// S's save after it.
        let saving: Result<(snapshot: ScannedSnapshot, id: Int64), any Error>
        /// The results S's saved snapshot holds, read back; nil when it
        /// wasn't saved or holds none.
        let reread: HeldMutation?
        /// The pure refusal of H as read back onto S; nil when nothing was
        /// read or it carries.
        let direct: String?
    }

    /// The first perturbation of each walked list: none (the base alone),
    /// then each of the catalogue's.
    static let walkStarts: [CarryGen.MutationPerturbation?] = [nil] + CarryGen.MutationPerturbation.allCases

    /// The H `command` should leave in the store for `base`, as the model
    /// edits it; nil when the store should hold none or can't read it.
    static func expectedHeld(after command: CarryGen.MutationHeldCommand, base: MutationCarryBase) -> HeldMutation? {
        switch command {
        case .intact:
            return base.held

        case .rowsRemoved:
            return base.applying([.largeRowsRemoved]).held

        case .collectorFailed, .readFailed, .scanRemoved:
            return nil
        }
    }

    /// Whether `outcome`, what the store gave for `command` on `base`'s
    /// held snapshot, keeps the held-side postconditions; records an issue
    /// for each breach.
    static func checkHeldCommand(
        _ command: CarryGen.MutationHeldCommand,
        base: MutationCarryBase,
        outcome: HeldOutcome
    ) -> Bool {
        let read = try? outcome.read.get()
        let saved = try? outcome.saving.get()
        let failure = failure(of: outcome.saving) as? StoreError
        let expected = expectedHeld(after: command, base: base)
        var breaches: [String] = []
        if let results = saved?.snapshot.report.mutation, results != expected?.results.report {
            breaches.append("carried results of \(results.mutants.count) mutants after \(command)")
        }
        switch command {
        case .intact, .rowsRemoved:
            breaches += carriedBreaches(expected: expected, read: read, outcome: outcome)

        case .collectorFailed, .scanRemoved:
            if read != nil || saved?.snapshot != base.scan {
                breaches.append("read results back, or saved S otherwise than it scanned, though H holds none")
            }

        case .readFailed:
            guard case .damagedMutation = failure, Self.failure(of: outcome.read) != nil else {
                let given = String(describing: failure)
                breaches.append("read H, or saved S otherwise than failing on damaged results: \(given)")
                break
            }
        }
        return CarryLaws.report(breaches, subject: "the store after \(command)")
    }

    /// How a command that leaves H readable breaks its postconditions: H
    /// read back other than `expected`, the model's; S not carrying it
    /// whole; or the carry held back other than `hold` says.
    static func carriedBreaches(expected: HeldMutation?, read: HeldMutation?, outcome: HeldOutcome) -> [String] {
        var breaches: [String] = []
        if let expected, read.map({ MutationCarryBase.same($0, expected) }) != true {
            breaches.append("read back other than the model's H")
        }
        let saved = try? outcome.saving.get()
        guard outcome.direct == nil, let saved, saved.snapshot.report.mutation == expected?.results.report else {
            return breaches + ["didn't carry what the store holds whole: \(String(describing: outcome.direct))"]
        }
        if let held = MutationCarryBase.hold(saved.snapshot), let reread = outcome.reread,
           MutationCarryBase.same(held, reread) {
            return breaches
        }
        return breaches + ["held its carry other than the model holds it"]
    }

    /// `result`'s failure, or nil when it succeeded.
    static func failure<Success>(of result: Result<Success, any Error>) -> (any Error)? {
        guard case .failure(let failure) = result else {
            return nil
        }
        return failure
    }

    /// The walk of design D14 for M2's mutation catalogue: reflexivity on
    /// the base, then soundness, monotonicity, order and the fixed point on
    /// every single perturbation on both trees and every ordered pair on
    /// the clean tree. The tree changes only what `treeFlipped` and
    /// `otherChanges` do, which the singles on the dirty tree reach, and
    /// the property draws pairs on both; a pair on the dirty tree as well
    /// would double the walk's cost, as would asking the snapshot overload,
    /// whose agreement the property checks on every run. Planted
    /// defects (step 24b): each the property was calibrated against but
    /// the snapshot overload's (which only the property asks), the three
    /// pair-specific order defects among them, detected (deterministic, 1
    /// of 1).
    @Test(
        "the base carries, and every single perturbation and ordered pair of them keeps the mutation carry's model",
        arguments: walkStarts
    )
    func walkSinglesAndPairs(first: CarryGen.MutationPerturbation?) throws {
        let bases = try MutationCarryBase.all()
        let catalogue = CarryGen.MutationPerturbation.allCases
        let start = first.flatMap(catalogue.firstIndex(of:))
        for base in bases {
            for indices in CarryGen.walk(count: catalogue.count, first: start)
            where base.tree == .clean || indices.count < 2 {
                let input = MutationCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                let all = base.applying(input.perturbations)
                let scan = all.scan
                let reason = MutationCarry.refusal(
                    of: all.held,
                    git: scan.info.git,
                    records: scan.report.records,
                    files: scan.report.files
                )
                var kept = CarryLaws.report(
                    CarryLaws.breaches(reason: reason, effects: input.effects(in: base)),
                    subject: "the refusal of \(input.testDescription)"
                )
                if input.ignored(in: base).count == input.perturbations.count {
                    let carried = MutationCarry.carried(all.held, onto: scan)
                    let reheld = MutationCarryBase.hold(carried)
                    kept = Self.checkCarry(Carry(
                        perturbed: all,
                        reason: reason,
                        carried: carried,
                        reheld: reheld,
                        reheldReason: reheld.flatMap { MutationCarry.refusal(of: $0, onto: scan) },
                        recarried: reheld.map { MutationCarry.carried($0, onto: scan) }
                    )) && kept
                }
                #expect(kept, "\(input.testDescription)")
            }
        }
    }

    /// The held-side commands of design §5.1 on the store, which the pure
    /// carry can't see, and the removal of a record's mutant rows, which
    /// the model edits H with. Planted defects (step 24b): damaged rows
    /// read as no results, `holdsMutation` ignoring the run's state (a
    /// failed run's results read back), every warning read back with the
    /// results, test records compared and a mutant dropped from the carry,
    /// each detected (deterministic, 1 of 1).
    @Test(
        """
        a held-side command on the store ends in the damage reported, nothing carried, or exactly what the rows \
        hold carried, and the store reads back the H the model perturbs
        """,
        arguments: CarryGen.MutationHeldCommand.allCases
    )
    func heldSideCommands(_ command: CarryGen.MutationHeldCommand) throws {
        let base = try #require(try MutationCarryBase.all().first { $0.tree == .clean })
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let saved = try workspace.save(base.heldSnapshot, drop: [])
        if let statement = command.statement(id: saved.id) {
            try SnapshotHarness.sqlite(workspace.store.url, statement)
        }
        let read = Result { try workspace.store.heldMutation(id: saved.id) }
        let saving = Result { try workspace.save(base.scan, drop: []) }
        let reread = (try? saving.get()).flatMap { try? workspace.store.heldMutation(id: $0.id) }
        let direct = (try? read.get()).flatMap { MutationCarry.refusal(of: $0, onto: base.scan) }

        #expect(Self.checkHeldCommand(
            command,
            base: base,
            outcome: HeldOutcome(read: read, saving: saving, reread: reread, direct: direct)
        ))
    }
}
