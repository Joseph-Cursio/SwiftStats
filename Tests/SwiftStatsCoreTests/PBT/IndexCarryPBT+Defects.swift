//
//  IndexCarryPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M2's index carry checks (design D15), each written
//  as a function of the subject's own refusals and carries: the added-key
//  check skipped; the greatest added key named; a record's start column
//  left out of the comparison; the types checked by name, not file; the
//  files no longer scanned checked before the scanned ones; a later check
//  or field met before an earlier one (a held key's span before its file,
//  family before its span, type before its family or span, a gone family
//  before an added key, files before types, a later rule before an
//  earlier one, the greatest gone family, added type or file no longer
//  scanned named); each rule left out of the comparison; a failed or
//  skipped reader's rule compared; the family references' `fromFamily`
//  end left out; the family-type references left out; a carry with zeros
//  for H's type-check totals; the notice of a build asked for and skipped
//  left out; a notice of a build a backfill without tools skipped; and a
//  held-side failure carried with zeros.
//

@testable import SwiftStatsCore
import Testing

extension IndexCarryPBT {
    /// Two perturbations failing an earlier and a later check or field.
    struct CheckPair: Sendable, CustomTestStringConvertible {
        /// The perturbation failing the earlier one.
        let earlier: CarryGen.IndexPerturbation
        /// The perturbation failing the later one.
        let later: CarryGen.IndexPerturbation

        /// Both, in that order.
        var testDescription: String {
            "\(earlier) before \(later)"
        }
    }

    /// The pairs of perturbations failing an earlier and a later check of
    /// the index carry, or an earlier and a later field of one held key.
    static let checkPairs: [CheckPair] = [
        CheckPair(earlier: .recordRefiled, later: .alphaShifted),
        CheckPair(earlier: .innerShifted, later: .familyChanged),
        CheckPair(earlier: .peekNested, later: .typeFileChanged),
        CheckPair(earlier: .openShifted, later: .typeChanged),
        CheckPair(earlier: .recordAdded, later: .familyGone),
        CheckPair(earlier: .typeAdded, later: .fileChanged),
        CheckPair(earlier: .buildMapRule, later: .indexUSRRule),
        CheckPair(earlier: .buildWarningsRule, later: .indexUnitsRule),
        CheckPair(earlier: .indexReferencesRule, later: .indexTypesRule),
        CheckPair(earlier: .peripheryClassesRule, later: .peripheryMapRule),
        CheckPair(earlier: .typeFamilyGone, later: .fromFamilyGone),
        CheckPair(earlier: .typeAddedEarlier, later: .typeAdded),
        CheckPair(earlier: .blankUnscanned, later: .fileUnscanned)
    ]
    /// Each held-side command that empties a reader, with a rule of that
    /// reader's.
    static let emptiedRules: [CheckPair] = [
        CheckPair(earlier: .indexFailed, later: .indexUSRRule),
        CheckPair(earlier: .indexSkipped, later: .indexTypesRule),
        CheckPair(earlier: .peripheryFailed, later: .peripheryClassesRule),
        CheckPair(earlier: .peripherySkipped, later: .peripheryMapRule)
    ]

    /// `held` with `index` for its index block and `readers` for its
    /// readers, the rest kept.
    static func held(_ held: HeldIndex, index: IndexReport?, readers: [CollectorRunInfo]) -> HeldIndex {
        HeldIndex(
            git: held.git,
            build: held.build,
            readers: readers,
            collectedAt: held.collectedAt,
            buildReport: held.buildReport,
            typeCheckTotals: held.typeCheckTotals,
            index: index,
            deadCode: held.deadCode,
            findings: held.findings,
            warnings: held.warnings,
            records: held.records,
            types: held.types,
            files: held.files
        )
    }

