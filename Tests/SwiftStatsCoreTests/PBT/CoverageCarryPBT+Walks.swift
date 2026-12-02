//
//  CoverageCarryPBT+Walks.swift
//  SwiftStatsCoreTests
//
//  M2's walks for the coverage carry (design §5.1, D14): the base, every
//  single perturbation of the catalogue and every ordered pair, on both
//  trees, through the property's checks (the carry of a list's ignored
//  perturbations checked once per distinct list, as pairs share them),
//  among them the four pairs where H holds no coverage of a record S
//  edits; and each held-side command on the store, where a rescan's save
//  reads H back: the collector failed (H holds nothing, so nothing
//  carries), a coverage row removed (refused, naming the record), line
//  data unreadable (the damage reported), or nothing done (carried
//  whole). No command ends in a carry with a record
//  missing. The intact and row-removed commands also check that the store
//  reads back the H the model perturbs (`CoverageCarryBase.hold`, the
//  pure `heldRowRemoved`), and that a carry is held as `hold` says.
//

@testable import SwiftStatsCore
import Testing

extension CoverageCarryPBT {
    /// What the store gave for a held-side command.
    struct HeldOutcome {
        /// H read back after the command.
        let read: Result<HeldCoverage?, any Error>
        /// S's save after it.
        let saving: Result<(snapshot: ScannedSnapshot, id: Int64), any Error>
        /// The coverage S's saved snapshot holds, read back; nil when it
        /// wasn't saved or holds none.
        let reread: HeldCoverage?
        /// The pure refusal of H as read back onto S; nil when nothing was
        /// read.
        let direct: String?
    }

    /// The first perturbation of each walked list: none (the base alone),
    /// then each of the catalogue's.
    static let walkStarts: [CarryGen.CoveragePerturbation?] = [nil] + CarryGen.CoveragePerturbation.allCases

    /// Whether `outcome`, what the store gave for `command` on `base`'s
    /// held snapshot, keeps the held-side postconditions; records an issue
    /// for each breach.
    static func checkHeldCommand(
        _ command: CarryGen.CoverageHeldCommand,
        base: CoverageCarryBase,
        outcome: HeldOutcome
    ) -> Bool {
        let read = try? outcome.read.get()
        let saved = try? outcome.saving.get()
        let failure = failure(of: outcome.saving) as? StoreError
        var breaches: [String] = []
        if let coverage = saved?.snapshot.report.coverage, command != .intact || coverage != base.held.coverage.report {
            breaches.append("carried coverage of \(coverage.records.count) records after \(command)")
        }
        switch command {
        case .intact:
            breaches += intactBreaches(base: base, read: read, outcome: outcome)

        case .collectorFailed:
            if read != nil || saved?.snapshot != base.scan {
                breaches.append("read coverage back, or saved S otherwise than it scanned, though H's run failed")
            }

        case .rowRemoved:
            let removed = base.applying([.heldRowRemoved]).held
            if read.map({ CoverageCarryBase.same($0, removed) }) != true {
                breaches.append("read back other than H without the setter's row")
            }
            let setter = base.key(of: .setter)
            let effect = CarryEffect(rank: CarryGen.addedKeyCheck, key: setter, words: CarryGen.uncovered)
            let refused = outcome.direct.map(CarrySamples.refused)
            if outcome.direct.map(effect.isNamed(by:)) != true || refused == nil || failure != refused {
                breaches.append("refused \(String(describing: failure)), not naming the setter's key")
            }

        case .readFailed:
            guard case .damagedCoverage = failure, Self.failure(of: outcome.read) != nil else {
                let given = String(describing: failure)
                breaches.append("read H, or saved S otherwise than failing on damaged coverage: \(given)")
                break
            }
        }
        return CarryLaws.report(breaches, subject: "the store after \(command)")
    }

