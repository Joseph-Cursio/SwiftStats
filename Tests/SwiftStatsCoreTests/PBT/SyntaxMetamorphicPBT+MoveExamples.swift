//
//  SyntaxMetamorphicPBT+MoveExamples.swift
//  SwiftStatsCoreTests
//
//  R2.7's named examples (`movingADeclarationKeepsTheBlock`), each a
//  hand-built draft and move measured before and after, judged by the
//  property's own check: a type moves with the conformance declared in its
//  file to the file of its extension member's extension; a nesting
//  parent moves with the type declared inside it, leaving the one declared
//  in an extension of it behind; and a type moves with the local type in
//  its method, leaving the one in the method of a type that stays. The
//  moves are shared with the planted defects' meta-tests (`+MoveDefects`).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `edit`'s draft measured before and after the move, or nil when a
    /// package couldn't be written.
    static func moveMeasures(
        _ edit: SyntaxModuleEdit
    ) -> (original: SyntaxCouplingBuilder.Built, moved: SyntaxCouplingBuilder.Built)? {
        guard let original = measured(edit.draft, names: edit.before),
              let moved = measured(edit.edited, names: edit.names) else {
            return nil
        }
        return (original.coupling, moved.coupling)
    }

    /// Each stored type's path and file in `built`, in list order.
    static func files(_ built: SyntaxCouplingBuilder.Built) -> [String] {
        built.report.types.map { "\($0.typePath) \($0.file)" }
    }

    /// Each stored edge in `built` as its endpoints' paths, kinds and
    /// reference count, in list order.
    static func edges(_ built: SyntaxCouplingBuilder.Built) -> [String] {
        built.report.typeEdges.map { edge in
            "\(edge.source.typePath)>\(edge.target.typePath) \(edge.kinds.map(\.rawValue)):\(edge.references)"
        }
    }

    /// `moveWithInFileConformance`'s move, in a target of two files: `A0`
    /// in `Main.swift` conforms to the protocol `A1` of `extra.swift` by an
    /// extension in its own file and has a member typed `A1` in an
    /// extension in `A1`'s, `A0` moving to `extra.swift`.
    static func inFileConformanceEdit() -> SyntaxModuleEdit {
        let files = 2
        let draft = SyntaxModuleEditGenTests.movable(
            files: files,
            slots: [
                0: SyntaxModuleEditGenTests.top(file: 0, fileScoped: false),
                1: SyntaxModuleEditGenTests.protocolTop(file: 1)
            ],
            references: [
                SyntaxModuleEditGenTests.ref(0, 1, .conformance),
                SyntaxModuleEditGenTests.ref(0, 1, .extensionMember)
            ]
        )
        return SyntaxModuleEditGen.move(draft, SyntaxModuleEditGenTests.firstMove)
    }

    /// `moveOfANestingParent`'s move, in a target of three files (every
    /// drafted file name): `A0` with `A1` declared inside it and `A2` in
    /// an extension of it, all in `Main.swift`, `A0` moving to
    /// `extra.swift`.
    static func nestingParentEdit() -> SyntaxModuleEdit {
        let slots = [
            SyntaxModuleEditGenTests.top(file: 0, fileScoped: false),
            SyntaxModuleEditGenTests.nested(under: 0, inExtension: false),
            SyntaxModuleEditGenTests.nested(under: 0, inExtension: true)
        ]
        let draft = SyntaxModuleEditGenTests.movable(
            files: SyntaxModuleDraft.fileNames.count,
            slots: Dictionary(uniqueKeysWithValues: zip(0..., slots)),
            references: []
        )
        return SyntaxModuleEditGen.move(draft, SyntaxModuleEditGenTests.firstMove)
    }

    /// `moveTakesItsLocalType`'s move, in a target of three files (every
    /// drafted file name): `A0` and `A1`, both in `Main.swift`, `Local0` in
    /// a method of `A0` and `Local1` in one of `A1`, each with a stored
    /// property of the other slot, `A0` moving to `extra.swift`.
    static func localHostsEdit() -> SyntaxModuleEdit {
        let top = SyntaxModuleEditGenTests.top(file: 0, fileScoped: false)
        let locals = zip([0, 1], [1, 0]).map { host, target in
            SyntaxModuleDraft.Local(
                host: host,
                name: host,
                target: target,
                form: .stored,
                sibling: false,
                sameTarget: true
            )
        }
        let draft = SyntaxModuleEditGenTests.movable(
            files: SyntaxModuleDraft.fileNames.count,
            slots: [0: top, 1: top],
            references: [],
            locals: locals,
            twins: []
        )
        return SyntaxModuleEditGen.move(draft, SyntaxModuleEditGenTests.firstMove)
    }

    /// `A0` in `Main.swift` conforms to the protocol `A1` in `extra.swift`,
    /// by an extension in `A0`'s file, and an extension of `A0` in `A1`'s
    /// file gives it a member typed `A1`. `A0` moves to `extra.swift`: the
    /// conformance goes with it, and it comes to its extension member's
    /// file. The block is the same, positions aside, and `A0` is in its new
    /// file.
    @Test("a type moves with its in-file conformance to its extension member's file and keeps the block")
    func moveWithInFileConformance() {
        let edit = Self.inFileConformanceEdit()
        guard let (original, moved) = Self.moveMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let edges = [#"A0>A1 ["conformance", "signature"]:2"#]

        #expect(edit.labels.contains(SyntaxModuleEditGen.inFileConformance))
        #expect(edit.labels.contains(SyntaxModuleEditGen.extensionJoined))
        #expect(Self.files(original) == ["A0 Sources/Alpha/Main.swift", "A1 Sources/Alpha/extra.swift"])
        #expect(Self.files(moved) == ["A0 Sources/Alpha/extra.swift", "A1 Sources/Alpha/extra.swift"])
        #expect(Self.edges(original) == edges)
        #expect(Self.edges(moved) == edges)
        #expect(Self.checkMove(moved, original: original, edit: edit))
    }

    /// `A0` in `Main.swift` declares `A1` inside it, and an extension of
    /// `A0` in the same file declares `A2`. `A0` moves to `extra.swift`:
    /// `A1` goes with it, while `A2` and its extension stay. The block is
    /// the same, positions aside; `A0` and `A0.A1` are in the new file and
    /// `A0.A2` in the old.
    @Test("a nesting parent moves with the type inside it, leaving the one in its extension, and keeps the block")
    func moveOfANestingParent() {
        let edit = Self.nestingParentEdit()
        guard let (original, moved) = Self.moveMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (main, extra) = ("Sources/Alpha/Main.swift", "Sources/Alpha/extra.swift")

        #expect(edit.labels == [SyntaxModuleEditGen.moveKept, SyntaxModuleEditGen.nestingParent])
        #expect(Self.files(original) == ["A0 \(main)", "A0.A1 \(main)", "A0.A2 \(main)"])
        #expect(Self.files(moved) == ["A0 \(extra)", "A0.A1 \(extra)", "A0.A2 \(main)"])
        #expect(Self.checkMove(moved, original: original, edit: edit))
    }

    /// `A0` and `A1` in `Main.swift` each hold a local type in a method.
    /// `A0` moves to `extra.swift`: `Local0`, in its method, goes with it,
    /// while `A1` and `Local1` stay. The block is the same, positions
    /// aside.
    @Test("a type moves with the local type in its method, leaving the one of a type that stays, and keeps the block")
    func moveTakesItsLocalType() {
        let edit = Self.localHostsEdit()
        guard let (original, moved) = Self.moveMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (main, extra) = ("Sources/Alpha/Main.swift", "Sources/Alpha/extra.swift")

        #expect(edit.labels == [SyntaxModuleEditGen.moveKept])
        #expect(Self.files(original) == ["A0 \(main)", "A1 \(main)", "Local0 \(main)", "Local1 \(main)"])
        #expect(Self.files(moved) == ["A0 \(extra)", "A1 \(main)", "Local0 \(extra)", "Local1 \(main)"])
        #expect(Self.checkMove(moved, original: original, edit: edit))
    }
}
