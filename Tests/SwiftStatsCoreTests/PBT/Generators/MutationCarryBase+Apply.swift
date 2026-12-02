//
//  MutationCarryBase+Apply.swift
//  SwiftStatsCoreTests
//
//  The mutation catalogue's perturbations applied to a base (design §5.1):
//  each edits one field of the held results H or of the rescan S, and
//  edits of one field by two perturbations of a set touch disjoint parts
//  (a commit and a tree are separate fields; each record of S's has at
//  most one compared perturbation, and the other of it changes columns;
//  each file of S's has at most one perturbation; S's own run is failed
//  when a set fails it, whatever else skips it, and skipped as asked for
//  when a set skips it so, whatever backfill skips it; H's mutants are edited by
//  held-side commands alone), so the order a set is
//  applied in changes no check's outcome. S's report is rebuilt with its
//  records and files as the perturbations leave them, everything else
//  kept (`CarryRecords`).
//

import Foundation
@testable import SwiftStatsCore

extension MutationCarryBase {
    /// The held results and the rescan as perturbations leave them.
    struct Perturbed {
        /// The held results.
        let held: HeldMutation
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
        /// H's SwiftMutator run's options.
        var heldOptions: [String]
        /// S's commit.
        var scanCommit: String?
        /// Whether S's tree was dirty.
        var scanDirty: Bool
        /// S's hash of its changes.
        var scanHash: String?
        /// S's records.
        var records: [FunctionRecord]
        /// S's files.
        var files: [FileRecord]
        /// S's own SwiftMutator run, when a perturbation sets it.
        var ownRun: CollectorRunInfo?
    }

    /// The own SwiftMutator run `ownRunFailed` gives S: asked for, and
    /// failed.
    static let failedRun = MutationCarrySamples.ended(.failed, reason: "the control run failed (tests failing)")
    /// The own SwiftMutator run `ownRunSkipped` gives S: asked for, and
    /// skipped, as a run whose tool can't be found is.
    static let skippedRun = MutationCarrySamples.ended(
        .skipped,
        reason: "`\(MutationAdapter.name)` not found on PATH; set collectors.\(MutationAdapter.name).path"
    )
    /// The own SwiftMutator run `ownRunBackfill` gives S: skipped by a
    /// backfill without tools, which didn't ask for it.
    static let backfillRun = MutationCarrySamples.ended(.skipped, reason: SnapshotWorkspace.backfillToolSkipReason)
    /// The rule text `mapRuleChanged` gives H.
    static let olderRule = "an older rule"
    /// The hash `otherChanges` gives S's changes.
    static let otherHash = "bbb"
    /// The hash `treeFlipped` gives S's changes on a clean base.
    static let flippedHash = "flip"
    /// The file `recordRefiled` moves a record to.
    static let otherFile = "Sources/Probe/Helpers.swift"
    /// The lines between a copied record and the record it copies.
    static let copyGap = 2

    /// `options` with each option starting `lead` given `value` after it.
    private static func replacing(_ lead: String, in options: [String], with value: String) -> [String] {
        options.map { $0.hasPrefix(lead) ? lead + value : $0 }
    }

    /// The file `path` scans, holding nothing: a line, hashed by its path.
    private static func scanned(_ path: String, module: String) -> FileRecord {
        FileRecord(
            path: path,
            module: module,
            lines: 1,
            strippedLines: 1,
            generated: false,
            sha256: ContentHash.sha256(Data(path.utf8))
        )
    }

    /// H and S with `perturbations` applied, in order.
    func applying(_ perturbations: [CarryGen.MutationPerturbation]) -> Perturbed {
        var draft = Draft(
            heldCommit: held.git.commit,
            heldDirty: held.git.isDirty,
            heldHash: held.git.dirtyHash,
            heldOptions: held.run.options,
            scanCommit: scan.info.git.commit,
            scanDirty: scan.info.git.isDirty,
            scanHash: scan.info.git.dirtyHash,
            records: scan.report.records,
            files: scan.report.files,
            ownRun: nil
        )
        for perturbation in perturbations {
            apply(perturbation, to: &draft)
        }
        return Perturbed(held: heldResults(of: draft, leftBy: perturbations), scan: rescan(of: draft))
    }

    /// For each compared perturbation of `input` on this base, the case of
    /// it and `input`'s ignored perturbations, in `input`'s order, and H
    /// and S as they leave them.
    func alone(_ input: MutationCarryCase) -> [(MutationCarryCase, Perturbed)] {
        let ignored = input.ignored(in: self)
        return input.perturbations.filter { ignored.contains($0) == false }.map { perturbation in
            let kept = input.perturbations.filter { $0 == perturbation || ignored.contains($0) }
            return (MutationCarryCase(tree: input.tree, perturbations: kept), applying(kept))
        }
    }

