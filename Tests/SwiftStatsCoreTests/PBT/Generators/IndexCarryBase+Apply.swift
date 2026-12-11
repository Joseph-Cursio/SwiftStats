//
//  IndexCarryBase+Apply.swift
//  SwiftStatsCoreTests
//
//  The index catalogue's perturbations applied to a base (design §5.1):
//  each edits one field of the held results H or of the rescan S, and
//  edits of one field by two perturbations of a set touch disjoint parts
//  (each git state is worked out from the perturbations of it applied,
//  whatever their order; each option of H's runs has at most one
//  perturbation; each field of a record of S's has at most one; each type
//  and each file's scan record has at most one; the family references and
//  family-type references are added to; S's own build is failed when a set
//  fails it, whatever else skips it, and skipped as asked for when a set
//  skips it so, whatever backfill skips it; a reader failed or skipped is applied
//  last, whatever else edits its block or options, and failed when a set
//  both fails and skips it; the records added, the types added and the
//  family references added are put in order of key, file and name, and
//  family), so the order a set is
//  applied in changes nothing: H and S come out the same, which the walk
//  checks. S's report is rebuilt with its records, types and files as the
//  perturbations leave them, everything else kept (`CarryRecords`).
//

import Foundation
@testable import SwiftStatsCore

extension IndexCarryBase {
    /// The held results and the rescan as perturbations leave them.
    struct Perturbed {
        /// The held results.
        let held: HeldIndex
        /// The rescan.
        let scan: ScannedSnapshot
    }

    /// What the perturbations edit.
    private struct Draft {
        /// The perturbations of either git state applied.
        var gitEdits: Set<CarryGen.IndexPerturbation> = []
        /// The options of each of H's runs, by collector.
        var options: [String: [String]]
        /// H's readers that failed.
        var failed: Set<String> = []
        /// H's readers that were skipped.
        var skipped: Set<String> = []
        /// The family references added to H's index.
        var familyReferences: [IndexFamilyReference] = []
        /// The family-type references added to H's index.
        var familyTypeReferences: [IndexFamilyTypeReference] = []
        /// Whether H's `swiftc` finding says something else.
        var findingChanged = false
        /// Whether H's index gives `open()` another USR.
        var usrChanged = false
        /// Whether H's index lacks `Shapes.swift`'s hash.
        var hashMissing = false
        /// S's records.
        var records: [FunctionRecord]
        /// The records S gains.
        var added: [FunctionRecord] = []
        /// S's types.
        var types: [TypeRecord]
        /// The types S gains.
        var addedTypes: [TypeRecord] = []
        /// S's files.
        var files: [FileRecord]
        /// The findings S gains.
        var findings: [Finding] = []
        /// S's own build, when a perturbation sets it.
        var ownRun: CollectorRunInfo?
    }

    /// H and S with `perturbations` applied, in order.
    func applying(_ perturbations: [CarryGen.IndexPerturbation]) -> Perturbed {
        var draft = Draft(
            options: Dictionary(held.runs.map { ($0.name, $0.options) }) { first, _ in first },
            records: scan.report.records,
            types: scan.report.types,
            files: scan.report.files
        )
        for perturbation in perturbations {
            apply(perturbation, to: &draft)
        }
        return Perturbed(held: heldResults(of: draft), scan: rescan(of: draft))
    }

    /// For each compared perturbation of `input` on this base, the case of
    /// it and `input`'s ignored perturbations, in `input`'s order, and H
    /// and S as they leave them.
    func alone(_ input: IndexCarryCase) -> [(IndexCarryCase, Perturbed)] {
        let ignored = input.ignored(in: self)
        return input.perturbations.filter { ignored.contains($0) == false }.map { perturbation in
            let kept = input.perturbations.filter { $0 == perturbation || ignored.contains($0) }
            return (IndexCarryCase(tree: input.tree, perturbations: kept), applying(kept))
        }
    }

    /// `draft` with `perturbation` applied.
    private func apply(_ perturbation: CarryGen.IndexPerturbation, to draft: inout Draft) {
        guard applyOption(perturbation, to: &draft) == false, applyHeld(perturbation, to: &draft) == false,
              applyState(perturbation, to: &draft) == false, applyTypeOrFile(perturbation, to: &draft) == false else {
            return
        }
        switch perturbation {
        case .lateRecordAdded, .recordAdded, .testRecordAdded:
            draft.added.append(added(by: perturbation))

        case .recordGone:
            draft.records.removeAll(where: IndexCarryTarget.two.matches)

        case .scanFindingAdded:
            draft.findings.append(Self.lintFinding)

        case .ownBuildFailed:
            draft.ownRun = Self.failedRun

        case .ownBuildSkipped:
            draft.ownRun = draft.ownRun == nil || draft.ownRun == Self.backfillRun ? Self.skippedRun : draft.ownRun

        case .ownBuildBackfill:
            draft.ownRun = draft.ownRun ?? Self.backfillRun

        default:
            editRecord(perturbation, in: &draft)
        }
    }

