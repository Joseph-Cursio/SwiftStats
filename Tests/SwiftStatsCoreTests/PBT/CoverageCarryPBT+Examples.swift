//
//  CoverageCarryPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  M2's examples for the coverage carry, each calling a shared check: a
//  held record removed beside a record added keyed before it (held keys
//  come before added ones), the links rule, the map rule and a moved
//  record (the map rule comes first), a record grown at its start and a
//  record gone each refused alone among ignored perturbations, a record H
//  holds no coverage of gone from S (carried), and every perturbation the
//  carry ignores at once, carried and carried again. The meta-tests
//  feeding planted defects to the checks are in `CoverageCarryPBT+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension CoverageCarryPBT {
    /// The clean base.
    static func cleanBase() throws -> CoverageCarryBase {
        try #require(try CoverageCarryBase.all().first { $0.tree == .clean })
    }

    /// The carry of `perturbed`: carried, held, refused or not, carried again.
    static func carry(of perturbed: CoverageCarryBase.Perturbed) -> Carry {
        let carried = CoverageCarry.carried(perturbed.held, onto: perturbed.scan)
        let reheld = CoverageCarryBase.hold(carried, collectedAt: perturbed.held.coverage.collectedAt)
        return Carry(
            perturbed: perturbed,
            reason: CoverageCarry.refusal(of: perturbed.held, onto: perturbed.scan),
            carried: carried,
            reheld: reheld,
            reheldReason: reheld.flatMap { CoverageCarry.refusal(of: $0, onto: perturbed.scan) },
            recarried: reheld.map { CoverageCarry.carried($0, onto: perturbed.scan) }
        )
    }

    @Test("a held record gone beside a record added keyed before it is refused naming the gone record")
    func heldBeforeAdded() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.recordAdded, .recordGone])
        let perturbed = base.applying(input.perturbations)
        let reason = CoverageCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records
        )
        let snapshotReason = CoverageCarry.refusal(of: perturbed.held, onto: perturbed.scan)

        #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        #expect(reason == "`\(base.key(of: .helper))` names no record now")
        #expect(CarryGen.addedKey < base.key(of: .helper))
    }

    @Test("a moved record, the links rule and the map rule changed are refused naming the map rule")
    func mapRuleFirst() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.recordMoved, .linksRuleChanged, .mapRuleChanged])
        let perturbed = base.applying(input.perturbations)
        let reason = CoverageCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records
        )
        let snapshotReason = CoverageCarry.refusal(of: perturbed.held, onto: perturbed.scan)

        #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        #expect(reason == "it was mapped by another rule")
    }

    @Test("""
        every perturbation the coverage carry ignores, at once, carries H's coverage whole with one notice of the \
        failed run, and carrying the carry again changes nothing
        """)
    func ignoredCarry() throws {
        let base = try Self.cleanBase()
        let ignored = CarryGen.CoveragePerturbation.allCases.filter { $0.effects(in: base, among: [$0]).isEmpty }
        let carry = Self.carry(of: base.applying(ignored))
        let notices = carry.carried.report.warnings.filter { $0.message.contains(CoverageCarry.ownRunLead) }

        #expect(Self.checkCarry(carry))
        #expect(ignored.count == 10)
        #expect(notices.count == 1)
        #expect(carry.carried.report.findings.contains(CoverageCarryBase.finding))
    }

    @Test("""
        a record grown at its start and a record gone, each applied alone with the ignored perturbations, are refused \
        naming that record
        """)
    func eachRefusedAlone() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(
            tree: .clean,
            perturbations: [.recordGrown, .columnsMoved, .familyChanged, .recordGone]
        )
        let alone = base.alone(input).map { sub, state in
            (sub, CoverageCarry.refusal(of: state.held, onto: state.scan))
        }

        #expect(Self.checkAlone(alone, base: base))
        #expect(alone.map(\.1) == [
            "`\(base.key(of: .getter))` spans other lines now",
            "`\(base.key(of: .helper))` names no record now"
        ])
    }

    @Test("""
        a record H holds no coverage of, gone from S, carries: H's records are still exactly S's production records
        """)
    func unheldRecordGoneCarries() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.helperRowRemoved, .recordGone, .typeMoved])
        let perturbed = base.applying(input.perturbations)
        let reason = CoverageCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records
        )
        let snapshotReason = CoverageCarry.refusal(of: perturbed.held, onto: perturbed.scan)

        #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        #expect(Self.checkCarry(Self.carry(of: perturbed)))
        #expect(input.ignored(in: base) == input.perturbations)
    }
}
