//
//  CoverageCarryPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M2's coverage carry checks (design D15), each
//  written as a function of the subject's own refusals and carries: the
//  added-key check skipped; a record's last line, or its first line, left
//  out of the comparison; the links rule checked before the map rule; the
//  greatest added key named; H's spans read in place of its coverage rows
//  (a record H holds no coverage of named as gone); a record's coverage
//  carried as zeros; a notice repeated by a second carry; the notice of a
//  failed own run left out; a notice of an own run a plain scan didn't
//  ask for; the warnings mapping H's coverage gave left out of the carry;
//  and a held-side failure carried.
//

@testable import SwiftStatsCore
import Testing

extension CoverageCarryPBT {
    @Test("M2's alone check detects a planted defect: a record's first line left out of the comparison")
    func aloneCheckDetectsDroppedFirstLine() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.recordGrown, .columnsMoved, .recordGone])
        let planted = base.alone(input).map { sub, state in
            let records = state.scan.report.records.map { record in
                let span = state.held.spans[record.key]
                return CarryRecords.starting(record, atLine: span?.startLine ?? record.range.start.line)
            }
            return (sub, CoverageCarry.refusal(of: state.held, git: state.scan.info.git, records: records))
        }

        PlantedDefect.expectDetected("the first line left out", sourceLocation: #_sourceLocation) {
            Self.checkAlone(planted, base: base)
        }
    }

    @Test("M2's refusal check detects a planted defect: the greatest added key named")
    func refusalCheckDetectsGreatestAddition() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.heldRowRemoved, .recordAdded, .typeMoved])
        let perturbed = base.applying(input.perturbations)
        let real = CoverageCarry.refusal(of: perturbed.held, onto: perturbed.scan)
        let planted = real.map { _ in "`\(base.key(of: .setter))` has no coverage" }

        PlantedDefect.expectDetected("the greatest added key named", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's refusal check detects a planted defect: H's spans read in place of its coverage rows")
    func refusalCheckDetectsSpansForRows() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.helperRowRemoved, .recordGone, .findingAdded])
        let perturbed = base.applying(input.perturbations)
        let everyRow = base.applying(input.perturbations.filter { $0.isHeldSide == false })
        let planted = CoverageCarry.refusal(
            of: everyRow.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records
        )

        PlantedDefect.expectDetected("the spans read for the rows", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's refusal check detects a planted defect: the added-key check skipped")
    func refusalCheckDetectsSkippedAddition() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.heldRowRemoved, .recordAdded, .typeMoved])
        let perturbed = base.applying(input.perturbations)
        let real = CoverageCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: perturbed.scan.report.records
        )
        let planted = real?.hasSuffix(CarryGen.uncovered) == true ? nil : real

        PlantedDefect.expectDetected("the added-key check skipped", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's refusal check detects a planted defect: a record's last line left out of the comparison")
    func refusalCheckDetectsDroppedLastLine() throws {
        let base = try Self.cleanBase()
        let input = CoverageCarryCase(tree: .clean, perturbations: [.recordResized, .columnsMoved, .findingAdded])
        let perturbed = base.applying(input.perturbations)
        let records = perturbed.scan.report.records.map { record in
            let span = perturbed.held.spans[record.key]
            return CarryRecords.ending(record, atLine: span?.endLine ?? record.range.end.line)
        }
        let planted = CoverageCarry.refusal(of: perturbed.held, git: perturbed.scan.info.git, records: records)

        PlantedDefect.expectDetected("the last line left out", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's refusal check detects a planted defect: the links rule checked before the map rule")
    func refusalCheckDetectsSwappedRules() throws {
        let input = CoverageCarryCase(tree: .dirty, perturbations: [.mapRuleChanged, .linksRuleChanged, .recordGone])
        let dirty = try #require(try CoverageCarryBase.all().first { $0.tree == .dirty })
        let perturbed = dirty.applying(input.perturbations)
        let mapKept = dirty.applying([.linksRuleChanged, .recordGone])
        let git = perturbed.scan.info.git
        let records = perturbed.scan.report.records
        let planted = CoverageCarry.refusal(of: mapKept.held, git: git, records: records)
            ?? CoverageCarry.refusal(of: perturbed.held, git: git, records: records)

        PlantedDefect.expectDetected("the links rule checked first", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: dirty, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's carry check detects a planted defect: a record's coverage carried as zeros")
    func carryCheckDetectsZeros() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.columnsMoved, .ownRunFailed]))
        let zeroed = try #require(carry.carried.report.coverage).records.map { record in
            record.key == base.key(of: .setter) ? CoverageRecord(
                key: record.key,
                lines: CoverageTally(covered: 0, total: 0),
                regions: CoverageTally(covered: 0, total: 0),
                testTargets: [],
                reason: nil,
                link: record.link,
                linkedTests: record.linkedTests,
                directTests: record.directTests
            ) : record
        }
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: CoverageCarryBase.withCoverage(
                CoverageCarryBase.coverage(carry.perturbed.held.coverage.report, records: zeroed),
                in: carry.carried
            ),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("a record carried as zeros", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's carry check detects a planted defect: a second carry repeating the failed run's notice")
    func carryCheckDetectsRepeatedNotice() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunFailed]))
        let again = try #require(carry.recarried)
        let notice = try #require(again.report.warnings.first { $0.message.contains(CoverageCarry.ownRunLead) })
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

    @Test("M2's carry check detects a planted defect: the notice of S's failed coverage run left out")
    func carryCheckDetectsFailedRunUnsaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunFailed]))
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: CoverageCarry.carried(carry.perturbed.held, onto: base.scan),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("the failed run's notice left out", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's carry check detects a planted defect: a notice of S's coverage run, which a plain scan didn't ask for")
    func carryCheckDetectsUnaskedRunSaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([]))
        let failed = base.applying([.ownRunFailed]).scan
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: CoverageCarry.carried(carry.perturbed.held, onto: failed),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("an unasked run given a notice", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's carry check detects a planted defect: the warnings mapping H's coverage gave left out of the carry")
    func carryCheckDetectsHeldWarningsDropped() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownRunFailed]))
        var report = carry.carried.report
        let notices = report.warnings.filter { $0.message.contains(CoverageCarry.ownRunLead) }
        report.warnings = carry.perturbed.scan.report.warnings + notices
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: ScannedSnapshot(info: carry.carried.info, report: report),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("H's warnings left out", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's held-side check detects a planted defect: unreadable held coverage carried with no records")
    func heldSideCheckDetectsCarriedDamage() throws {
        let base = try Self.cleanBase()
        let empty = CoverageCarryBase.withCoverage(
            CoverageCarryBase.coverage(base.held.coverage.report, records: []),
            in: base.scan
        )
        let planted = HeldOutcome(
            read: .success(nil),
            saving: .success((snapshot: empty, id: 2)),
            reread: nil,
            direct: nil
        )

        PlantedDefect.expectDetected("damaged coverage carried as empty", sourceLocation: #_sourceLocation) {
            Self.checkHeldCommand(.readFailed, base: base, outcome: planted)
        }
    }
}
