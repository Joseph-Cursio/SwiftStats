//
//  CoverageCarryBase+Apply.swift
//  SwiftStatsCoreTests
//
//  The coverage catalogue's perturbations applied to a base (design §5.1):
//  each edits one field of the held coverage H or of the rescan S, and
//  edits of one field by two perturbations of a set touch disjoint parts
//  (a commit and a tree are separate fields; each record of S's has at
//  most one compared perturbation, and the others of it change columns or
//  family evidence; H's rows are edited by held-side commands alone; S's
//  own coverage run, set by three perturbations, ends as the first of
//  failed, skipped as asked for and skipped by a backfill among them), so
//  the order a set is applied in changes no check's outcome. S's report is
//  rebuilt with its records and types as the perturbations leave them,
//  everything else kept (`CarryRecords`), and a finding added as a scan
//  attaches a tool's findings.
//

@testable import SwiftStatsCore

extension CoverageCarryBase {
    /// The held coverage and the rescan as perturbations leave them.
    struct Perturbed {
        /// The held coverage.
        let held: HeldCoverage
        /// The rescan.
        let scan: ScannedSnapshot
    }

    /// What the perturbations edit.
    private struct Draft {
        /// H's commit.
        var heldCommit: String?
        /// Whether H's tree was dirty.
        var heldDirty: Bool
        /// H's hash of its changes.
        var heldHash: String?
        /// H's coverage run's options.
        var heldOptions: [String]
        /// H's coverage rows.
        var heldRecords: [CoverageRecord]
        /// S's commit.
        var scanCommit: String?
        /// Whether S's tree was dirty.
        var scanDirty: Bool
        /// S's hash of its changes.
        var scanHash: String?
        /// S's records.
        var records: [FunctionRecord]
        /// S's types.
        var types: [TypeRecord]
        /// The findings S gains.
        var findings: [Finding]
        /// S's own coverage run, when a perturbation sets it.
        var ownRun: CollectorRunInfo?
    }

    /// The line of the finding `findingAdded` adds.
    static let findingLine = 2
    /// The tool of the finding `findingAdded` adds.
    static let findingTool = "swiftlint"
    /// The finding `findingAdded` adds: a lint warning on `Lib.swift`.
    static let finding = Finding(
        tool: findingTool,
        rule: "line_length",
        category: nil,
        kind: .defect,
        severity: "warning",
        message: "Line should be 120 characters or less",
        symbol: nil,
        locations: [
            FindingLocation(file: "Sources/Lib/Lib.swift", line: findingLine, column: 1, attachedTo: .file, owner: nil)
        ]
    )
    /// The own coverage run `ownRunFailed` gives S: asked for, and failed.
    static let failedRun = CollectorRunInfo(
        name: CoverageAdapter.name,
        state: .failed,
        reason: "swift test exited 1 before writing profiles",
        version: nil,
        identity: nil,
        identityLabel: nil,
        options: [],
        durationMilliseconds: 0
    )
    /// The own coverage run `ownRunSkipped` gives S: asked for, and
    /// skipped, as a run whose `swift` can't be found is.
    static let skippedRun = CarrySamples.notFound
    /// The own coverage run `ownRunBackfill` gives S: skipped by a backfill
    /// without tools, which didn't ask for it.
    static let backfillRun = CollectorRunInfo(
        name: CoverageAdapter.name,
        state: .skipped,
        reason: SnapshotWorkspace.backfillToolSkipReason,
        version: nil,
        identity: nil,
        identityLabel: nil,
        options: [],
        durationMilliseconds: 0
    )
    /// The rule text `mapRuleChanged` and `linksRuleChanged` give H.
    static let olderRule = "an older rule"
    /// The hash `otherChanges` gives S's changes.
    static let otherHash = "bbb"
    /// The hash `treeFlipped` gives S's changes on a clean base.
    static let flippedHash = "flip"
    /// The file `recordRefiled` moves a record to.
    static let otherFile = "Sources/Lib/Shape.swift"
    /// The lines between a copied record and the record it copies.
    static let copyGap = 2
    /// The lines `testRecordMoved` moves the test record down.
    static let testShift = 2

    /// `options` with each option starting `lead` given `value` after it.
    private static func replacing(_ lead: String, in options: [String], with value: String) -> [String] {
        options.map { $0.hasPrefix(lead) ? lead + value : $0 }
    }

