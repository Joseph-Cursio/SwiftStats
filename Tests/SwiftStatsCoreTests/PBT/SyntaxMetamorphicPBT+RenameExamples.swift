//
//  SyntaxMetamorphicPBT+RenameExamples.swift
//  SwiftStatsCoreTests
//
//  R2.6's named examples (`renamingMapsTheBlock`), each a hand-built
//  draft and rename measured before and after, judged by the property's
//  own check: two nested types under two parents, each extended, take one
//  simple name and stay two types; a name re-spelled in NFD keeps its
//  type's identity and orders by its scalars beside `Zf`; and a rename
//  swaps the numbers of two cycles of one size. The renames are shared
//  with the planted defects' meta-tests (`+RenameDefects`).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `edit`'s draft measured before and after the rename, or nil when a
    /// package couldn't be written.
    static func renameMeasures(
        _ edit: SyntaxModuleEdit
    ) -> (original: SyntaxCouplingBuilder.Built, renamed: SyntaxCouplingBuilder.Built)? {
        guard let original = measured(edit.draft, names: edit.before),
              let renamed = measured(edit.edited, names: edit.names) else {
            return nil
        }
        return (original.coupling, renamed.coupling)
    }

    /// `sharedNestedNameUnderTwoParents`' rename: `A0 { A1 }` and
    /// `A2 { A3 }`, each nested type extended by a member typed with the
    /// other's parent, `A1` and `A3` both renamed `Core`.
    static func sharedNestedEdit() -> SyntaxModuleEdit {
        let top = SyntaxModuleEditGenTests.top(file: 0, fileScoped: false)
        let (nested, otherTop) = (1, 2)
        let otherNested = otherTop + nested
        let draft = SyntaxModuleEditGenTests.movable(
            files: 1,
            slots: [
                0: top,
                nested: SyntaxModuleEditGenTests.nested(under: 0, inExtension: false),
                otherTop: top,
                otherNested: SyntaxModuleEditGenTests.nested(under: otherTop, inExtension: false)
            ],
            references: [
                SyntaxModuleEditGenTests.ref(nested, otherTop, .extensionMember),
                SyntaxModuleEditGenTests.ref(otherNested, 0, .extensionMember)
            ]
        )
        let shared = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)
        return SyntaxModuleEditGen.rename(
            draft,
            SyntaxModuleEditGenTests.draw(pool: [:], shared: shared, nfd: .unfired)
        )
    }

    /// `nfdTypeNameKeepsIdentity`'s rename: `A0` and `A1`, naming each
    /// other, `A0` re-spelled from NFC to NFD and `A1` renamed `Zf`.
    static func nfdNameEdit() -> SyntaxModuleEdit {
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1), (1, 0)])
        let nfd = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 1)
        return SyntaxModuleEditGen.rename(
            draft,
            SyntaxModuleEditGenTests.draw(pool: [1: "Zf"], shared: .unfired, nfd: nfd)
        )
    }

    /// `renameSwapsEqualCycleNumbers`' rename: two cycles of two, `A0`
    /// and `A1`, renamed `Wing` and `Zf`, and `A2` and `A3`.
    static func equalCyclesEdit() -> SyntaxModuleEdit {
        let size = 2
        let references = [0, size].flatMap { [($0, $0 + 1), ($0 + 1, $0)] }
        let parents = Dictionary(uniqueKeysWithValues: (0..<size + size).map { ($0, $0) })
        return SyntaxModuleEditGen.rename(
            SyntaxModuleEditGenTests.handBuilt(parents: parents, references: references),
            SyntaxModuleEditGenTests.draw(pool: [0: "Wing", 1: "Zf"], shared: .unfired, nfd: .unfired)
        )
    }

    /// The scalars of each stored type's path in `built`, in list order.
    static func paths(_ built: SyntaxCouplingBuilder.Built) -> [[UInt32]] {
        built.report.types.map { SyntaxRenameMap.key($0.typePath) }
    }

    /// `A0 { A1 }` and `A2 { A3 }`, each nested type extended by a member
    /// typed with the other's parent; the two-parents sub-branch names
    /// both nested types `Core`, so two types share a simple name and an
    /// extension group each. A join of extension facts by last path
    /// component would credit both extensions to one of them: the example
    /// is in that defect's class ("a shared name on a type whose extension
    /// the block shows"), and its edges, before and after, pin each
    /// extension's member to its own holder.
    @Test("two nested types under two parents take one simple name and stay two types, each with its extension")
    func sharedNestedNameUnderTwoParents() {
        let edit = Self.sharedNestedEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let edges = { (built: SyntaxCouplingBuilder.Built) in
            built.report.typeEdges.map { "\($0.source.typePath)>\($0.target.typePath):\($0.references)" }
        }

        #expect(edit.names.slots == [1: "Core", 3: "Core"])
        #expect(edit.labels.contains(SyntaxModuleEditGen.sharedExtended))
        #expect(edit.labels.contains(SyntaxModuleEditGen.sharedShown))
        #expect(Self.paths(renamed) == ["A0", "A0.Core", "A2", "A2.Core"].map { SyntaxRenameMap.key($0) })
        #expect(edges(original) == ["A0.A1>A2:1", "A2.A3>A0:1"])
        #expect(edges(renamed) == ["A0.Core>A2:1", "A2.Core>A0:1"])
        #expect(Self.checkRename(renamed, original: original, map: SyntaxRenameMap(edit)))
    }

    /// `A0` and `A1` name each other; `A0` is spelled `Z\u{E9}ro` (NFC)
    /// before the rename and `Ze\u{301}ro` (NFD) after it, and `A1` is
    /// renamed `Zf`. The re-spelled type keeps its identity, canonically,
    /// and by scalars (`e` before `f`) it comes before `Zf`, though NFC
    /// (`\u{E9}` after `f`) and Swift's `<` would put it after.
    @Test("a type name re-spelled in NFD keeps its identity and orders by its scalars")
    func nfdTypeNameKeepsIdentity() {
        let edit = Self.nfdNameEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }

        #expect(Self.paths(original) == [SyntaxRenameMap.key("A1"), SyntaxRenameMap.key("Z\u{E9}ro")])
        #expect(Self.paths(renamed) == [SyntaxRenameMap.key("Ze\u{301}ro"), SyntaxRenameMap.key("Zf")])
        #expect(original.report.types.last?.identity == renamed.report.types.first?.identity)
        #expect(renamed.report.typeCycles.map(\.members.count) == [2])
        #expect(Self.checkRename(renamed, original: original, map: SyntaxRenameMap(edit)))
    }

    /// Two 2-cycles, {A0, A1} numbered 1 and {A2, A3} numbered 2; renamed
    /// `Wing` and `Zf`, the first cycle's members come after `A2`, so the
    /// two cycles swap numbers, and each type's `cycle` follows its cycle.
    @Test("a rename swaps two equal cycles' numbers, each type's cycle following its member set")
    func renameSwapsEqualCycleNumbers() {
        let edit = Self.equalCyclesEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let cycles = { (built: SyntaxCouplingBuilder.Built) in
            built.report.typeCycles.map { "\($0.number): \($0.members.map(\.typePath).joined(separator: " "))" }
        }

        #expect(edit.labels.contains(SyntaxModuleEditGen.cyclesReordered))
        #expect(cycles(original) == ["1: A0 A1", "2: A2 A3"])
        #expect(cycles(renamed) == ["1: A2 A3", "2: Wing Zf"])
        #expect(renamed.report.types.map { "\($0.typePath) \($0.cycle ?? 0)" } == ["A2 1", "A3 1", "Wing 2", "Zf 2"])
        #expect(Self.checkRename(renamed, original: original, map: SyntaxRenameMap(edit)))
    }
}