    /// `draft` with `perturbation` applied when it edits an option of one
    /// of H's runs (a rule, `CarryGen.indexRules`, or the index's
    /// `reader:`); whether it does. A rule the perturbation drops
    /// (`isMissing`) leaves no option of its lead.
    private func applyOption(_ perturbation: CarryGen.IndexPerturbation, to draft: inout Draft) -> Bool {
        let isReader = perturbation == .readerOptionChanged
        let reader = isReader ? (collector: IndexAdapter.name, lead: "reader:") : nil
        guard let edit = perturbation.rule.map({ (collector: $0.collector, lead: $0.lead) }) ?? reader else {
            return false
        }
        let options = draft.options[edit.collector] ?? []
        if perturbation.rule?.isMissing == true {
            draft.options[edit.collector] = options.filter { $0.hasPrefix(edit.lead + " ") == false }
            return true
        }
        let value = isReader ? Self.otherReader : Self.olderRule
        draft.options[edit.collector] = Self.replacing(edit.lead + " ", in: options, with: value)
        return true
    }

    /// `draft` with `perturbation` applied when it edits H's results or
    /// readers; whether it does.
    private func applyHeld(_ perturbation: CarryGen.IndexPerturbation, to draft: inout Draft) -> Bool {
        switch perturbation {
        case .familyGone, .familyKept:
            let family = perturbation == .familyGone ? Self.vanishedFamily : IndexCarryTarget.gamma.key
            let from = perturbation == .familyGone ? IndexCarryTarget.open.key : family
            draft.familyReferences.append(IndexFamilyReference(fromFamily: from, toFamily: family, via: .direct))

        case .fromFamilyGone:
            let reference = IndexFamilyReference(
                fromFamily: Self.departedFamily,
                toFamily: IndexCarryTarget.open.key,
                via: .direct
            )
            draft.familyReferences.append(reference)

        case .typeFamilyGone:
            draft.familyTypeReferences.append(
                IndexFamilyTypeReference(family: Self.absentFamily, module: "Lib", typePath: "Box", typeFile: nil)
            )

        case .heldFindingChanged:
            draft.findingChanged = true

        case .heldUSRChanged:
            draft.usrChanged = true

        case .heldHashMissing:
            draft.hashMissing = true

        case .indexFailed, .peripheryFailed:
            draft.failed.insert(perturbation == .indexFailed ? IndexAdapter.name : PeripheryAdapter.name)

        case .indexSkipped, .peripherySkipped:
            draft.skipped.insert(perturbation == .indexSkipped ? IndexAdapter.name : PeripheryAdapter.name)

        default:
            return false
        }
        return true
    }

    /// `draft` with `perturbation` applied when it edits either git state;
    /// whether it does. The git states are worked out once every
    /// perturbation is applied (`heldGit(by:)`, `scanGit(by:)`).
    private func applyState(_ perturbation: CarryGen.IndexPerturbation, to draft: inout Draft) -> Bool {
        guard [.heldOutsideGit, .otherChanges, .scanOutsideGit, .treeFlipped].contains(perturbation) else {
            return false
        }
        draft.gitEdits.insert(perturbation)
        return true
    }

    /// H's git state once `edits` are made: outside git when it was
    /// scanned so, else the base's.
    private func heldGit(by edits: Set<CarryGen.IndexPerturbation>) -> GitState {
        let git = held.git
        guard edits.contains(.heldOutsideGit) else {
            return git
        }
        return GitState(commit: nil, branch: git.branch, isDirty: false, dirtyHash: nil, packagePath: git.packagePath)
    }

    /// S's git state once `edits` are made: outside git when it was
    /// scanned so; else its changes hashed `otherHash` when they are, else
    /// its tree flipped when it is, else the base's. Each differs from H's.
    private func scanGit(by edits: Set<CarryGen.IndexPerturbation>) -> GitState {
        let git = scan.info.git
        let state = { (commit: String?, hash: String?) in
            GitState(
                commit: commit,
                branch: git.branch,
                isDirty: hash != nil,
                dirtyHash: hash,
                packagePath: git.packagePath
            )
        }
        if edits.contains(.scanOutsideGit) {
            return state(nil, nil)
        }
        if edits.contains(.otherChanges) {
            return state(git.commit, Self.otherHash)
        }
        if edits.contains(.treeFlipped) {
            return state(git.commit, tree == .clean ? Self.flippedHash : nil)
        }
        return git
    }

    /// `draft` with `perturbation` applied when it edits S's types or
    /// files; whether it does.
    private func applyTypeOrFile(_ perturbation: CarryGen.IndexPerturbation, to draft: inout Draft) -> Bool {
        switch perturbation {
        case .typeAdded, .typeAddedEarlier:
            let types = scan.report.types
            let box = types.first { $0.name == "Box" } ?? types[0]
            draft.addedTypes.append(Self.extra(copying: box, by: perturbation))

        case .typeGone, .typeGoneLater:
            draft.types.removeAll { $0.name == CarryGen.typeNames[perturbation] }

        case .typeMetricsChanged:
            draft.types = draft.types.map { $0.name == "Hidden" ? Self.measuredAgain($0) : $0 }

        case .typeRefiled:
            draft.types = draft.types.map { $0.name == "Hidden" ? Self.refiled($0) : $0 }

        case .typeMoved:
            draft.types = draft.types.map { $0.name == "Box" ? CarryRecords.moved($0) : $0 }

        case .fileAdded:
            draft.files.append(Self.scanned(Self.newFile))
            draft.files.sort { $0.path < $1.path }

        case .fileChanged, .fileLinesChanged:
            let path = perturbation.file
            let bytes = perturbation == .fileChanged
            draft.files = draft.files.map { $0.path == path ? Self.changed($0, bytes: bytes) : $0 }

        case .blankUnscanned, .fileUnscanned:
            let path = perturbation.file
            draft.files.removeAll { $0.path == path }

        default:
            return false
        }
        return true
    }