    /// H and S with `perturbations` applied, in order.
    func applying(_ perturbations: [CarryGen.CoveragePerturbation]) -> Perturbed {
        var draft = Draft(
            heldCommit: held.git.commit,
            heldDirty: held.git.isDirty,
            heldHash: held.git.dirtyHash,
            heldOptions: held.run.options,
            heldRecords: held.coverage.report.records,
            scanCommit: scan.info.git.commit,
            scanDirty: scan.info.git.isDirty,
            scanHash: scan.info.git.dirtyHash,
            records: scan.report.records,
            types: scan.report.types,
            findings: [],
            ownRun: nil
        )
        for perturbation in perturbations {
            apply(perturbation, to: &draft)
        }
        return Perturbed(held: heldCoverage(of: draft), scan: rescan(of: draft))
    }

    /// For each compared perturbation of `input` on this base, the case of
    /// it and `input`'s ignored perturbations, in `input`'s order, and H
    /// and S as they leave them.
    func alone(_ input: CoverageCarryCase) -> [(CoverageCarryCase, Perturbed)] {
        let ignored = input.ignored(in: self)
        return input.perturbations.filter { ignored.contains($0) == false }.map { perturbation in
            let kept = input.perturbations.filter { $0 == perturbation || ignored.contains($0) }
            return (CoverageCarryCase(tree: input.tree, perturbations: kept), applying(kept))
        }
    }

    /// `draft` with `perturbation` applied.
    private func apply(_ perturbation: CarryGen.CoveragePerturbation, to draft: inout Draft) {
        guard applyState(perturbation, to: &draft) == false, applyOwnRun(perturbation, to: &draft) == false else {
            return
        }
        switch perturbation {
        case .columnsMoved:
            edit(.getter, in: &draft) { $0.range = CarryRecords.shifted($0.range, lines: 0, columns: 1) }

        case .familyChanged:
            edit(.getter, in: &draft) { fields in
                fields.bodyHash += "-changed"
                fields.bodyLines += 1
                fields.strippedLines += 1
            }

        case .findingAdded:
            draft.findings.append(Self.finding)

        case .recordAdded, .testRecordAdded:
            draft.records.append(added(by: perturbation))

        case .recordGone:
            draft.records.removeAll(where: CoverageCarryTarget.helper.matches)

        case .typeMoved:
            draft.types = draft.types.map { type in
                type.name == "Bag" ? CarryRecords.moved(type) : type
            }

        default:
            editRecord(perturbation, in: &draft)
        }
    }

    /// `draft` with `perturbation` applied when it edits H, or S's git
    /// state; whether it does.
    private func applyState(_ perturbation: CarryGen.CoveragePerturbation, to draft: inout Draft) -> Bool {
        switch perturbation {
        case .heldOutsideGit:
            (draft.heldCommit, draft.heldDirty, draft.heldHash) = (nil, false, nil)

        case .heldRowRemoved, .helperRowRemoved, .iteratorRowRemoved:
            let key = perturbation.target.map(key(of:))
            draft.heldRecords.removeAll { $0.key == key }

        case .linksRuleChanged:
            draft.heldOptions = Self.replacing("links: ", in: draft.heldOptions, with: Self.olderRule)

        case .mapRuleChanged:
            draft.heldOptions = Self.replacing("map: ", in: draft.heldOptions, with: Self.olderRule)

        case .otherChanges:
            (draft.scanDirty, draft.scanHash) = (true, Self.otherHash)

        case .otherOptionChanged:
            draft.heldOptions = Self.replacing("tests: ", in: draft.heldOptions, with: "passed")

        case .scanOutsideGit:
            (draft.scanCommit, draft.scanDirty, draft.scanHash) = (nil, false, nil)

        case .treeFlipped:
            let dirty = tree == .clean
            (draft.scanDirty, draft.scanHash) = (dirty, dirty ? Self.flippedHash : nil)

        default:
            return false
        }
        return true
    }

    /// `draft` with `perturbation` applied when it sets S's own coverage
    /// run, which ends as the first of failed, skipped as asked for and
    /// skipped by a backfill that the set gives it; whether it does.
    private func applyOwnRun(_ perturbation: CarryGen.CoveragePerturbation, to draft: inout Draft) -> Bool {
        switch perturbation {
        case .ownRunFailed:
            draft.ownRun = Self.failedRun

        case .ownRunSkipped:
            draft.ownRun = draft.ownRun == nil || draft.ownRun == Self.backfillRun ? Self.skippedRun : draft.ownRun

        case .ownRunBackfill:
            draft.ownRun = draft.ownRun ?? Self.backfillRun

        default:
            return false
        }
        return true
    }