    /// `index` with `references` for its family references and
    /// `typeReferences` for its family-type references.
    static func index(
        _ index: IndexReport,
        references: [IndexFamilyReference],
        typeReferences: [IndexFamilyTypeReference]
    ) -> IndexReport {
        IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: index.records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: index.moduleEdges,
            types: index.types,
            familyReferences: references,
            familyTypeReferences: typeReferences,
            files: index.files
        )
    }

    /// The pure overload's refusal of `perturbed`'s H onto a scan at S's
    /// git state whose records, types and files are `records`, `types`
    /// and `files`.
    static func refusal(
        of perturbed: IndexCarryBase.Perturbed,
        records: [FunctionRecord],
        types: [TypeRecord],
        files: [FileRecord]
    ) -> String? {
        IndexCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: records,
            types: types,
            files: files
        )
    }

    @Test("M2's index refusal check detects a planted defect: the added-key check skipped")
    func refusalCheckDetectsSkippedAddition() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.recordAdded, .roleChanged, .metricsChanged])
        let real = Self.refusal(of: base.applying(input.perturbations))
        let planted = real?.hasSuffix(CarryGen.unindexed) == true ? nil : real

        PlantedDefect.expectDetected("the added-key check skipped", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index refusal check detects a planted defect: the greatest added key named")
    func refusalCheckDetectsGreatestAddition() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.testRecordAdded, .recordAdded, .roleChanged])
        let perturbed = base.applying(input.perturbations)
        let records = perturbed.scan.report.records.filter { $0.key != IndexCarryBase.addedKey }
        let planted = Self.refusal(
            of: perturbed,
            records: records,
            types: perturbed.scan.report.types,
            files: perturbed.scan.report.files
        )

        PlantedDefect.expectDetected("the greatest added key named", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index alone check detects a planted defect: a record's start column left out of the comparison")
    func aloneCheckDetectsDroppedColumn() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.recordColumn, .roleChanged, .recordGone])
        let planted = base.alone(input).map { sub, state in
            let records = state.scan.report.records.map { record in
                guard let was = state.held.records[record.key], was.range.start.line == record.range.start.line else {
                    return record
                }
                var fields = CarryRecords.Fields(record)
                fields.range = SourceSpan(start: was.range.start, end: record.range.end)
                return fields.record
            }
            let report = state.scan.report
            return (sub, Self.refusal(of: state, records: records, types: report.types, files: report.files))
        }

        PlantedDefect.expectDetected("the start column left out", sourceLocation: #_sourceLocation) {
            Self.checkAlone(planted, base: base)
        }
    }

    @Test("M2's index refusal check detects a planted defect: the types checked by name, not file")
    func refusalCheckDetectsTypesByName() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.typeGone, .typeMoved, .familyKept])
        let perturbed = base.applying(input.perturbations)
        let types = perturbed.scan.report.types.map { type in
            type.name == "Box" ? base.scan.report.types.first { $0.name == "Box" } ?? type : type
        }
        let report = perturbed.scan.report
        let planted = Self.refusal(of: perturbed, records: report.records, types: types, files: report.files)

        PlantedDefect.expectDetected("the types by name", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index refusal check detects a planted defect: files no longer scanned checked before scanned ones")
    func refusalCheckDetectsGoneFilesFirst() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.fileUnscanned, .fileChanged, .heldUSRChanged])
        let perturbed = base.applying(input.perturbations)
        let files = perturbed.scan.report.files.map { file in
            file.path == IndexCarryBase.moreFile ? base.scan.report.files.first { $0.path == file.path } ?? file : file
        }
        let report = perturbed.scan.report
        let planted = Self.refusal(of: perturbed, records: report.records, types: report.types, files: files)

        PlantedDefect.expectDetected("files no longer scanned first", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test(
        "M2's index refusal check detects a planted defect: a later check or field met before an earlier one",
        arguments: checkPairs
    )
    func refusalCheckDetectsSwappedChecks(_ pair: CheckPair) throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [pair.later, pair.earlier, .roleChanged])
        let planted = Self.refusal(of: base.applying([pair.later, .roleChanged]))

        PlantedDefect.expectDetected("\(pair.later) checked first", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test(
        "M2's index refusal check detects a planted defect: a rule left out of the comparison",
        arguments: CarryGen.IndexPerturbation.allCases.filter { $0.rule != nil }
    )
    func refusalCheckDetectsRuleLeftOut(_ rule: CarryGen.IndexPerturbation) throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [rule, .roleChanged, .metricsChanged])
        let perturbed = base.applying(input.perturbations)
        let runs = perturbed.held.runs.map { run in
            base.held.runs.first { $0.name == run.name && $0.name == rule.rule?.collector } ?? run
        }
        let restored = IndexCarrySamples.replacing(runs: runs, in: perturbed.held)
        let planted = IndexCarry.refusal(of: restored, onto: perturbed.scan)

        PlantedDefect.expectDetected("\(rule) not compared", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test(
        "M2's index refusal check detects a planted defect: a failed or skipped reader's rule compared",
        arguments: emptiedRules
    )
    func refusalCheckDetectsUnheldReaderRule(_ pair: CheckPair) throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [pair.earlier, pair.later, .roleChanged])
        let perturbed = base.applying(input.perturbations)
        let readers = perturbed.held.readers.map { run in
            run.name == pair.later.rule?.collector ? IndexCarrySamples.ran(run.name, options: run.options) : run
        }
        let ran = Self.held(perturbed.held, index: perturbed.held.index, readers: readers)
        let planted = IndexCarry.refusal(of: ran, onto: perturbed.scan)

        PlantedDefect.expectDetected("\(pair.earlier)'s rule compared", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index refusal check detects a planted defect: the family references' `fromFamily` end left out")
    func refusalCheckDetectsFromEndLeftOut() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.fromFamilyGone, .familyKept, .roleChanged])
        let perturbed = base.applying(input.perturbations)
        let index = try #require(perturbed.held.index)
        let references = index.familyReferences.map { reference in
            IndexFamilyReference(fromFamily: reference.toFamily, toFamily: reference.toFamily, via: reference.via)
        }
        let shorn = Self.index(index, references: references, typeReferences: index.familyTypeReferences)
        let held = Self.held(perturbed.held, index: shorn, readers: perturbed.held.readers)
        let planted = IndexCarry.refusal(of: held, onto: perturbed.scan)

        PlantedDefect.expectDetected("the `fromFamily` end left out", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index refusal check detects a planted defect: the family-type references left out")
    func refusalCheckDetectsTypeReferencesLeftOut() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.typeFamilyGone, .familyKept, .roleChanged])
        let perturbed = base.applying(input.perturbations)
        let index = try #require(perturbed.held.index)
        let shorn = Self.index(index, references: index.familyReferences, typeReferences: [])
        let held = Self.held(perturbed.held, index: shorn, readers: perturbed.held.readers)
        let planted = IndexCarry.refusal(of: held, onto: perturbed.scan)

        PlantedDefect.expectDetected("the family-type references left out", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index carry check detects a planted defect: a carry with zeros for H's type-check totals")
    func carryCheckDetectsZeroTotals() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.roleChanged, .ownBuildFailed]))
        let held = carry.perturbed.held
        let zeroed = HeldIndex(
            git: held.git,
            build: held.build,
            readers: held.readers,
            collectedAt: held.collectedAt,
            buildReport: held.buildReport,
            typeCheckTotals: .empty,
            index: held.index,
            deadCode: held.deadCode,
            findings: held.findings,
            warnings: held.warnings,
            records: held.records,
            types: held.types,
            files: held.files
        )
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: IndexCarry.carried(zeroed, onto: carry.perturbed.scan),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("the totals carried as zeros", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's index carry check detects a planted defect: the notice of a build asked for and skipped left out")
    func carryCheckDetectsSkippedBuildUnsaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownBuildSkipped, .metricsChanged]))
        let unasked = base.applying([.metricsChanged]).scan
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: IndexCarry.carried(carry.perturbed.held, onto: unasked),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("the skipped build's notice left out", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's index carry check detects a planted defect: a notice of a build a backfill without tools skipped")
    func carryCheckDetectsBackfillBuildSaid() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.ownBuildBackfill, .metricsChanged]))
        let asked = base.applying([.ownBuildSkipped, .metricsChanged]).scan
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: IndexCarry.carried(carry.perturbed.held, onto: asked),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        PlantedDefect.expectDetected("a backfill's skipped build given a notice", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }

    @Test("M2's index held-side check detects a planted defect: a removed type-check total carried as zero")
    func heldSideCheckDetectsZeroTotal() throws {
        let base = try Self.cleanBase()
        let held = base.held
        var zeros = held.typeCheckTotals.milliseconds
        zeros[TypeCheckTotals.Scope(scope: .project, name: "production")] = nil
        let lacking = HeldIndex(
            git: held.git,
            build: held.build,
            readers: held.readers,
            collectedAt: held.collectedAt,
            buildReport: held.buildReport,
            typeCheckTotals: TypeCheckTotals(milliseconds: zeros),
            index: held.index,
            deadCode: held.deadCode,
            findings: held.findings,
            warnings: held.warnings,
            records: held.records,
            types: held.types,
            files: held.files
        )
        let carried = IndexCarry.carried(lacking, onto: base.scan)
        let planted = HeldOutcome(
            read: .success(lacking),
            saving: .success((snapshot: carried, id: 2)),
            reread: nil,
            direct: nil
        )

        PlantedDefect.expectDetected("a removed total carried as zero", sourceLocation: #_sourceLocation) {
            Self.checkHeldCommand(.totalRemoved, base: base, outcome: planted)
        }
    }
}
