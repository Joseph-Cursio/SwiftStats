//
//  IndexCarryPBT+Walks.swift
//  SwiftStatsCoreTests
//
//  M2's walks for the index carry (design §5.1, D14): the base and every
//  single perturbation of the catalogue on both trees, and every ordered
//  pair on the clean tree, through the property's checks (the carry
//  checked on each list the carry ignores whole: the ignored perturbations
//  of any list are such a list, as held-side commands, the only ones that
//  make another ignored, are ignored themselves), among them the pairs
//  where a failed or skipped reader makes ignored what the other
//  perturbation does;
//  and each held-side command on the store, where a rescan's save reads H
//  back: the build failed (H holds nothing, so nothing carries), the index
//  failed with its rows gone (carried as the rows now hold them, its rules,
//  family references and hashes not compared, which the model's
//  `indexFailed` says), a row unreadable or a type-check total removed
//  (the damage reported, never a carry with a zero for the missing
//  total), or nothing done (carried whole). The intact and index-failed
//  commands also check that the store reads back the H the model perturbs
//  (`IndexCarryBase.hold`, the pure `indexFailed`), and that a carry is
//  held as `hold` says.
//

@testable import SwiftStatsCore
import Testing

extension IndexCarryPBT {
    /// What the store gave for a held-side command.
    struct HeldOutcome {
        /// H read back after the command.
        let read: Result<HeldIndex?, any Error>
        /// S's save after it.
        let saving: Result<(snapshot: ScannedSnapshot, id: Int64), any Error>
        /// The results S's saved snapshot holds, read back; nil when it
        /// wasn't saved or holds none.
        let reread: HeldIndex?
        /// The pure refusal of H as read back onto S; nil when nothing was
        /// read or it carries.
        let direct: String?
    }

    /// The first perturbation of each walked list: none (the base alone),
    /// then each of the catalogue's.
    static let walkStarts: [CarryGen.IndexPerturbation?] = [nil] + CarryGen.IndexPerturbation.allCases

    /// The H `command` should leave in the store for `base`, as the model
    /// edits it; nil when the store should hold none or can't read it.
    static func expectedHeld(after command: CarryGen.IndexHeldCommand, base: IndexCarryBase) -> HeldIndex? {
        switch command {
        case .intact:
            return base.held

        case .indexFailed:
            return base.applying([.indexFailed]).held

        case .collectorFailed, .readFailed, .totalRemoved:
            return nil
        }
    }

    /// Whether `outcome`, what the store gave for `command` on `base`'s
    /// held snapshot, keeps the held-side postconditions; records an issue
    /// for each breach.
    static func checkHeldCommand(
        _ command: CarryGen.IndexHeldCommand,
        base: IndexCarryBase,
        outcome: HeldOutcome
    ) -> Bool {
        let read = try? outcome.read.get()
        let saved = try? outcome.saving.get()
        let expected = expectedHeld(after: command, base: base)
        var breaches: [String] = []
        if let carried = saved?.snapshot.report, carried.build != nil,
           carried.build != expected?.buildReport || IndexCarryBase.totals(of: carried) != expected?.typeCheckTotals {
            breaches.append("carried build results or totals other than H's after \(command)")
        }
        switch command {
        case .intact, .indexFailed:
            breaches += carriedBreaches(expected: expected, read: read, outcome: outcome)

        case .collectorFailed:
            if read != nil || saved?.snapshot != base.scan {
                breaches.append("read results back, or saved S otherwise than it scanned, though H holds none")
            }

        case .readFailed, .totalRemoved:
            guard case .damagedIndex = failure(of: outcome.saving) as? StoreError,
                  failure(of: outcome.read) != nil else {
                let given = String(describing: failure(of: outcome.saving))
                breaches.append("read H, or saved S otherwise than failing on damaged results: \(given)")
                break
            }
        }
        return CarryLaws.report(breaches, subject: "the store after \(command)")
    }