    /// `draft` with the record `perturbation` edits edited.
    private func editRecord(_ perturbation: CarryGen.IndexPerturbation, in draft: inout Draft) {
        guard let target = perturbation.target, let index = draft.records.firstIndex(where: target.matches) else {
            return
        }
        let record = draft.records[index]
        let isSpan = perturbation.field == .span
        draft.records[index] = isSpan ? Self.respanned(record, by: perturbation) : Self.edited(record, by: perturbation)
    }

    /// The record `perturbation` adds: a copy of `alpha()` keyed
    /// `addedKey`, of `two()` keyed `lateKey`, or of `testOne()` keyed
    /// `testAddedKey`, below the record it copies.
    private func added(by perturbation: CarryGen.IndexPerturbation) -> FunctionRecord {
        let templates: [CarryGen.IndexPerturbation: IndexCarryTarget] = [
            .recordAdded: .alpha, .lateRecordAdded: .two, .testRecordAdded: .testOne
        ]
        let template = templates[perturbation] ?? .alpha
        guard let original = scan.report.records.first(where: template.matches) else {
            return scan.report.records[0]
        }
        var fields = CarryRecords.Fields(original)
        let below = original.range.end.line - original.range.start.line + Self.copyGap
        fields.range = CarryRecords.shifted(original.range, lines: below, columns: 0)
        fields.key = Self.addedKeys[perturbation] ?? original.key
        fields.name = Self.addedNames[perturbation] ?? original.name
        return fields.record
    }

    /// H as `draft` leaves it: its git state, its runs' options and
    /// readers failed or skipped, its index block edited (gone when the
    /// index failed or was skipped), its dead-code block (gone when
    /// periphery failed or was skipped), its findings, and its files'
    /// hashes, the index's when it ran, else the stored scan's.
    private func heldResults(of draft: Draft) -> HeldIndex {
        let gone = draft.failed.union(draft.skipped)
        let index = gone.contains(IndexAdapter.name) ? nil : held.index.map { index in
            Self.edited(
                index,
                references: draft.familyReferences,
                typeReferences: draft.familyTypeReferences,
                usrChanged: draft.usrChanged,
                hashMissing: draft.hashMissing
            )
        }
        let hashes = index?.files.map { ($0.path, $0.sha256) }
            ?? heldSnapshot.report.files.map { ($0.path, Optional($0.sha256)) }
        let findings = held.findings.map { finding in
            draft.findingChanged ? Self.saying(Self.otherMessage, finding) : finding
        }
        let run = { (old: CollectorRunInfo) in
            Self.run(
                old,
                options: draft.options[old.name] ?? old.options,
                failed: draft.failed.contains(old.name),
                skipped: draft.skipped.contains(old.name)
            )
        }
        return HeldIndex(
            git: heldGit(by: draft.gitEdits),
            build: run(held.build),
            readers: held.readers.map(run),
            collectedAt: held.collectedAt,
            buildReport: held.buildReport,
            typeCheckTotals: held.typeCheckTotals,
            index: index,
            deadCode: gone.contains(PeripheryAdapter.name) ? nil : held.deadCode,
            findings: findings,
            warnings: held.warnings,
            records: held.records,
            types: held.types,
            files: Dictionary(hashes) { first, _ in first }
        )
    }

    /// S as `draft` leaves it.
    private func rescan(of draft: Draft) -> ScannedSnapshot {
        let old = scan.report
        let records = draft.records + draft.added.sorted { $0.key < $1.key }
        // The added types follow S's in an order not by file: the scan's full
        // check before the build (`SnapshotWorkspace.fullIndexCheck`) hands
        // the refusal its measured types, which run target by target, not
        // by path, so the refusal can't count on its types' order.
        let types = draft.types + draft.addedTypes.sorted { ($0.file, $0.name) > ($1.file, $1.name) }
        var report = CarryRecords.report(old, records: records, types: types, files: draft.files)
        if draft.findings.isEmpty == false {
            report = report.with(findings: draft.findings, of: Self.lintFinding.tool)
        }
        let info = SnapshotInfo(
            package: scan.info.package,
            git: scanGit(by: draft.gitEdits),
            date: scan.info.date,
            toolchain: scan.info.toolchain,
            collectors: scan.info.collectors
        )
        return ScannedSnapshot(info: draft.ownRun.map(info.with(run:)) ?? info, report: report)
    }
}
