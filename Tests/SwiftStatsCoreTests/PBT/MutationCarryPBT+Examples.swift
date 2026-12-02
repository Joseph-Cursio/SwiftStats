//
//  MutationCarryPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  M2's examples for the mutation carry, each calling a shared check: a
//  named record removed beside a record added keyed before it (held keys
//  come before added ones), a moved record, a file holding mapped mutants
//  and a file now scanned (records, then files, then unparsed files), a
//  record, a file and an unparsed file each refused alone among ignored
//  perturbations, the two files whose NFC order differs from their byte
//  order (named in NFC order and spelling), a file whose one mapped mutant
//  is placed in its type, an own run asked for and skipped (carried with
//  a notice saying so), and every perturbation the
//  carry ignores at once, held-side commands with what they make ignored,
//  carried and carried again. The meta-tests feeding planted defects to
//  the checks are in `MutationCarryPBT+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension MutationCarryPBT {
    /// The clean base.
    static func cleanBase() throws -> MutationCarryBase {
        try #require(try MutationCarryBase.all().first { $0.tree == .clean })
    }

    /// The carry of `perturbed`: carried, held, refused or not, carried again.
    static func carry(of perturbed: MutationCarryBase.Perturbed) -> Carry {
        let carried = MutationCarry.carried(perturbed.held, onto: perturbed.scan)
        let reheld = MutationCarryBase.hold(carried)
        return Carry(
            perturbed: perturbed,
            reason: MutationCarry.refusal(of: perturbed.held, onto: perturbed.scan),
            carried: carried,
            reheld: reheld,
            reheldReason: reheld.flatMap { MutationCarry.refusal(of: $0, onto: perturbed.scan) },
            recarried: reheld.map { MutationCarry.carried($0, onto: perturbed.scan) }
        )
    }

    /// The pure overload's refusal of `perturbed`.
    static func refusal(of perturbed: MutationCarryBase.Perturbed) -> String? {
        MutationCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records,
            files: perturbed.scan.report.files
        )
    }

    @Test("a named record gone beside a record added keyed before it is refused naming the gone record")
    func heldBeforeAdded() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.recordAdded, .recordGone])
        let perturbed = base.applying(input.perturbations)
        let reason = Self.refusal(of: perturbed)
        let snapshotReason = MutationCarry.refusal(of: perturbed.held, onto: perturbed.scan)

        #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        #expect(reason == "`\(MutationCarryTarget.neverCalled.key)` names no record now")
        #expect(CarryGen.mutationAddedKey < MutationCarryTarget.neverCalled.key)
    }

    @Test("""
        a moved record, a file holding mapped mutants and a file now scanned are refused naming the record, and \
        without it the file holding mapped mutants
        """)
    func recordsThenFiles() throws {
        let base = try Self.cleanBase()
        let three = MutationCarryCase(tree: .clean, perturbations: [.unparsedScanned, .fileChanged, .recordMoved])
        let two = MutationCarryCase(tree: .clean, perturbations: [.unparsedScanned, .fileChanged])
        let reasons = [three, two].map { input in
            let perturbed = base.applying(input.perturbations)
            return (input, Self.refusal(of: perturbed), MutationCarry.refusal(of: perturbed.held, onto: perturbed.scan))
        }

        for (input, reason, snapshotReason) in reasons {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        #expect(reasons.map(\.1) == [
            "`\(MutationCarryTarget.anyLarge.key)` spans other lines now",
            "`\(CarryGen.secretsFile)` holds other bytes now"
        ])
    }

    @Test("""
        a record grown at its start, a file unscanned and a file not parsed now scanned, each applied alone with an \
        ignored perturbation, are refused naming that record or file
        """)
    func eachRefusedAlone() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(
            tree: .clean,
            perturbations: [.recordGrown, .columnsMoved, .fileUnscanned, .latinScanned]
        )
        let alone = base.alone(input).map { sub, state in
            (sub, MutationCarry.refusal(of: state.held, onto: state.scan))
        }

        #expect(Self.checkAlone(alone, base: base))
        #expect(alone.map(\.1) == [
            "`\(MutationCarryTarget.bomSecond.key)` spans other lines now",
            "`\(CarryGen.bomFile)` isn't scanned now",
            "`\(MutationCarryBase.latin1)` is scanned now, but its mutants weren't mapped"
        ])
    }

    @Test("""
        `Café.swift` and `Caff.swift` holding other bytes are refused naming `Caff.swift`, first in NFC though not by \
        the decomposed bytes, and `Café.swift` alone is named in NFC
        """)
    func nfcOrder() throws {
        let base = try Self.cleanBase()
        let both = MutationCarryCase(tree: .clean, perturbations: [.cafeChanged, .caffChanged])
        let cafe = MutationCarryCase(tree: .clean, perturbations: [.cafeChanged])
        let reasons = [both, cafe].map { input in
            let perturbed = base.applying(input.perturbations)
            return (input, Self.refusal(of: perturbed), MutationCarry.refusal(of: perturbed.held, onto: perturbed.scan))
        }

        for (input, reason, snapshotReason) in reasons {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        #expect(Array(MutationCarryBase.decomposed.utf8).lexicographicallyPrecedes(MutationCarryBase.caff.utf8))
        #expect(reasons.map { $0.1.map { Array($0.utf8) } } == [
            Array("`\(MutationCarryBase.caff)` holds other bytes now".utf8),
            Array("`\(MutationCarryBase.precomposed)` holds other bytes now".utf8)
        ])
    }

    @Test("a file whose one mapped mutant is placed in its type, holding other bytes, is refused naming the file")
    func typedFileRefused() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.typedFileChanged, .unlinkedFileChanged])
        let perturbed = base.applying(input.perturbations)
        let reason = Self.refusal(of: perturbed)
        let snapshotReason = MutationCarry.refusal(of: perturbed.held, onto: perturbed.scan)
        let places = base.held.results.report.mutants.filter { $0.path == MutationCarryBase.typed }.map(\.place)

        #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        #expect(reason == "`\(MutationCarryBase.typed)` holds other bytes now")
        #expect(places == [.type])
    }

    @Test("""
        a rescan whose own run was asked for and skipped carries H's results with one notice saying the run was \
        skipped, and carrying the carry again adds none
        """)
    func skippedRunCarries() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunSkipped, .otherOptionChanged]))
        let notices = carry.carried.report.warnings.filter { $0.message.contains(MutationCarry.ownRunLead) }
        let skipped = "was skipped (\(MutationCarryBase.skippedRun.reason ?? ""))"
        let kept = "so it keeps the results collected \(base.held.results.collectedAt)"

        #expect(Self.checkCarry(carry))
        #expect(notices.map(\.message) == ["\(MutationAdapter.name): \(MutationCarry.ownRunLead)\(skipped), \(kept)"])
    }

    @Test("""
        a rescan whose own run a plain scan didn't ask for, or a backfill without tools skipped, carries H's results \
        with no notice of its run
        """)
    func unaskedRunCarries() throws {
        let base = try Self.cleanBase()
        let plain = base.scan.info.collectors.first { $0.name == MutationAdapter.name }
        #expect(plain?.state == .skipped && plain?.reason == MutationAdapter.notRequestedReason)
        let backfill = base.applying([.ownRunBackfill]).scan.info.collectors.first { $0.name == MutationAdapter.name }
        #expect(backfill?.state == .skipped && backfill?.reason == SnapshotWorkspace.backfillToolSkipReason)
        for perturbations: [CarryGen.MutationPerturbation] in [[.columnsMoved], [.ownRunBackfill, .columnsMoved]] {
            let carry = Self.carry(of: base.applying(perturbations))
            let notices = carry.carried.report.warnings.filter { $0.message.contains(MutationCarry.ownRunLead) }

            #expect(Self.checkCarry(carry))
            #expect(notices.isEmpty, "\(perturbations)")
        }
    }

    @Test("""
        every perturbation the mutation carry ignores, with the S-side ones the held-side commands make ignored, at \
        once, carries H's results as its rows hold them with one notice of the failed run (which a skip doesn't \
        overrule), and carrying the carry again changes nothing
        """)
    func ignoredCarry() throws {
        let base = try Self.cleanBase()
        let ignored = CarryGen.MutationPerturbation.allCases.filter { $0.effects(in: base, among: [$0]).isEmpty }
        let emptied: [CarryGen.MutationPerturbation] = [.recordMoved, .fileChanged, .unparsedScanned]
        let input = MutationCarryCase(tree: .clean, perturbations: ignored + emptied)
        let perturbed = base.applying(input.perturbations)
        let carry = Self.carry(of: perturbed)
        let notices = carry.carried.report.warnings.filter { $0.message.contains(MutationCarry.ownRunLead) }

        #expect(Self.checkCarry(carry))
        #expect(input.ignored(in: base) == input.perturbations)
        #expect(ignored.count == MutationCarryGenTests.ignoredAlone)
        #expect(notices.count == 1 && notices.allSatisfy { $0.message.contains(MutationCarry.ownRunLead + "failed") })
        #expect(carry.carried.report.mutation?.records.contains { $0.key == MutationCarryTarget.anyLarge.key } == false)
    }
}