    /// How a command that leaves H readable breaks its postconditions: H
    /// read back other than `expected`, the model's; S not carrying it
    /// whole; or the carry held back other than `hold` says.
    static func carriedBreaches(expected: HeldIndex?, read: HeldIndex?, outcome: HeldOutcome) -> [String] {
        var breaches: [String] = []
        if let expected, read.map({ IndexCarryBase.same($0, expected) }) != true {
            breaches.append("read back other than the model's H")
        }
        let saved = try? outcome.saving.get()
        guard outcome.direct == nil, let saved, let expected,
              saved.snapshot.report.index == expected.index, saved.snapshot.report.deadCode == expected.deadCode else {
            return breaches + ["didn't carry what the store holds whole: \(String(describing: outcome.direct))"]
        }
        if let held = IndexCarryBase.hold(saved.snapshot, collectedAt: expected.collectedAt),
           let reread = outcome.reread, IndexCarryBase.same(held, reread) {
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

    /// The walk of design D14 for M2's index catalogue: reflexivity on the
    /// base, then soundness, monotonicity, order and the fixed point on
    /// every single perturbation on both trees and every ordered pair on
    /// the clean tree. A pair applied in reverse gives the same H and S
    /// (`IndexCarryBase+Apply`'s header), which the walk checks, so it asks
    /// for the refusal of each pair in one order: the refusal, a pure
    /// function of H and S, can't tell the orders apart, and asking twice
    /// would double the walk's cost (most of it the refusals, each grouping
    /// S's records into families). The tree changes only what
    /// `treeFlipped` and `otherChanges` do, which the singles on the dirty
    /// tree reach, and the property draws pairs on both; the snapshot
    /// overload's agreement the property checks on every run. Planted
    /// defects (step 24c and its review): each the property was calibrated
    /// against but the snapshot overload's (which only the property asks),
    /// the pair-specific order defects among them, detected
    /// (deterministic, 1 of 1).
    @Test(
        "the base carries, and every single perturbation and ordered pair of them keeps the index carry's model",
        arguments: walkStarts
    )
    func walkSinglesAndPairs(first: CarryGen.IndexPerturbation?) throws {
        let bases = try IndexCarryBase.all()
        let catalogue = CarryGen.IndexPerturbation.allCases
        let start = first.flatMap(catalogue.firstIndex(of:))
        for base in bases {
            for indices in CarryGen.walk(count: catalogue.count, first: start)
            where indices.count < 2 || (base.tree == .clean && indices[0] < indices[1]) {
                let input = IndexCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                let all = base.applying(input.perturbations)
                let scan = all.scan
                let reversed = base.applying(input.perturbations.reversed())
                let isSame = IndexCarryBase.same(reversed.held, all.held) && reversed.scan == scan
                #expect(isSame, "\(input.testDescription) gives other H or S applied in reverse")
                let reason = IndexCarry.refusal(
                    of: all.held,
                    git: scan.info.git,
                    records: scan.report.records,
                    types: scan.report.types,
                    files: scan.report.files
                )
                var kept = CarryLaws.report(
                    CarryLaws.breaches(reason: reason, effects: input.effects(in: base)),
                    subject: "the refusal of \(input.testDescription)"
                )
                if input.ignored(in: base).count == input.perturbations.count {
                    let carried = IndexCarry.carried(all.held, onto: scan)
                    let reheld = IndexCarryBase.hold(carried, collectedAt: all.held.collectedAt)
                    kept = Self.checkCarry(Carry(
                        perturbed: all,
                        reason: reason,
                        carried: carried,
                        reheld: reheld,
                        reheldReason: reheld.flatMap { IndexCarry.refusal(of: $0, onto: scan) },
                        recarried: reheld.map { IndexCarry.carried($0, onto: scan) }
                    )) && kept
                }
                #expect(kept, "\(input.testDescription)")
            }
        }
    }

    /// The held-side commands of design §5.1 on the store, which the pure
    /// carry can't see, and the index failed with its rows gone, which the
    /// model edits H with. Planted defects (step 24c): a missing type-check
    /// total read back as if it were there (so carried as a zero),
    /// `holdsIndex` ignoring the build's state (a failed build's results
    /// read back), every warning read back with the results, H's totals
    /// carried as zeros and a carried reader's failed state left out, each
    /// detected (deterministic, 1 of 1).
    @Test(
        """
        a held-side command on the store ends in the damage reported, nothing carried, or exactly what the rows \
        hold carried, never a zero for a missing total, and the store reads back the H the model perturbs
        """,
        arguments: CarryGen.IndexHeldCommand.allCases
    )
    func heldSideCommands(_ command: CarryGen.IndexHeldCommand) throws {
        let base = try #require(try IndexCarryBase.all().first { $0.tree == .clean })
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let saved = try workspace.save(base.heldSnapshot, drop: [])
        if let statement = command.statement(id: saved.id) {
            try SnapshotHarness.sqlite(workspace.store.url, statement)
        }
        let read = Result { try workspace.store.heldIndex(id: saved.id) }
        let saving = Result { try workspace.save(base.scan, drop: []) }
        let reread = (try? saving.get()).flatMap { try? workspace.store.heldIndex(id: $0.id) }
        let direct = (try? read.get()).flatMap { IndexCarry.refusal(of: $0, onto: base.scan) }

        #expect(Self.checkHeldCommand(
            command,
            base: base,
            outcome: HeldOutcome(read: read, saving: saving, reread: reread, direct: direct)
        ))
    }
}