    /// `draft` with `perturbation` applied.
    private func apply(_ perturbation: CarryGen.MutationPerturbation, to draft: inout Draft) {
        guard applyState(perturbation, to: &draft) == false, applyFile(perturbation, to: &draft) == false else {
            return
        }
        switch perturbation {
        case .columnsMoved:
            edit(.doubled, in: &draft) { $0.range = CarryRecords.shifted($0.range, lines: 0, columns: 1) }

        case .ownRunFailed:
            draft.ownRun = Self.failedRun

        case .ownRunSkipped:
            draft.ownRun = draft.ownRun == nil || draft.ownRun == Self.backfillRun ? Self.skippedRun : draft.ownRun

        case .ownRunBackfill:
            draft.ownRun = draft.ownRun ?? Self.backfillRun

        case .lateRecordAdded, .recordAdded, .testRecordAdded:
            draft.records.append(added(by: perturbation))

        case .recordGone:
            draft.records.removeAll(where: MutationCarryTarget.neverCalled.matches)

        default:
            editRecord(perturbation, in: &draft)
        }
    }

    /// `draft` with `perturbation` applied when it edits H's options or
    /// either git state; whether it does. A held-side command's removals
    /// are applied when H is rebuilt.
    private func applyState(_ perturbation: CarryGen.MutationPerturbation, to draft: inout Draft) -> Bool {
        switch perturbation {
        case .heldOutsideGit:
            (draft.heldCommit, draft.heldDirty, draft.heldHash) = (nil, false, nil)

        case .excludedRowRemoved, .largeRowsRemoved, .secretRowRemoved:
            break

        case .mapRuleChanged:
            draft.heldOptions = Self.replacing("map: ", in: draft.heldOptions, with: Self.olderRule)

        case .otherChanges:
            (draft.scanDirty, draft.scanHash) = (true, Self.otherHash)

        case .otherOptionChanged:
            draft.heldOptions = Self.replacing("coverage: ", in: draft.heldOptions, with: "off")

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

    /// `draft` with `perturbation` applied when it edits S's files;
    /// whether it does.
    private func applyFile(_ perturbation: CarryGen.MutationPerturbation, to draft: inout Draft) -> Bool {
        guard let path = perturbation.file else {
            return false
        }
        switch perturbation {
        case .cafeChanged, .caffChanged, .fileChanged, .typedFileChanged, .unlinkedFileChanged:
            draft.files = draft.files.map { file in
                guard file.path == path else {
                    return file
                }
                let changed = ContentHash.sha256(Data((file.sha256 + " changed").utf8))
                return FileRecord(
                    path: file.path,
                    module: file.module,
                    lines: file.lines,
                    strippedLines: file.strippedLines,
                    generated: file.generated,
                    sha256: changed
                )
            }

        case .fileUnscanned:
            draft.files.removeAll { $0.path == path }

        case .droppedFileScanned:
            draft.files.append(Self.scanned(path, module: "Helper"))

        case .latinScanned, .unparsedScanned:
            draft.files.append(Self.scanned(path, module: "Probe"))

        default:
            return false
        }
        return true
    }

    /// `draft` with the record `perturbation` edits edited.
    private func editRecord(_ perturbation: CarryGen.MutationPerturbation, in draft: inout Draft) {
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

            case .recordMoved, .unnamedMoved:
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

            default:
                break
            }
        }
    }

    /// The record `perturbation` adds: a copy of `exeHelper(_:)` keyed
    /// `CarryGen.mutationAddedKey`, of `unlinked()` keyed
    /// `CarryGen.mutationLateKey`, or of `addsAndDoubles()` named
    /// `testExtra()`, below the record it copies.
    private func added(by perturbation: CarryGen.MutationPerturbation) -> FunctionRecord {
        let templates: [CarryGen.MutationPerturbation: MutationCarryTarget] = [
            .recordAdded: .exeHelper, .lateRecordAdded: .unlinked
        ]
        let template = templates[perturbation] ?? .addsAndDoubles
        guard let original = scan.report.records.first(where: template.matches) else {
            return scan.report.records[0]
        }
        var fields = CarryRecords.Fields(original)
        let below = original.range.end.line - original.range.start.line + Self.copyGap
        fields.range = CarryRecords.shifted(original.range, lines: below, columns: 0)
        if perturbation == .recordAdded {
            (fields.key, fields.name) = (CarryGen.mutationAddedKey, "a")
        } else if perturbation == .lateRecordAdded {
            (fields.key, fields.name) = (CarryGen.mutationLateKey, "z")
        } else {
            fields.key = original.key.replacingOccurrences(of: "addsAndDoubles", with: "testExtra")
            fields.name = "testExtra"
        }
        return fields.record
    }

    /// `draft` with the first record `target` names changed by `change`.
    private func edit(
        _ target: MutationCarryTarget,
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

    /// H as `draft` leaves it, its mutants those `perturbations`' held-side
    /// commands leave, its records and counts worked out from them.
    private func heldResults(of draft: Draft, leftBy perturbations: [CarryGen.MutationPerturbation]) -> HeldMutation {
        let run = held.run
        return HeldMutation(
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
            results: left(by: perturbations).results,
            warnings: held.warnings,
            spans: held.spans
        )
    }

    /// S as `draft` leaves it.
    private func rescan(of draft: Draft) -> ScannedSnapshot {
        let old = scan.report
        let report = CarryRecords.report(old, records: draft.records, types: old.types, files: draft.files)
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
