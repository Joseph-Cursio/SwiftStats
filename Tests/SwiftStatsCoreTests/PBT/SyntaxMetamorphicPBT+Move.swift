//
//  SyntaxMetamorphicPBT+Move.swift
//  SwiftStatsCoreTests
//
//  R2.7, `movingADeclarationKeepsTheBlock` (M7b PBT round 2, PR 2;
//  design-v2 §6's R2.7 card; surfaces B9 and, in part, J3): a drafted
//  package measured before and after one non-`private`, non-twin top-level
//  declaration moves to another file of its target
//  (`SyntaxModuleEditGen.moved`), and its shared check: positions aside
//  (K15: a type's `file` and `line`, an edge's first reference), the
//  block is the same, list by list in its stored order, read through
//  R2.6's rows (`+RenameChecks`) with no names mapped, but the warnings,
//  stored by file and line, in any order, each message with the positions
//  it spells left out; and the files follow the move: the moved
//  declaration's type, and each declared textually inside it, a local type
//  in a method of one of them included, goes from its old file to its new
//  one, and every other type keeps its file.
//  Its named examples are in `+MoveExamples`, its in-tree planted defects
//  in `+MoveDefects`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// A move's two files for one drafted declaration: the path of the
    /// file it is in before the move and after it.
    struct DeclarationFiles {
        /// Before the move.
        let from: String
        /// After it.
        let into: String
    }

    /// The key of the warnings among `moduleLists`' lists.
    static let warningList = "warnings"

    /// Whether `lhs` and `rhs` hold the same scalars: no two spellings of
    /// one NFC are taken as one file.
    static func scalarsEqual(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.elementsEqual(rhs.unicodeScalars)
    }

    /// Whether `moved`, measured after the move `edit` makes, is
    /// `original`, measured before it, positions aside, with its files
    /// following the move; records an issue for each clause that fails
    /// (`moveFailures`).
    static func checkMove(
        _ moved: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> Bool {
        let failures = moveFailures(moved, original: original, edit: edit)
        failures.forEach { Issue.record(Comment(rawValue: $0)) }
        return failures.isEmpty
    }

    /// The clauses of `checkMove`'s law that `moved` fails against
    /// `original`, each as its issue says it; empty when the law holds.
    static func moveFailures(
        _ moved: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> [String] {
        let (old, new) = (original.report, moved.report)
        var failures: [String] = []
        let compare = { (what: String, expected: [String], found: [String]) in
            guard expected.elementsEqual(found, by: scalarsEqual) == false else {
                return
            }
            let gone = expected.filter { row in found.contains { scalarsEqual($0, row) } == false }
            let came = found.filter { row in expected.contains { scalarsEqual($0, row) } == false }
            failures.append(
                "moved: \(what) differ: expected but missing \(gone); found but not expected \(came); else their order"
            )
        }
        let typeRow = { (type: SyntaxTypeValues) in row(type, map: nil) + field + String(describing: type.cycle) }
        let edgeRow = { (edge: SyntaxTypeEdge) in row(edge, map: nil) }
        let cycleRow = { (cycle: SyntaxCouplingReport.TypeCycle) in
            ([String(cycle.number)] + cycle.members.map { row($0, map: nil) }).joined(separator: field)
        }
        compare("the types", old.types.map(typeRow), new.types.map(typeRow))
        compare("the edges", old.typeEdges.map(edgeRow), new.typeEdges.map(edgeRow))
        compare("the cycles", old.typeCycles.map(cycleRow), new.typeCycles.map(cycleRow))
        var (oldLists, newLists) = (moduleLists(original, map: nil), moduleLists(moved, map: nil))
        oldLists[warningList] = positionsAside(original.warnings)
        newLists[warningList] = positionsAside(moved.warnings)
        for (what, rows) in oldLists.sorted(by: { $0.key < $1.key }) {
            compare("the \(what)", rows, newLists[what] ?? [])
        }
        return failures + fileFailures(new, original: old, edit: edit)
    }

    /// The messages of `warnings`, in NFC, each position a message spells
    /// (a package file's path, and the line after it) written
    /// `<position>`, since a move changes them and the law leaves
    /// positions out (K15); sorted by their scalars.
    static func positionsAside(_ warnings: [ScanWarning]) -> [String] {
        warnings.map { warning in
            SyntaxRenameMap.nfc(
                warning.message.replacing(/(Sources|Tests)\/[^\s:]+\.swift(:[0-9]+)?/, with: "<position>")
            )
        }
        .sorted(by: scalarsPrecede)
    }

    /// Each held slot and each placed local type of `edit`'s draft, by its
    /// target's name and, joined by `field`, a slot's path or the head of
    /// the function a local type is in (`func local<number>()`, one per
    /// local type), with the paths of the files its declaration is in
    /// before and after the move, as the rendering reports its line.
    static func declarationFiles(_ edit: SyntaxModuleEdit) -> [String: DeclarationFiles] {
        let (before, after) = (edit.draft.lines, edit.edited.lines)
        let slots = edit.draft.resolved.map { place, slot in (SyntaxModuleRendering.Mark.slot(place), slot.path) }
        let locals = edit.draft.placedLocals.indices.map { index in
            (SyntaxModuleRendering.Mark.local(index), "func local\(index)()")
        }
        var files: [String: DeclarationFiles] = [:]
        for (mark, name) in slots + locals {
            guard let from = before[mark], let into = after[mark] else {
                continue
            }
            let key = SyntaxModuleDraft.targetNames[from.target] + field + name
            files[key] = DeclarationFiles(from: edit.draft.path(of: from), into: edit.edited.path(of: into))
        }
        return files
    }

    /// `type`'s key among `declarationFiles`: its module with its path, or,
    /// for a local type, with the function its `localTo` names.
    static func declarationKey(_ type: SyntaxTypeIdentity) -> String {
        let function = type.localTo.firstMatch(of: /func local[0-9]+\(\)/).map { String($0.output) }
        return type.module + field + (function ?? (type.localTo.isEmpty ? type.typePath : type.localTo))
    }

    /// The clause `new`'s files fail against `old`'s, unless each type
    /// whose declaration the move takes (`declarationFiles`), a local type
    /// in a method of a moving one included, was in its old file and is in
    /// its new one, every other type is in its old file, and each local
    /// type is one the draft places; empty when all are.
    static func fileFailures(
        _ new: SyntaxCouplingReport,
        original old: SyntaxCouplingReport,
        edit: SyntaxModuleEdit
    ) -> [String] {
        let declared = declarationFiles(edit)
        var fileOf: [String: String] = [:]
        for type in new.types {
            fileOf[row(type.identity, map: nil)] = type.file
        }
        let wrong = old.types.compactMap { type -> String? in
            guard let found = fileOf[row(type.identity, map: nil)] else {
                return nil
            }
            let files = type.kindClass == .nominal ? declared[declarationKey(type.identity)] : nil
            let expected: String?
            if let files, scalarsEqual(files.from, files.into) == false {
                expected = scalarsEqual(type.file, files.from) ? files.into : nil
            } else {
                expected = files == nil && type.localTo.isEmpty == false ? nil : type.file
            }
            if let expected, scalarsEqual(expected, found) {
                return nil
            }
            let moving = files.map { "declared in \($0.from), then \($0.into)" } ?? "no slot or local of the draft"
            let local = type.localTo.isEmpty ? "" : " in \(type.localTo)"
            return "\(type.module).\(type.typePath)\(local) (\(moving)): \(type.file) -> \(found)"
        }
        return wrong.isEmpty ? [] : ["moved: the types' files don't follow the move: \(wrong)"]
    }

    /// Invariant: moving a drafted package's non-`private`, non-twin
    /// top-level declaration to another file of its target, a move whose
    /// family neither names nor is named by a `private` family, keeps its
    /// `syntaxCoupling` block, positions aside: the same types with the
    /// same identities, values and cycle numbers, the same edges, cycles,
    /// import pairs and unresolved extensions, each list in the same
    /// order, the same module values, and the same warnings in any order
    /// (the positions a warning's message spells aside); and the moved
    /// type, with each type declared inside it, a local type in a method
    /// of one of them included, has its new file, while every other type
    /// keeps its own.
    /// Why it holds: M7b design §3.6 (a non-file-scoped type's identity
    /// has `typeFile` `''`, so no part of it names a file), §3.3
    /// (SwiftCodeMetrics folds every extension of a module-declared type
    /// into that type, wherever each is, and a fact joins the extension
    /// record in its own file),
    /// §2.3–§2.5 (values and the stored orders come from the syntax and
    /// the identities, not from positions) and §1.3 (the walk's order is
    /// fixed); Spec §2.2 (SwiftCodeMetrics keys a type with no file unless
    /// it is `private` or `fileprivate`).
    /// Why it might not: a `private` type, one a `private` family names or
    /// that names one, and a twin (merged by walk order, §3.2) are refused
    /// by the move's vetting (`SyntaxModuleEditGen.moveRefusal`), since
    /// such a move can change the block; a type declared in an extension
    /// of the moved one, and an extension member's extension, stay in
    /// their files, so a move can part a type from such an extension or
    /// bring it to one.
    /// Oracle: metamorphic (the same package measured before and after the
    /// move; the files a move changes read from the rendering's own line
    /// reports, `SyntaxModuleDraft.lines`); shares: only the block's
    /// stored fields, a type identity's five among them, as R2.6's rows
    /// read them (no comparator or identity rule of SwiftStats'); planted
    /// defects: `typeFile` set for every top-level type (meta-test),
    /// extension facts joined only within the type's file (meta-test),
    /// round 1's walk file order dropped (equivalent here:
    /// `TargetResolver` already sorts each target's files by NFC, and R2.7
    /// never reorders them).
    /// Tier: Strict (stop-ship).
    @Test(
        "a move of a declaration to another file of its target keeps the block, positions aside",
        .timeLimit(PBTBudget.timeLimit)
    )
    func movingADeclarationKeepsTheBlock() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.moveRuns), input: SyntaxModuleEditGen.moved) { edit in
            PBTTrace.note(edit)
            edit.labels.forEach(tally.fire)
            guard let original = Self.measured(edit.draft, names: edit.before),
                  let moved = Self.measured(edit.edited, names: edit.names) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            let failures = Self.moveFailures(moved.coupling, original: original.coupling, edit: edit)
            failures.forEach { Issue.record(Comment(rawValue: $0)) }
            if failures.isEmpty == false {
                // The clauses too: a time limit that runs out while
                // shrinking suppresses these issues (`PBTTrace`).
                PBTTrace.firstFailure(edit, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.moveAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
