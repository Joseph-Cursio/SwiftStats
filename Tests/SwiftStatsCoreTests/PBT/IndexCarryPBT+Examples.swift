//
//  IndexCarryPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  M2's examples for the index carry, each calling a shared check: a held
//  record removed beside a record added keyed before it (held keys come
//  before added ones), two fields of one held key (a key's file before
//  its span, its span before its type), the types `Box` and `Alpha`, whose
//  files' order differs from their names' (named by file first), the
//  family, type and file checks in turn (families before types before
//  files, a file's bytes before a file no longer scanned, the least of two
//  gone families, two added types and two files no longer scanned), each
//  rule changed and two rules of one reader (named in the header's
//  order), each compared perturbation of a set applied with its ignored
//  ones alone (named on its own), and every perturbation the carry ignores
//  at once, held-side
//  commands with what they make ignored, carried and carried again; and a
//  rescan whose build nobody asked for (a plain scan's, a backfill's
//  without tools) carrying with no notice; two and three types of one
//  file gone (named by name, not by place); and a carry's statuses (the
//  carried runs' in S's list). The meta-tests feeding planted
//  defects to the checks are in `IndexCarryPBT+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension IndexCarryPBT {
    /// The clean base.
    static func cleanBase() throws -> IndexCarryBase {
        try #require(try IndexCarryBase.all().first { $0.tree == .clean })
    }

    /// The carry of `perturbed`: carried, held, refused or not, carried again.
    static func carry(of perturbed: IndexCarryBase.Perturbed) -> Carry {
        Self.carry(of: perturbed, carried: IndexCarry.carried(perturbed.held, onto: perturbed.scan))
    }

    /// The pure overload's refusal of `perturbed`.
    static func refusal(of perturbed: IndexCarryBase.Perturbed) -> String? {
        let report = perturbed.scan.report
        return IndexCarry.refusal(
            of: perturbed.held,
            git: perturbed.scan.info.git,
            records: report.records,
            types: report.types,
            files: report.files
        )
    }

    /// The refusals of each of `inputs` on `base`: the pure overload's and
    /// the snapshot overload's.
    static func refusals(of inputs: [IndexCarryCase], on base: IndexCarryBase) -> [(String?, String?)] {
        inputs.map { input in
            let perturbed = base.applying(input.perturbations)
            return (Self.refusal(of: perturbed), IndexCarry.refusal(of: perturbed.held, onto: perturbed.scan))
        }
    }

    @Test("a held record gone beside a record added keyed before it is refused naming the gone record")
    func heldBeforeAdded() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.recordAdded, .recordGone])
        let reasons = Self.refusals(of: [input], on: base)

        #expect(Self.checkRefusal(input, base: base, reason: reasons[0].0, snapshotReason: reasons[0].1))
        #expect(reasons[0].0 == "`\(IndexCarryTarget.two.key)` names no record now")
        #expect(IndexCarryBase.addedKey < IndexCarryTarget.two.key)
    }

    @Test("""
        a record moved and refiled is refused naming its file, one moved and out of its family naming its span, one \
        nested elsewhere and owned by a type in another file naming its family, and one moved and owned by another \
        type naming its span, a held key's fields being checked in order
        """)
    func fieldsInOrder() throws {
        let base = try Self.cleanBase()
        let inputs = [
            IndexCarryCase(tree: .clean, perturbations: [.alphaShifted, .recordRefiled]),
            IndexCarryCase(tree: .clean, perturbations: [.familyChanged, .innerShifted]),
            IndexCarryCase(tree: .clean, perturbations: [.typeFileChanged, .peekNested]),
            IndexCarryCase(tree: .clean, perturbations: [.typeChanged, .openShifted])
        ]
        let reasons = Self.refusals(of: inputs, on: base)

        for (input, (reason, snapshotReason)) in zip(inputs, reasons) {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        #expect(reasons.map(\.0) == [
            "`\(IndexCarryTarget.alpha.key)` is in another file now",
            "`\(IndexCarryTarget.inner.key)` spans other lines or columns now",
            "`\(IndexCarryTarget.peek.key)` belongs to another family now",
            "`\(IndexCarryTarget.open.key)` spans other lines or columns now"
        ])
    }

    @Test("""
        the type `Alpha` gone and the type `Box` moved are refused naming `Box`, whose file comes first though its \
        name doesn't; the type `Hidden` moved into another file is refused as gone from its file, though a type of \
        its module and name is scanned elsewhere, even with its metrics changed
        """)
    func typesByFile() throws {
        let base = try Self.cleanBase()
        let inputs = [
            IndexCarryCase(tree: .clean, perturbations: [.typeGone, .typeMoved]),
            IndexCarryCase(tree: .clean, perturbations: [.typeRefiled]),
            IndexCarryCase(tree: .clean, perturbations: [.typeMetricsChanged, .typeRefiled])
        ]
        let reasons = Self.refusals(of: inputs, on: base)

        for (input, (reason, snapshotReason)) in zip(inputs, reasons) {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        let refiled = "type `Hidden` in `\(IndexCarryBase.shapesFile)` is gone now"
        #expect(reasons.map(\.0) == [
            "type `Box` in `\(IndexCarryBase.libFile)` spans other lines or columns now", refiled, refiled
        ])
        #expect("Alpha" < "Box" && IndexCarryBase.shapesFile > IndexCarryBase.libFile)
        let scanned = base.applying([.typeRefiled]).scan.report.types.filter { $0.name == "Hidden" }
        #expect(scanned.map(\.file) == [IndexCarryBase.otherFile])
    }

    @Test("""
        of `Shapes.swift`'s types, declared `Alpha`, `Hidden`, `Beta`, `Alpha` and `Hidden` gone are refused naming \
        `Alpha`, `Hidden` and `Beta` naming `Beta`, and all three naming `Alpha`: the least by name, not the first or \
        last declared
        """)
    func typesOfOneFileByName() throws {
        let base = try Self.cleanBase()
        let inputs = [
            IndexCarryCase(tree: .clean, perturbations: [.typeGone, .typeRefiled]),
            IndexCarryCase(tree: .clean, perturbations: [.typeRefiled, .typeGoneLater]),
            IndexCarryCase(tree: .clean, perturbations: [.typeGoneLater, .typeRefiled, .typeGone])
        ]
        let reasons = Self.refusals(of: inputs, on: base)

        for (input, (reason, snapshotReason)) in zip(inputs, reasons) {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        let gone = { (name: String) in "type `\(name)` in `\(IndexCarryBase.shapesFile)` is gone now" }
        #expect(reasons.map(\.0) == [gone("Alpha"), gone("Beta"), gone("Alpha")])
        let shapes = base.held.types.filter { $0.file == IndexCarryBase.shapesFile }.map(\.name)
        #expect(shapes == ["Alpha", "Hidden", "Beta"])
    }

    @Test("""
        a carry lists S's statuses with each of the build's, the index's and periphery's the carried run's, sorted \
        by name as a scan sorts them
        """)
    func carriedStatuses() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.metricsChanged]))
        let statuses = carry.carried.report.collectors

        #expect(Self.checkCarry(carry))
        for name in IndexCarry.names {
            let run = carry.carried.info.collectors.first { $0.name == name }
            #expect(run?.state == base.held.runs.first { $0.name == name }?.state, "\(name)")
            #expect(statuses.first { $0.name == name } == run?.status, "\(name)")
        }
        let others = { (rows: [CollectorStatus]) in rows.filter { IndexCarry.names.contains($0.name) == false } }
        #expect(others(statuses) == others(base.scan.report.collectors))
        #expect(statuses.map(\.name) == statuses.map(\.name).sorted())
    }

    @Test("""
        a family of each kind of reference gone, a type added and a file changed are refused naming the least \
        family, then the type, then the file, a file changed beside one no longer scanned naming the changed one, \
        and two gone families, two types added and two files no longer scanned naming the first in order
        """)
    func familiesTypesFiles() throws {
        let base = try Self.cleanBase()
        let inputs = [
            IndexCarryCase(tree: .clean, perturbations: [.fileChanged, .typeAdded, .familyGone, .typeFamilyGone]),
            IndexCarryCase(tree: .clean, perturbations: [.fileChanged, .typeAdded]),
            IndexCarryCase(tree: .clean, perturbations: [.fileUnscanned, .fileChanged]),
            IndexCarryCase(tree: .clean, perturbations: [.familyGone, .fromFamilyGone]),
            IndexCarryCase(tree: .clean, perturbations: [.typeAdded, .typeAddedEarlier]),
            IndexCarryCase(tree: .clean, perturbations: [.fileUnscanned, .blankUnscanned])
        ]
        let reasons = Self.refusals(of: inputs, on: base)

        for (input, (reason, snapshotReason)) in zip(inputs, reasons) {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        #expect(reasons.map(\.0) == [
            "family `\(IndexCarryBase.absentFamily)` is gone now",
            "type `\(IndexCarryBase.extraType)` in `\(IndexCarryBase.moreFile)` has no index results",
            "`\(IndexCarryBase.moreFile)` holds other bytes now",
            "family `\(IndexCarryBase.departedFamily)` is gone now",
            "type `\(IndexCarryBase.zebraType)` in `\(IndexCarryBase.libFile)` has no index results",
            "`\(IndexCarryBase.blankFile)` isn't scanned now"
        ])
    }

    @Test("""
        each rule changed in H is refused naming its collector and its option's lead, and two rules of one reader \
        naming the first the header lists
        """)
    func rulesNamed() throws {
        let base = try Self.cleanBase()
        let rules = CarryGen.IndexPerturbation.allCases.compactMap { perturbation in
            perturbation.rule.map { (perturbation, $0) }
        }
        let inputs = rules.map { IndexCarryCase(tree: .clean, perturbations: [$0.0]) } + [
            IndexCarryCase(tree: .clean, perturbations: [.peripheryMapRule, .peripheryClassesRule]),
            IndexCarryCase(tree: .clean, perturbations: [.indexTypesRule, .indexUnitsRule])
        ]
        let reasons = Self.refusals(of: inputs, on: base)

        for (input, (reason, snapshotReason)) in zip(inputs, reasons) {
            #expect(Self.checkRefusal(input, base: base, reason: reason, snapshotReason: snapshotReason))
        }
        let expected = rules.map { CarryGen.otherRule($0.1.collector, $0.1.lead, missing: $0.1.isMissing) } + [
            CarryGen.otherRule(PeripheryAdapter.name, "classes:", missing: false),
            CarryGen.otherRule(IndexAdapter.name, "units:", missing: false)
        ]
        #expect(reasons.map(\.0) == expected)
        #expect(rules.count == 9)
        #expect(expected.contains("`index` was collected without an `edges:` rule (before M7b)"))
    }

    @Test("""
        a held record gone, a type moved, a rule changed and a file changed, each applied alone with a record's \
        metrics, a file's line counts and a finding of another tool, are refused each naming its own check
        """)
    func eachRefusedAlone() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(
            tree: .clean,
            perturbations: [
                .metricsChanged, .recordGone, .fileLinesChanged, .typeMoved, .buildMapRule, .scanFindingAdded,
                .fileChanged
            ]
        )
        let alone = base.alone(input).map { sub, state in
            (sub, IndexCarry.refusal(of: state.held, onto: state.scan))
        }

        #expect(Self.checkAlone(alone, base: base))
        #expect(alone.map(\.0.perturbations.count) == [4, 4, 4, 4])
        #expect(alone.map(\.1) == [
            "`\(IndexCarryTarget.two.key)` names no record now",
            "type `Box` in `\(IndexCarryBase.libFile)` spans other lines or columns now",
            CarryGen.otherRule(BuildAdapter.name, "map:", missing: false),
            "`\(IndexCarryBase.moreFile)` holds other bytes now"
        ])
    }

    @Test("""
        every perturbation the index carry ignores, with those the failed or skipped readers make ignored, at once, \
        carries H's build results and totals without the readers' blocks, with one notice of the failed build \
        (which a skip doesn't overrule), and carrying the carry again changes nothing
        """)
    func ignoredCarry() throws {
        let base = try Self.cleanBase()
        let ignored = CarryGen.IndexPerturbation.allCases.filter { $0.effects(in: base, among: [$0]).isEmpty }
        let emptied = CarryGen.IndexPerturbation.allCases.filter { perturbation in
            IndexCarryGenTests.emptied.values.contains { $0.contains(perturbation) }
        }
        let input = IndexCarryCase(tree: .clean, perturbations: ignored + emptied)
        let carry = Self.carry(of: base.applying(input.perturbations))
        let notices = carry.carried.report.warnings.filter { $0.message.contains(BuildAdapter.ownRunLead) }

        #expect(Self.checkCarry(carry))
        #expect(input.ignored(in: base) == input.perturbations)
        #expect(ignored.count == IndexCarryGenTests.ignoredAlone)
        #expect(notices.count == 1 && notices.allSatisfy { $0.message.contains(BuildAdapter.ownRunLead + "failed") })
        #expect(carry.carried.report.index == nil && carry.carried.report.deadCode == nil)
        #expect(emptied.count == 11)
        let names = [IndexAdapter.name, PeripheryAdapter.name]
        let readers = carry.carried.info.collectors.filter { names.contains($0.name) }
        #expect(readers.map(\.state) == [.failed, .failed])
        #expect(IndexCarryBase.totals(of: carry.carried.report) == base.held.typeCheckTotals)
    }

    @Test("""
        a rescan whose build a plain scan didn't ask for, or a backfill without tools skipped, carries H's results \
        with no notice of its build, and carrying the carry again adds none
        """)
    func unaskedBuildCarries() throws {
        let base = try Self.cleanBase()
        let plain = base.scan.info.collectors.first { $0.name == BuildAdapter.name }
        #expect(plain?.state == .skipped && plain?.reason == BuildAdapter.notRequestedReason)
        let backfill = base.applying([.ownBuildBackfill]).scan.info.collectors.first { $0.name == BuildAdapter.name }
        #expect(backfill?.state == .skipped && backfill?.reason == SnapshotWorkspace.backfillToolSkipReason)
        for perturbations: [CarryGen.IndexPerturbation] in [[.metricsChanged], [.ownBuildBackfill, .metricsChanged]] {
            let carry = Self.carry(of: base.applying(perturbations))
            let notices = carry.carried.report.warnings.filter { $0.message.contains(BuildAdapter.ownRunLead) }

            #expect(Self.checkCarry(carry))
            #expect(notices.isEmpty, "\(perturbations)")
        }
    }
}
