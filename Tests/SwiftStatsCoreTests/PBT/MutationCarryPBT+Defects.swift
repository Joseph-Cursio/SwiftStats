//
//  MutationCarryPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M2's mutation carry checks (design D15), each
//  written as a function of the subject's own refusals and carries: the
//  added-key check skipped; the greatest added key named; a record's last
//  line left out of the comparison; the files checked in byte order, not
//  NFC; the files check leaving out mutants placed in a type; the unparsed
//  files checked before the files holding mapped mutants; a record no
//  mutant names compared; a mutant left unmapped for another reason (its
//  file changed) refusing as an unparsed one does; a mutant dropped from
//  the carried results; the
//  notice of an own run asked for and skipped left out; a notice of an own
//  run a backfill without tools skipped; a notice repeated
//  by a second carry; and a held-side failure carried.
//

@testable import SwiftStatsCore
import Testing

extension MutationCarryPBT {
    @Test("M2's mutation refusal check detects a planted defect: the added-key check skipped")
    func refusalCheckDetectsSkippedAddition() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.recordAdded, .columnsMoved, .unnamedMoved])
        let real = Self.refusal(of: base.applying(input.perturbations))
        let planted = real?.hasSuffix(CarryGen.unresulted) == true ? nil : real

        PlantedDefect.expectDetected("the added-key check skipped", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation refusal check detects a planted defect: the greatest added key named")
    func refusalCheckDetectsGreatestAddition() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.lateRecordAdded, .recordAdded, .columnsMoved])
        let real = Self.refusal(of: base.applying(input.perturbations))
        let planted = real.map { _ in "`\(CarryGen.mutationLateKey)` has no mutation results" }

        PlantedDefect.expectDetected("the greatest added key named", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation alone check detects a planted defect: a record's last line left out of the comparison")
    func aloneCheckDetectsDroppedLastLine() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.recordResized, .columnsMoved, .recordGone])
        let planted = base.alone(input).map { sub, state in
            let records = state.scan.report.records.map { record in
                let span = state.held.spans[record.key]
                return CarryRecords.ending(record, atLine: span?.endLine ?? record.range.end.line)
            }
            let reason = MutationCarry.refusal(
                of: state.held,
                git: state.scan.info.git,
                records: records,
                files: state.scan.report.files
            )
            return (sub, reason)
        }

        PlantedDefect.expectDetected("the last line left out", sourceLocation: #_sourceLocation) {
            Self.checkAlone(planted, base: base)
        }
    }

    @Test("M2's mutation refusal check detects a planted defect: the files checked in byte order, not NFC")
    func refusalCheckDetectsByteOrder() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.cafeChanged, .caffChanged, .otherOptionChanged])
        let perturbed = base.applying(input.perturbations)
        let spelled = [MutationCarryBase.decomposed, MutationCarryBase.caff]
        let firstByBytes = perturbed.held.results.report.mutants.filter { spelled.contains($0.path) }
            .min { Array($0.path.utf8).lexicographicallyPrecedes(Array($1.path.utf8)) }
        let files = perturbed.scan.report.files
        let planted = MutationCarry.filesRefusal(of: [firstByBytes].compactMap(\.self), onto: files)

        PlantedDefect.expectDetected("the files in byte order", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation refusal check detects a planted defect: the files check leaving out mutants placed in a type")
    func refusalCheckDetectsTypePlaceLeftOut() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.typedFileChanged, .columnsMoved, .unnamedMoved])
        let perturbed = base.applying(input.perturbations)
        let held = perturbed.held
        let results = held.results.report
        let untyped = HeldMutation(
            git: held.git,
            run: held.run,
            results: StoredMutation(
                report: MutationCarryBase.results(results, mutants: results.mutants.filter { $0.place != .type })
            ),
            warnings: held.warnings,
            spans: held.spans
        )
        let planted = MutationCarry.refusal(of: untyped, onto: perturbed.scan)

        PlantedDefect.expectDetected("the type place left out", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation refusal check detects a planted defect: unparsed files checked before mapped ones")
    func refusalCheckDetectsUnparsedFirst() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.unparsedScanned, .fileChanged, .columnsMoved])
        let perturbed = base.applying(input.perturbations)
        let mutants = perturbed.held.results.report.mutants
        let planted = MutationCarry.unparsedRefusal(of: mutants, onto: perturbed.scan.report.files)
            ?? Self.refusal(of: perturbed)

        PlantedDefect.expectDetected("unparsed files checked first", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation refusal check detects a planted defect: a record no mutant names compared")
    func refusalCheckDetectsUnnamedCompared() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.unnamedMoved, .columnsMoved, .ownRunFailed])
        let perturbed = base.applying(input.perturbations)
        let template = try #require(perturbed.held.results.report.mutants.first { $0.place == .record })
        var row = MutantRow(template, ordinal: 0, snapshotId: 0)
        (row.owner, row.column) = (MutationCarryTarget.counterInit.key, template.column + 1)
        let results = perturbed.held.results.report
        let named = MutationCarryBase.results(results, mutants: results.mutants + [try row.mutant])
        let held = perturbed.held
        let everyRecord = HeldMutation(
            git: held.git,
            run: held.run,
            results: StoredMutation(report: named),
            warnings: held.warnings,
            spans: held.spans
        )
        let planted = MutationCarry.refusal(of: everyRecord, onto: perturbed.scan)

        PlantedDefect.expectDetected("a record no mutant names compared", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("""
        M2's mutation refusal check detects a planted defect: a mutant unmapped as its file changed refusing, as an \
        unparsed one does, once its file is scanned
        """)
    func refusalCheckDetectsOtherUnmappedRefusing() throws {
        let base = try Self.cleanBase()
        let input = MutationCarryCase(tree: .clean, perturbations: [.unlinkedFileChanged, .columnsMoved])
        let perturbed = base.applying(input.perturbations)
        let mutants = try perturbed.held.results.report.mutants.map { mutant in
            guard mutant.reason == MutationMapper.fileChanged else {
                return mutant
            }
            var row = MutantRow(mutant, ordinal: 0, snapshotId: 0)
            row.reason = PackageFileClassifier.notParsedReason
            return try row.mutant
        }
        let planted = MutationCarry.unparsedRefusal(of: mutants, onto: perturbed.scan.report.files)
            ?? Self.refusal(of: perturbed)

        #expect(planted?.contains(CarryGen.unlinkedFile) == true)
        PlantedDefect.expectDetected("a changed file's unmapped mutant refusing", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's mutation carry check detects a planted defect: a mutant dropped from the carried results")
    func carryCheckDetectsDroppedMutant() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.columnsMoved, .ownRunFailed]))
        let results = try #require(carry.carried.report.mutation)
        let status = try #require(carry.carried.report.collectors.first { $0.name == MutationAdapter.name })
        let dropped = MutationCarryBase.results(results, mutants: Array(results.mutants.dropLast()))
        let report = carry.carried.report.with(mutation: dropped, status: status, warnings: [])
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: ScannedSnapshot(info: carry.carried.info, report: report),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("a mutant dropped from the carry", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's mutation carry check detects a planted defect: the notice of an own run asked for and skipped left out")
    func carryCheckDetectsSkippedRunUnsaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunSkipped, .columnsMoved]))
        let unasked = base.applying([.columnsMoved]).scan
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: MutationCarry.carried(carry.perturbed.held, onto: unasked),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("the skipped run's notice left out", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's mutation carry check detects a planted defect: a notice of an own run a backfill without tools skipped")
    func carryCheckDetectsBackfillRunSaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunBackfill, .columnsMoved]))
        let asked = base.applying([.ownRunSkipped, .columnsMoved]).scan
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: MutationCarry.carried(carry.perturbed.held, onto: asked),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("a backfill's skipped run given a notice", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's mutation carry check detects a planted defect: a second carry repeating the failed run's notice")
    func carryCheckDetectsRepeatedNotice() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunFailed]))
        let again = try #require(carry.recarried)
        let notice = try #require(again.report.warnings.first { $0.message.contains(MutationCarry.ownRunLead) })
        let repeated = ScanWarning(file: notice.file, message: notice.message + " (again)")
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: carry.carried,
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: ScannedSnapshot(info: again.info, report: again.report.with(warnings: [repeated]))
        )

        PlantedDefect.expectDetected("the notice repeated", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's mutation held-side check detects a planted defect: unreadable held results carried with no mutants")
    func heldSideCheckDetectsCarriedDamage() throws {
        let base = try Self.cleanBase()
        let results = base.held.results.report
        let empty = MutationCarryBase.results(results, mutants: [])
        let status = base.held.run.carried(collectedAt: results.collectedAt).status
        let carried = ScannedSnapshot(
            info: base.scan.info,
            report: base.scan.report.with(mutation: empty, status: status, warnings: [])
        )
        let planted = HeldOutcome(
            read: .success(nil),
            saving: .success((snapshot: carried, id: 2)),
            reread: nil,
            direct: nil
        )

        PlantedDefect.expectDetected("damaged results carried as empty", sourceLocation: #_sourceLocation) {
            Self.checkHeldCommand(.readFailed, base: base, outcome: planted)
        }
    }
}