    /// `draft` with the record `perturbation` edits edited.
    private func editRecord(_ perturbation: CarryGen.CoveragePerturbation, in draft: inout Draft) {
        guard let target = perturbation.target else {
            return
        }
        edit(target, in: &draft) { fields in
            switch perturbation {
            case .recordGrown:
                fields.range = SourceSpan(
                    start: SourcePosition(line: fields.range.start.line - 1, column: fields.range.start.column),
                    end: fields.range.end
                )

            case .recordMoved:
                fields.range = CarryRecords.shifted(fields.range, lines: 1, columns: 0)

            case .recordRefiled:
                fields.file = Self.otherFile

            case .recordRenamed:
                fields.key = CarryGen.renamed(fields.key)

            case .recordResized:
                fields.range = SourceSpan(
                    start: fields.range.start,
                    end: SourcePosition(line: fields.range.end.line + 1, column: fields.range.end.column)
                )

            case .roleChanged:
                fields.role = .test

            case .testRecordMoved:
                fields.range = CarryRecords.shifted(fields.range, lines: Self.testShift, columns: 0)

            default:
                break
            }
        }
    }

    /// The record `perturbation` adds: a copy of `kit()` keyed
    /// `CarryGen.addedKey`, or of `testBag()` named `testExtra()`, below the
    /// record it copies.
    private func added(by perturbation: CarryGen.CoveragePerturbation) -> FunctionRecord {
        let template: CoverageCarryTarget = perturbation == .recordAdded ? .kit : .testBag
        guard let original = scan.report.records.first(where: template.matches) else {
            return scan.report.records[0]
        }
        var fields = CarryRecords.Fields(original)
        let below = original.range.end.line - original.range.start.line + Self.copyGap
        fields.range = CarryRecords.shifted(original.range, lines: below, columns: 0)
        if perturbation == .recordAdded {
            (fields.key, fields.name) = (CarryGen.addedKey, "a")
        } else {
            fields.key = original.key.replacingOccurrences(of: "testBag", with: "testExtra")
            fields.name = "testExtra"
        }
        return fields.record
    }

    /// `draft` with the first record `target` names changed by `change`.
    private func edit(
        _ target: CoverageCarryTarget,
        in draft: inout Draft,
        change: (inout CarryRecords.Fields) -> Void
    ) {
        guard let index = draft.records.firstIndex(where: target.matches) else {
            return
        }
        var fields = CarryRecords.Fields(draft.records[index])
        change(&fields)
        draft.records[index] = fields.record
    }

    /// H as `draft` leaves it.
    private func heldCoverage(of draft: Draft) -> HeldCoverage {
        let run = held.run
        return HeldCoverage(
            git: GitState(
                commit: draft.heldCommit,
                branch: held.git.branch,
                isDirty: draft.heldDirty,
                dirtyHash: draft.heldHash,
                packagePath: held.git.packagePath
            ),
            run: CollectorRunInfo(
                name: run.name,
                state: run.state,
                reason: run.reason,
                version: run.version,
                identity: run.identity,
                identityLabel: run.identityLabel,
                options: draft.heldOptions,
                durationMilliseconds: run.durationMilliseconds
            ),
            coverage: StoredCoverage(
                collectedAt: held.coverage.collectedAt,
                report: Self.coverage(held.coverage.report, records: draft.heldRecords)
            ),
            warnings: held.warnings,
            spans: held.spans
        )
    }

    /// S as `draft` leaves it.
    private func rescan(of draft: Draft) -> ScannedSnapshot {
        let old = scan.report
        var report = CarryRecords.report(old, records: draft.records, types: draft.types, files: old.files)
        if draft.findings.isEmpty == false {
            report = report.with(findings: draft.findings, of: Self.findingTool)
        }
        let git = scan.info.git
        let info = SnapshotInfo(
            package: scan.info.package,
            git: GitState(
                commit: draft.scanCommit,
                branch: git.branch,
                isDirty: draft.scanDirty,
                dirtyHash: draft.scanHash,
                packagePath: git.packagePath
            ),
            date: scan.info.date,
            toolchain: scan.info.toolchain,
            collectors: scan.info.collectors
        )
        return ScannedSnapshot(info: draft.ownRun.map(info.with(run:)) ?? info, report: report)
    }
}
