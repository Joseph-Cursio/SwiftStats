//
//  SyntaxMetamorphicPBT+Monotone.swift
//  SwiftStatsCoreTests
//
//  R2.9, `addingAReferenceOnlyGrows` (M7b PBT round 2, PR 2; design-v2
//  §6's R2.9 card; surfaces B10, M5 and, in part, M4): a drafted package
//  measured before and after one reference between two of its types, or one
//  import of another of its targets, is added to it
//  (`SyntaxModuleEditGen.grown`), and its shared check. Nothing that was
//  there is lost: edges, their kinds, cycles' members and import pairs only
//  grow, and no type's `ceTotal` or `caWithinModule` falls; a reference that
//  closes a path puts its two ends in one cycle; and of the import pairs
//  and module values only those of the two targets the edit names change,
//  by as much as the edit's own decisions say. Left out, as the card says:
//  `aliasOnly`, which a reference spelled plainly clears; LCOM4, which a
//  member can lower or raise; the sizes, which follow the added member, not
//  the graph; and positions (K15). Its named examples are in
//  `+MonotoneExamples`, its in-tree planted defects in `+MonotoneDefects`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// What a growing addition does to the import pair it names.
    struct PairGrowth {
        /// The importing target, by its place.
        let from: Int
        /// The imported target, by its place.
        let into: Int
        /// Whether the importing target imported it in no file before.
        let addsPair: Bool
        /// The `import` lines of the pair it adds.
        let facts: Int
        /// The importing files it adds.
        let files: Int

        /// The pair's two target names.
        var names: [String] {
            [from, into].map { SyntaxModuleDraft.targetNames[$0] }
        }
    }

    /// How a block lists one import pair: its rows and their counts,
    /// added up.
    struct PairCounts: Equatable {
        /// The rows listing the pair.
        var rows: Int
        /// Their facts.
        var facts: Int
        /// Their facts under an `#if`.
        let conditionalFacts: Int
        /// Their `@_exported` facts.
        let exportedFacts: Int
        /// Their importing files.
        var files: Int

        /// The counts of `edges`, the rows of one pair.
        init(_ edges: [SyntaxModuleEdge]) {
            rows = edges.count
            facts = edges.map(\.facts).reduce(0, +)
            conditionalFacts = edges.map(\.conditionalFacts).reduce(0, +)
            exportedFacts = edges.map(\.exportedFacts).reduce(0, +)
            files = edges.map(\.files).reduce(0, +)
        }
    }

    /// What `edit` does to the import pair it names, by its own decisions:
    /// an added import, one line, in a file that had none of the pair's
    /// when it adds the pair or is alone in a file of its own; or a
    /// reference into a target its source's target named nowhere, a line in
    /// every file of the source's target, as the rendering imports; nil for
    /// any other reference, and for a refused addition.
    static func pairGrowth(_ edit: SyntaxModuleEdit) -> PairGrowth? {
        if let added = edit.edited.addedImport {
            let adds = edit.labels.contains(SyntaxModuleEditGen.importAddsPair)
            let files = adds || added.ownFile ? 1 : 0
            return PairGrowth(from: added.module, into: added.named, addsPair: adds, facts: 1, files: files)
        }
        guard edit.labels.contains(SyntaxModuleEditGen.referenceAddsPair),
              let reference = edit.edited.references.last else {
            return nil
        }
        let from = SyntaxModuleDraft.target(of: reference.source)
        let into = SyntaxModuleDraft.target(of: reference.target)
        let files = edit.draft.fileCounts[from]
        return PairGrowth(from: from, into: into, addsPair: true, facts: files, files: files)
    }

    /// Whether `grown`, measured after the growing addition `edit` makes,
    /// holds all `original`, measured before it, holds, and changes only
    /// what the edit names; records an issue for each clause that fails
    /// (`growthFailures`).
    static func checkGrowth(
        _ grown: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> Bool {
        let failures = growthFailures(grown, original: original, edit: edit)
        failures.forEach { Issue.record(Comment(rawValue: $0)) }
        return failures.isEmpty
    }

    /// The clauses of `checkGrowth`'s law that `grown` fails against
    /// `original`, each as its issue says it; empty when the law holds.
    static func growthFailures(
        _ grown: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        edit: SyntaxModuleEdit
    ) -> [String] {
        let growth = pairGrowth(edit)
        return typeGrowthFailures(grown.report, original: original.report)
            + edgeGrowthFailures(grown.report, original: original.report)
            + cycleGrowthFailures(grown.report, original: original.report)
            + closingFailures(grown.report, edit: edit)
            + pairFailures(grown.report, original: original.report, growth: growth)
            + valueFailures(grown.moduleValues, original: original.moduleValues, growth: growth, draft: edit.draft)
    }

    /// The clause `new`'s types fail unless it stores each type `old`
    /// stores, with a `ceTotal` and a `caWithinModule` no smaller; empty
    /// when it does.
    static func typeGrowthFailures(_ new: SyntaxCouplingReport, original old: SyntaxCouplingReport) -> [String] {
        let found = Dictionary(new.types.map { (row($0.identity, map: nil), $0) }) { first, _ in first }
        let wrong = old.types.compactMap { type -> String? in
            guard let after = found[row(type.identity, map: nil)] else {
                return "\(type.module).\(type.typePath) isn't stored"
            }
            let grew = after.ceTotal >= type.ceTotal && after.caWithinModule >= type.caWithinModule
            return grew ? nil : "\(type.module).\(type.typePath): ceTotal \(type.ceTotal) -> \(after.ceTotal), "
                + "caWithinModule \(type.caWithinModule) -> \(after.caWithinModule)"
        }
        return wrong.isEmpty ? [] : ["grown: an old type is lost or its coupling falls: \(wrong)"]
    }

    /// The clause `new`'s edges fail unless it stores each edge `old`
    /// stores, with at least its kinds; empty when it does.
    static func edgeGrowthFailures(_ new: SyntaxCouplingReport, original old: SyntaxCouplingReport) -> [String] {
        let ends = { (edge: SyntaxTypeEdge) in row(edge.source, map: nil) + field + row(edge.target, map: nil) }
        let found = Dictionary(new.typeEdges.map { (ends($0), $0.kinds.map(\.rawValue)) }) { first, _ in first }
        let wrong = old.typeEdges.compactMap { edge -> String? in
            let (kinds, after) = (edge.kinds.map(\.rawValue), found[ends(edge)])
            return Set(kinds).isSubset(of: after ?? []) && after != nil ? nil
                : "\(edge.source.typePath)>\(edge.target.typePath) \(kinds) -> \(after?.description ?? "none")"
        }
        return wrong.isEmpty ? [] : ["grown: an old edge is lost or loses a kind: \(wrong)"]
    }

    /// The clause `new`'s cycles fail unless each of `old`'s cycles has
    /// all its members in one of `new`'s, whose number is each of those
    /// members' `cycle`; empty when it has.
    static func cycleGrowthFailures(_ new: SyntaxCouplingReport, original old: SyntaxCouplingReport) -> [String] {
        let numberOf = Dictionary(new.types.map { (row($0.identity, map: nil), $0.cycle) }) { first, _ in first }
        let wrong = old.typeCycles.compactMap { cycle -> String? in
            let members = memberRows(cycle)
            let holder = new.typeCycles.first { Set(members).isSubset(of: memberRows($0)) }
            let kept = holder.map { holder in members.allSatisfy { numberOf[$0] == holder.number } } ?? false
            return kept ? nil : "\(cycle.members.map(\.typePath)) in \(holder.map { "\($0.number)" } ?? "none")"
        }
        return wrong.isEmpty ? [] : ["grown: an old cycle's members aren't in one cycle, by its number: \(wrong)"]
    }

    /// The clause `new`'s cycles fail unless, when `edit`'s reference
    /// closes a path, one of them holds both its ends; empty when one does,
    /// and for any other addition.
    static func closingFailures(_ new: SyntaxCouplingReport, edit: SyntaxModuleEdit) -> [String] {
        guard edit.labels.contains(SyntaxModuleEditGen.closesCycle), let reference = edit.edited.references.last else {
            return []
        }
        let held = edit.draft.resolved
        let ends = [reference.source, reference.target].map { place in
            [SyntaxModuleDraft.targetNames[SyntaxModuleDraft.target(of: place)], held[place]?.path ?? "", "nominal", ""]
        }
        let closed = new.typeCycles.contains { cycle in
            let members = cycle.members.map { [$0.module, $0.typePath, $0.kindClass.rawValue, $0.localTo] }
            return ends.allSatisfy(members.contains)
        }
        return closed ? [] : ["grown: no cycle holds both ends of the closing reference: \(ends.map { $0[1] })"]
    }

    /// The clauses `new`'s import pairs fail unless every pair but the one
    /// `growth` names is as `old` lists it, in its order, and that one is
    /// listed once, with `old`'s counts and the lines and files the edit
    /// adds; empty when they are.
    static func pairFailures(
        _ new: SyntaxCouplingReport,
        original old: SyntaxCouplingReport,
        growth: PairGrowth?
    ) -> [String] {
        let isNamed = { (edge: SyntaxModuleEdge) in [edge.fromModule, edge.toModule] == growth?.names }
        let others = [old, new].map { report in
            report.moduleEdges.filter { isNamed($0) == false }.map { String(describing: $0) }
        }
        let failures = others[0] == others[1] ? []
            : ["grown: the import pairs the edit doesn't name change: \(others[0]) -> \(others[1])"]
        guard let growth else {
            return failures
        }
        let before = PairCounts(old.moduleEdges.filter(isNamed))
        let after = PairCounts(new.moduleEdges.filter(isNamed))
        var expected = before
        expected.rows = 1
        expected.facts += growth.facts
        expected.files += growth.files
        return failures + (after == expected ? [] : [
            "grown: the import pair \(growth.names) counts \(after), not \(expected); before, \(before)"
        ])
    }

    /// `values` as they must be once the pair `growth` names is added to
    /// `draft`'s: the importing target imports one more scanned module,
    /// and the imported one gains an importer, a test target counted only
    /// among the tests' (Spec §10.2; no draft re-exports, so the counts
    /// that follow re-exports grow alike); the two targets' instability
    /// from their new counts; `values` themselves when no pair is added.
    static func expectedValues(
        _ values: [String: SyntaxModuleValues],
        growth: PairGrowth?,
        draft: SyntaxModuleDraft
    ) -> [String: SyntaxModuleValues] {
        guard let growth, growth.addsPair else {
            return values
        }
        let production = draft.isTest(growth.from) ? 0 : 1
        var expected = values
        for (name, isSource) in zip(growth.names, [true, false]) {
            let (outgoing, incoming) = isSource ? (1, 0) : (0, production)
            expected[name] = values[name].map { old in
                let (efferent, afferent) = (old.cePackage + outgoing, old.caDirect + incoming)
                let total = efferent + afferent
                return SyntaxModuleValues(
                    ceAll: old.ceAll + outgoing,
                    cePackage: efferent,
                    ceWithReexports: old.ceWithReexports + outgoing,
                    caDirect: afferent,
                    caWithReexports: old.caWithReexports + incoming,
                    caTests: old.caTests + (isSource ? 0 : 1 - production),
                    instability: total == 0 ? nil : Double(efferent) / Double(total),
                    importPairs: old.importPairs + outgoing
                )
            }
        }
        return expected
    }

    /// The clause the module values `new` fail unless they are `old`'s but
    /// for the importing target's `ce*` and the imported target's `ca*`
    /// when `growth` adds a pair (`expectedValues`); empty when they are.
    static func valueFailures(
        _ new: [String: SyntaxModuleValues],
        original old: [String: SyntaxModuleValues],
        growth: PairGrowth?,
        draft: SyntaxModuleDraft
    ) -> [String] {
        let expected = expectedValues(old, growth: growth, draft: draft)
        let wrong = Set(expected.keys).union(new.keys).sorted().filter { expected[$0] != new[$0] }.map { name in
            "\(name): \(String(describing: new[name])), not \(String(describing: expected[name]))"
        }
        return wrong.isEmpty ? [] : ["grown: the module values aren't the old with the pair's counts: \(wrong)"]
    }

    /// Invariant: adding one reference between two of a drafted package's
    /// types, or one import of another of its targets, loses nothing its
    /// `syntaxCoupling` block held: every old type is stored, its
    /// `ceTotal` and `caWithinModule` no smaller; every old edge is there
    /// with at least its kinds; every old cycle's members lie in one
    /// cycle, the one their `cycle` names, and a reference that closes a
    /// path puts its two ends in one; every old import pair is there, all
    /// but the pair the edit names unchanged; an added import adds or
    /// bumps exactly that pair, by one line; and only an added pair
    /// changes module values, the importing target's `ce*` and the
    /// imported one's `ca*`, by one module, and their instability with
    /// them. `aliasOnly`, LCOM4, the sizes and positions are left out.
    /// Why it holds: Spec §9.4 (an edge is the set of the kinds that
    /// produced it, `ceTotal` counts distinct targets), §9.5, §10.3 (the
    /// strongly connected components of a graph given one more edge only
    /// merge) and §10.1–§10.2 (each `import` is a fact, a module is
    /// counted once); M7b design §2.4–§2.5 (one row per pair, every fact
    /// counted).
    /// Why it might not: a name added to a scope could change what an old
    /// name resolves to, but each member and alias the edit writes is
    /// numbered after the draft's own, a name nothing else spells, and an
    /// import names only a target; a target imports another in every file
    /// once a reference names it, so a reference can add several facts; a
    /// refused addition changes nothing, and the law then says the two
    /// blocks' pairs and module values are the same.
    /// Oracle: metamorphic (the same package measured before and after the
    /// addition, the pair it names and the path it closes known from the
    /// edit's own decisions, `SyntaxModuleEditGen.grow`); shares: the
    /// block's stored fields, a type identity's five among them, as R2.6's
    /// rows read them, and the Spec's words for instability and test
    /// importers (no comparator, identity rule or cycle walk of
    /// SwiftStats' or SwiftCodeMetrics'); planted defects: an edge's kinds
    /// replaced by the last reference's, not united (meta-test), cycles
    /// computed without the newest edge (meta-test), an import counted per
    /// file rather than per pair (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "an added reference or import loses no type, edge, kind, cycle or pair, and changes only the targets it names",
        .timeLimit(PBTBudget.timeLimit)
    )
    func addingAReferenceOnlyGrows() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.growthRuns), input: SyntaxModuleEditGen.grown) { edit in
            PBTTrace.note(edit)
            edit.labels.forEach(tally.fire)
            guard let original = Self.measured(edit.draft, names: edit.before),
                  let grown = Self.measured(edit.edited, names: edit.names) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            let failures = Self.growthFailures(grown.coupling, original: original.coupling, edit: edit)
            failures.forEach { Issue.record(Comment(rawValue: $0)) }
            if failures.isEmpty == false {
                // The clauses too: a time limit that runs out while
                // shrinking suppresses these issues (`PBTTrace`).
                PBTTrace.firstFailure(edit, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.growthAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