    /// How the intact command's outcome breaks its postconditions: H read
    /// back other than the model's, S not carrying H's coverage, or the
    /// carry held back other than `hold` says.
    static func intactBreaches(base: CoverageCarryBase, read: HeldCoverage?, outcome: HeldOutcome) -> [String] {
        var breaches: [String] = []
        if read.map({ CoverageCarryBase.same($0, base.held) }) != true {
            breaches.append("read back other than the model's H")
        }
        guard let saved = try? outcome.saving.get(), saved.snapshot.report.coverage == base.held.coverage.report else {
            return breaches + ["didn't carry H's coverage whole"]
        }
        let held = CoverageCarryBase.hold(saved.snapshot, collectedAt: base.held.coverage.collectedAt)
        if let held, let reread = outcome.reread, CoverageCarryBase.same(held, reread) {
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

    /// The walk of design D14 for M2's coverage catalogue: reflexivity on
    /// the base, then soundness, monotonicity, order and the fixed point on
    /// every single perturbation and ordered pair, on both trees. Planted
    /// defects (step 24a and its review): each of the sixteen the property
    /// was calibrated against, the links rule before the map rule and the
    /// greatest added key among them, detected (deterministic, 1 of 1).
    @Test(
        "the base carries, and every single perturbation and ordered pair of them keeps the coverage carry's model",
        arguments: walkStarts
    )
    func walkSinglesAndPairs(first: CarryGen.CoveragePerturbation?) throws {
        let bases = try CoverageCarryBase.all()
        let catalogue = CarryGen.CoveragePerturbation.allCases
        let start = first.flatMap(catalogue.firstIndex(of:))
        for base in bases {
            var carries: [[CarryGen.CoveragePerturbation]: Bool] = [:]
            for indices in CarryGen.walk(count: catalogue.count, first: start) {
                let input = CoverageCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                let all = base.applying(input.perturbations)
                let git = all.scan.info.git
                let reason = CoverageCarry.refusal(of: all.held, git: git, records: all.scan.report.records)
                let refusalKept = Self.checkRefusal(
                    input,
                    base: base,
                    reason: reason,
                    snapshotReason: CoverageCarry.refusal(of: all.held, onto: all.scan)
                )
                let unperturbed = input.ignored(in: base)
                if carries[unperturbed] == nil {
                    let ignored = base.applying(unperturbed)
                    let carried = CoverageCarry.carried(ignored.held, onto: ignored.scan)
                    let reheld = CoverageCarryBase.hold(carried, collectedAt: ignored.held.coverage.collectedAt)
                    carries[unperturbed] = Self.checkCarry(Carry(
                        perturbed: ignored,
                        reason: CoverageCarry.refusal(of: ignored.held, onto: ignored.scan),
                        carried: carried,
                        reheld: reheld,
                        reheldReason: reheld.flatMap { CoverageCarry.refusal(of: $0, onto: ignored.scan) },
                        recarried: reheld.map { CoverageCarry.carried($0, onto: ignored.scan) }
                    ))
                }
                #expect(refusalKept && carries[unperturbed] == true, "\(input.testDescription)")
            }
        }
    }

    /// The held-side commands of design §5.1 on the store, which the pure
    /// carry can't see. Planted defects (step 24a): damaged line data read
    /// as empty, a failed collector's coverage read back, `holdsCoverage`
    /// ignoring the run's state, the added-key check skipped, test records
    /// compared and a record dropped from the carried coverage, each
    /// detected (deterministic, 1 of 1).
    @Test(
        """
        a held-side command on the store ends in a refusal naming the record, the damage reported or nothing \
        carried, never a carry with a record missing, and the store reads back the H the model perturbs
        """,
        arguments: CarryGen.CoverageHeldCommand.allCases
    )
    func heldSideCommands(_ command: CarryGen.CoverageHeldCommand) throws {
        let base = try #require(try CoverageCarryBase.all().first { $0.tree == .clean })
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let saved = try workspace.save(base.heldSnapshot, drop: [])
        if let statement = command.statement(id: saved.id, setterKey: base.key(of: .setter)) {
            try SnapshotHarness.sqlite(workspace.store.url, statement)
        }
        let read = Result { try workspace.store.heldCoverage(id: saved.id) }
        let saving = Result { try workspace.save(base.scan, drop: []) }
        let reread = (try? saving.get()).flatMap { try? workspace.store.heldCoverage(id: $0.id) }
        let direct = (try? read.get()).flatMap { CoverageCarry.refusal(of: $0, onto: base.scan) }

        #expect(Self.checkHeldCommand(
            command,
            base: base,
            outcome: HeldOutcome(read: read, saving: saving, reread: reread, direct: direct)
        ))
    }
}
