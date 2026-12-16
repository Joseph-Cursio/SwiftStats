//
//  SyntaxMetamorphicPBT.swift
//  SwiftStatsCoreTests
//
//  Source metamorphics of the syntax side (M7b PBT round 2, PR 2,
//  design-v2 §6's R2.6–R2.9): a drafted package and the same package after
//  one edit (`SyntaxModuleEditGen`), each measured as a scan measures it,
//  and the two blocks compared, positions left out (K15). R2.6,
//  `renamingMapsTheBlock`: an injective rename maps the block. Its shared
//  check is in `+RenameChecks` and `+RenameOrder`, its identity map in
//  `SyntaxRenameMap`, its named examples in `+RenameExamples`, its
//  in-tree planted defects in `+RenameDefects`, and the census of its cases
//  in `SyntaxModuleEditGenTests`. R2.7,
//  `movingADeclarationKeepsTheBlock` (`+Move`): a move of a declaration to
//  another file of its target keeps the block; its named examples are in
//  `+MoveExamples` and its in-tree planted defects in `+MoveDefects`.
//  R2.8, `unrelatedAdditionsChangeNothingOld` (`+Additions`): fresh types
//  naming only each other change nothing that was there; its named
//  examples are in `+AdditionExamples` and its in-tree planted defects in
//  `+AdditionDefects`. R2.9, `addingAReferenceOnlyGrows` (`+Monotone`): one
//  more reference or import loses nothing that was there and changes only
//  the module values of the targets it names; its named examples are in
//  `+MonotoneExamples` and its in-tree planted defects in
//  `+MonotoneDefects`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the syntax side under edits of a drafted package.
@Suite("Syntax metamorphics: properties", .tags(.pbt))
struct SyntaxMetamorphicPBT {
    /// The configuration every measure takes: the package's defaults.
    static let configuration = SwiftStatsConfiguration()
    /// The platform table every measure takes: the Coupling fixture's
    /// trimmed one, as every drafted property takes it.
    static let table = SyntaxWalkHarness.fixtureTable

    /// The classes `renamingMapsTheBlock` must reach: the card's two
    /// sub-branches, a simple name under two parents and a name re-spelled
    /// in NFD, and the classes where its planted defects change the block:
    /// a shared name on a type whose extension the block shows (the join
    /// by last path component), two identities ordered apart by NFC (the
    /// NFC order) and two cycles of one size reordered by the rename (the
    /// old cycle numbers). The census (`SyntaxModuleEditGenTests`) gives
    /// them 414, 379, 234, 270 and 226 of 1,000.
    static let renameAntecedents = [
        SyntaxModuleEditGen.sharedName,
        SyntaxModuleEditGen.nfdName,
        SyntaxModuleEditGen.sharedShown,
        SyntaxModuleEditGen.orderedApart,
        SyntaxModuleEditGen.cyclesReordered
    ]

    /// The base runs of `renamingMapsTheBlock` (design-v2 R2.6): D14's
    /// count with the 1.5× margin for its rarest class, 226 of 1,000, is
    /// 85, so the card's 100 stand.
    static let renameRuns = 100

    /// The classes `movingADeclarationKeepsTheBlock` must reach: a move
    /// kept (where `typeFile` set for every top-level type changes the
    /// block), and a move that parts a type from, or brings it to, an
    /// extension member's extension (the only class where extension facts
    /// joined only within the type's file can change the block's values;
    /// on any other they change only its warnings). The census
    /// (`SyntaxModuleEditGenTests`) gives them 603 and 248 of 1,000.
    static let moveAntecedents = [SyntaxModuleEditGen.moveKept, SyntaxModuleEditGen.extensionCrossed]

    /// The base runs of `movingADeclarationKeepsTheBlock`, the R2.7
    /// card's 100 raised: its planted join of extension facts only within
    /// the type's file changes the block's values on as few as 183 of
    /// 1,000 moves (183, 190 and 190 for three seeds, planted in scratch;
    /// 245 to 285 counting the warnings its unjoined facts give), and D14's
    /// count with design-v2's 1.5× margin for 183 is 107. Its rarest
    /// required class, 248 of 1,000, needs 77.
    static let moveRuns = 107

    /// The classes `unrelatedAdditionsChangeNothingOld` must reach: the
    /// card's three, a fresh target (the only class where `cePackage`
    /// counting every package target changes an old value), a fresh file
    /// and a fresh cycle; and a fresh cycle that renumbers an old one (the
    /// only class where reading a cycle's members by the number it had
    /// before changes anything). The census (`SyntaxModuleEditGenTests`)
    /// gives them 317, 683, 573 and 203 of 1,000.
    static let additionAntecedents = [
        SyntaxModuleEditGen.freshTarget,
        SyntaxModuleEditGen.freshFile,
        SyntaxModuleEditGen.freshCycle,
        SyntaxModuleEditGen.freshRenumbers
    ]

