//
//  SyntaxMetamorphicPBT+Additions.swift
//  SwiftStatsCoreTests
//
//  R2.8, `unrelatedAdditionsChangeNothingOld` (M7b PBT round 2, PR 2;
//  design-v2 §6's R2.8 card; surface B8): a drafted package measured before
//  and after one to three fresh types naming only each other are added to
//  it, in a fresh file of a target it has or in a fresh target, `Delta`,
//  with no import (`SyntaxModuleEditGen.freshAdded`), and its shared
//  check. With the fresh types, the edges at them, their cycle and the
//  fresh target taken out, the block is the one before, list by list in
//  its stored order, read through R2.6's rows (`+RenameChecks`) with no
//  names mapped and positions aside (K15); what was taken out is exactly
//  what the edit added; and each type's `cycle` is the new number of its
//  own cycle, so numbers may shift but not part from their members. Its
//  named examples are in `+AdditionExamples`, its in-tree planted defects
//  in `+AdditionDefects`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// The rows of the identities `edit`'s fresh types must have, in
    /// identity order: each a nominal type of the fresh target or of the
    /// target gaining the fresh file, by its name alone, neither
    /// file-scoped nor local.
    static func freshRows(_ edit: SyntaxModuleEdit) -> [String] {
        guard let fresh = edit.edited.fresh else {
            return []
        }
        let module = fresh.newTarget ? SyntaxModuleDraft.freshTargetName : SyntaxModuleDraft.targetNames[fresh.module]
        return fresh.kinds.indices.map { place in
            [module, SyntaxModuleDraft.freshName(place), "", "nominal", ""].joined(separator: field)
        }
    }

    /// Whether `added`, measured after the unrelated addition `edit`
    /// makes, is `original`, measured before it, with exactly the fresh
    /// types added, cycle numbers aside where the fresh cycle shifts them;
    /// records an issue for each clause that fails (`additionFailures`).
    static func checkAddition(
        _ added: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> Bool {
        let failures = additionFailures(added, original: original, edit: edit)
        failures.forEach { Issue.record(Comment(rawValue: $0)) }
        return failures.isEmpty
    }

    /// The clauses of `checkAddition`'s law that `added` fails against
    /// `original`, each as its issue says it; empty when the law holds.
    static func additionFailures(
        _ added: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> [String] {
        let (old, new) = (original.report, added.report)
        let fresh = freshRows(edit)
        let isFresh = { (identity: SyntaxTypeIdentity) in fresh.contains(row(identity, map: nil)) }
        let touchesFresh = { (edge: SyntaxTypeEdge) in isFresh(edge.source) || isFresh(edge.target) }
        let links = (edit.edited.fresh?.links ?? []).map { link in fresh[link.source] + field + fresh[link.target] }
        let freshEdges = new.typeEdges.filter(touchesFresh).map { edge in
            row(edge.source, map: nil) + field + row(edge.target, map: nil)
        }
        let cycles = new.typeCycles.map(memberRows)
        let freshCycles = cycles.filter { $0.contains(where: fresh.contains) }.map { $0.joined(separator: ", ") }
        let closed = edit.edited.fresh?.closed == true ? [fresh.joined(separator: ", ")] : []

        var failures = difference(
            "the old types",
            expected: old.types.map { row($0, map: nil) },
            found: new.types.filter { isFresh($0.identity) == false }.map { row($0, map: nil) }
        )
        failures += difference(
            "the fresh types",
            expected: fresh,
            found: new.types.map { row($0.identity, map: nil) }.filter(fresh.contains)
        )
        failures += difference(
            "the edges between old types",
            expected: old.typeEdges.map { row($0, map: nil) },
            found: new.typeEdges.filter { touchesFresh($0) == false }.map { row($0, map: nil) }
        )
        failures += difference("the edges at a fresh type", expected: links, found: freshEdges)
        failures += difference(
            "the old cycles' members",
            expected: old.typeCycles.map { memberRows($0).joined(separator: ", ") },
            found: cycles.filter { $0.contains(where: fresh.contains) == false }.map { $0.joined(separator: ", ") }
        )
        failures += difference("the fresh cycle's members", expected: closed, found: freshCycles)
        return failures + moduleFailures(added, original: original, edit: edit)
            + numberFailures(new, original: old, fresh: fresh)
    }

    /// The members of `cycle`, as their identities' rows, in its order.
    static func memberRows(_ cycle: SyntaxCouplingReport.TypeCycle) -> [String] {
        cycle.members.map { row($0, map: nil) }
    }

    /// The clause that `found`, the rows of `what` after an addition,
    /// fails unless it is `expected`, row by row in order; empty when it
    /// is.
    static func difference(_ what: String, expected: [String], found: [String]) -> [String] {
        guard expected != found else {
            return []
        }
        let gone = expected.filter { found.contains($0) == false }
        let came = found.filter { expected.contains($0) == false }
        return ["added: \(what) differ: expected but missing \(gone); found but not expected \(came); else their order"]
    }

    /// The clauses `added`'s module-level lists fail: the import pairs,
    /// unresolved extensions and warnings as `original`'s, in its stored
    /// order, old targets' module values as its own, and module values for
    /// no other target but the fresh one, when `edit` adds one; empty when
    /// they hold.
    static func moduleFailures(
        _ added: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> [String] {
        let oldTargets = added.moduleValues.filter { original.moduleValues[$0.key] != nil }
        let kept = SyntaxCouplingBuilder.Built(
            report: added.report,
            moduleValues: oldTargets,
            warnings: added.warnings
        )
        let (oldLists, newLists) = (moduleLists(original, map: nil), moduleLists(kept, map: nil))
        let failures = oldLists.sorted { $0.key < $1.key }.flatMap { what, rows in
            difference("the \(what)", expected: rows, found: newLists[what] ?? [])
        }
        let targets = added.moduleValues.keys.filter { oldTargets[$0] == nil }.sorted()
        let freshTargets = edit.edited.fresh?.newTarget == true ? [SyntaxModuleDraft.freshTargetName] : []
        return failures + difference("the targets given module values", expected: freshTargets, found: targets)
    }

    /// The clause `new`'s cycle numbers fail unless each old type's
    /// `cycle` is the number `new` gives the cycle whose members are those
    /// `old` lists under the type's old number, and each of the `fresh`
    /// types' is the fresh cycle's number, nil where there is no such
    /// cycle; empty when all are.
    static func numberFailures(
        _ new: SyntaxCouplingReport,
        original old: SyntaxCouplingReport,
        fresh: [String]
    ) -> [String] {
        let numberOf = Dictionary(new.typeCycles.map { (memberRows($0), $0.number) }) { first, _ in first }
        let membersOf = Dictionary(old.typeCycles.map { ($0.number, memberRows($0)) }) { first, _ in first }
        var expected: [String: Int] = [:]
        for type in old.types {
            expected[row(type.identity, map: nil)] = type.cycle.flatMap { membersOf[$0] }.flatMap { numberOf[$0] }
        }
        for type in fresh {
            expected[type] = numberOf[fresh]
        }
        let wrong = new.types.compactMap { type -> String? in
            let wanted = expected[row(type.identity, map: nil)]
            return type.cycle == wanted ? nil : "\(type.module).\(type.typePath): \(String(describing: type.cycle)), "
                + "not \(String(describing: wanted))"
        }
        return wrong.isEmpty ? [] : ["added: types' cycle numbers aren't those of their own cycles: \(wrong)"]
    }

    /// Invariant: adding one to three fresh types that name only each other
    /// to a drafted package, in a fresh file of one of its targets or in a
    /// fresh target, with no import, changes nothing in its
    /// `syntaxCoupling` block that was there before: every old type keeps
    /// its identity and values, every old edge its kinds and values, every
    /// old cycle its members, and the import pairs, unresolved extensions,
    /// warnings and old targets' module values are the same (positions left
    /// out), each stored list in its order; the new types, edges, cycle and
    /// target are exactly the fresh ones; and each type's `cycle` is the
    /// new number of the cycle it was in, so a number may shift but not
    /// what it stands for.
    /// Why it holds: M7b design §2.4 (edges and cycles never cross a
    /// target, and join only types that name one another), §3.6 (a type's
    /// identity is read from its own declaration), §2.5 (import pairs and
    /// module values come from `import` lines alone: a target that imports
    /// nothing and that nothing imports counts in no other's values); Spec
    /// §9.4, §10.2 and §10.3.
    /// Why it might not: cycles are numbered over the whole package,
    /// largest first, then by first member (§2.4), so a fresh cycle can
    /// come before an old one and shift its number, which the law allows;
    /// the fresh names and `Delta` are ones the package neither holds,
    /// spells nor imports (`SyntaxModuleEditGenTests`), since a fresh type
    /// that an old one's unresolved name spelled would resolve it.
    /// Oracle: metamorphic (the same package measured before and after the
    /// addition, the fresh types, their edges and their cycle known from
    /// the edit's own decisions, `SyntaxModuleDraft.Fresh`); shares: only
    /// the block's stored fields, a type identity's five among them, as
    /// R2.6's rows read them (no comparator or identity rule of
    /// SwiftStats'); planted defects: cycle members read by number (each
    /// type numbered from the list before it was ordered (meta-test), or
    /// by its number before the addition), `cePackage` counting every
    /// package target (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "an unrelated addition changes no old type, edge, cycle, pair or module value, and adds only its own types",
        .timeLimit(PBTBudget.timeLimit)
    )
    func unrelatedAdditionsChangeNothingOld() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.additionRuns), input: SyntaxModuleEditGen.freshAdded) { edit in
            PBTTrace.note(edit)
            edit.labels.forEach(tally.fire)
            guard let original = Self.measured(edit.draft, names: edit.before),
                  let added = Self.measured(edit.edited, names: edit.names) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            let failures = Self.additionFailures(added.coupling, original: original.coupling, edit: edit)
            failures.forEach { Issue.record(Comment(rawValue: $0)) }
            if failures.isEmpty == false {
                // The clauses too: a time limit that runs out while
                // shrinking suppresses these issues (`PBTTrace`).
                PBTTrace.firstFailure(edit, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.additionAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