    /// The base runs of `unrelatedAdditionsChangeNothingOld`, the R2.8
    /// card's 100 raised: its planted reading of cycle members by number
    /// from the list before it is ordered fails the law on as few as 168
    /// of 1,000 additions (175, 168 and 193 for three seeds, planted in
    /// scratch), and D14's count with design-v2's 1.5× margin for 168 is
    /// 117. Its rarest required class, 203 of 1,000, needs 96.
    static let additionRuns = 117

    /// The classes `addingAReferenceOnlyGrows` must reach: the card's two,
    /// a reference that closes a cycle (the class where cycles computed
    /// without the newest edge miss one) and an added import; and the
    /// classes of its other planted defects, a reference of a new kind
    /// beside an old edge (kinds replaced, not united) and an import that
    /// bumps a pair from a file of its own (an import counted per file).
    /// The census (`SyntaxModuleEditGenTests`) gives them 202, 247, 156 and
    /// 145 of 1,000.
    static let growthAntecedents = [
        SyntaxModuleEditGen.closesCycle,
        SyntaxModuleEditGen.importAdded,
        SyntaxModuleEditGen.besideEdge,
        SyntaxModuleEditGen.importOwnFile
    ]

    /// The base runs of `addingAReferenceOnlyGrows`, the R2.9 card's 100
    /// raised. Its rarest required class, 145 of 1,000, needs 136, D14's
    /// count with design-v2's 1.5× margin, but the card's planted defects
    /// show on fewer additions. Planted in scratch over three seeds, an
    /// edge keeping one kind fails the law on as few as 99 of 1,000 (the
    /// last in file order), 75 (the last in crediting order) and 71 (the
    /// first only), and cycles computed without the last listed edge on as
    /// few as 90: the added reference isn't always the one left out. The
    /// count with the margin for the least of them, 71, is 285. That runs
    /// past the 5 s cap, by the owner's choice (2026-12-15).
    static let growthRuns = 285

    /// The measure of `draft` rendered with `names`, as a scan measures
    /// it; nil when the package couldn't be written.
    static func measured(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) -> ScanMeasurements? {
        guard let made = try? CouplingPackage(draft, names: names) else {
            return nil
        }
        defer { made.remove() }
        return PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: configuration,
            moduleNames: made.names,
            platformTable: table
        )
    }

    /// Invariant: renaming a drafted package's types, and sometimes a
    /// target with its C99 name, injectively, every declaration and use
    /// renamed alike, maps its `syntaxCoupling` block: the renamed block's
    /// types, values, edges, import pairs, module values, unresolved
    /// extensions and warnings are the original's with every name mapped
    /// (texts compared in NFC, positions left out); its cycles' member
    /// sets are the mapped member sets, each type's `cycle` mapped through
    /// that correspondence; and its stored lists and cycle numbers follow
    /// the stated orders under the new names.
    /// Why it holds: M7b design §3.6 (a type is its target, path, file,
    /// kind class and `localTo`, nothing else of its name; spellings that
    /// differ only in normal form are one identity), §2.3–§2.5 (every value
    /// is read from the syntax, none from a name's text; the stated orders)
    /// and Spec §2.2 (SwiftCodeMetrics keys a type by its full path, so two
    /// nested types of one simple name under two parents are two types).
    /// Why it might not: the rename's vetting (`SyntaxModuleEditGen`)
    /// keeps every name clear of keywords, platform types, modules and the
    /// names the text spells, so a rename that changes what a name
    /// resolves to is out of the domain; a slot named like a platform type
    /// keeps its name; shared simple names come only from the sub-branch,
    /// two nested types of one target; cycle numbers may move between two
    /// cycles of one size, which the law allows.
    /// Oracle: metamorphic (the same package measured before and after
    /// the rename, identities mapped by the edit's own names tables,
    /// `SyntaxRenameMap`); shares: only the block's stored fields, a type
    /// identity's five among them (no comparator, normaliser or identity
    /// rule of SwiftStats': the orders, NFC by Foundation and the reading
    /// of the five fields are this suite's own); planted defects:
    /// extension facts joined to the type of their holder's last path
    /// component (meta-test), identities ordered by NFC (Swift's `<`)
    /// rather than code points (meta-test), cycle numbers kept from the old
    /// names (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "a rename maps the block: types, values, edges and cycles by mapped identity, in order under the new names",
        .timeLimit(PBTBudget.timeLimit)
    )
    func renamingMapsTheBlock() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.renameRuns), input: SyntaxModuleEditGen.renamed) { edit in
            PBTTrace.note(edit)
            edit.labels.forEach(tally.fire)
            guard let original = Self.measured(edit.draft, names: edit.before),
                  let renamed = Self.measured(edit.edited, names: edit.names) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            let map = SyntaxRenameMap(edit)
            let failures = Self.renameFailures(renamed.coupling, original: original.coupling, map: map)
            failures.forEach { Issue.record(Comment(rawValue: $0)) }
            if failures.isEmpty == false {
                // The clauses too: a time limit that runs out while
                // shrinking suppresses these issues (`PBTTrace`).
                PBTTrace.firstFailure(edit, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.renameAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
