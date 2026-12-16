//
//  SyntaxModuleEditGenTests+MoveExamples.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the move: it is
//  refused for each of its reasons (no top-level type, a target of one
//  file, a `private` slot, a twin, a family naming a `private` family by a
//  reference, through a nested slot or through an extension member, or
//  named by one, by a reference or by a local type), and made otherwise;
//  the extended branch picks a slot with an extension member's extension
//  and a new file that parts it from one or brings it to one; a moved
//  slot takes its conformance's extension with it and comes to the file of
//  its extension member's extension; a moved nesting parent takes the slot
//  declared inside it and leaves the one declared in an extension of it,
//  and that extension, in the old file, which no extension class counts.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleEditGenTests {
    /// The first move draw: the first held top-level slot, to the next
    /// file of its target, the extended branch not fired.
    static let firstMove = SyntaxModuleEditGen.MoveDraw(pick: 0, file: 0, extended: false)

    /// A held top-level struct in `file`, `private` when `fileScoped`: its
    /// parent is its target's last offset, which no slot of the target
    /// comes after.
    static func top(file: Int, fileScoped: Bool) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true,
            kind: .structType,
            file: file,
            parent: SyntaxModuleDraft.slotsPerTarget - 1,
            inExtension: false,
            fileScoped: fileScoped
        )
    }

    /// A held top-level protocol in `file`.
    static func protocolTop(file: Int) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true,
            kind: .protocolType,
            file: file,
            parent: SyntaxModuleDraft.slotsPerTarget - 1,
            inExtension: false,
            fileScoped: false
        )
    }

    /// A held struct nested in the slot at `parent`, in an extension of it
    /// in the first file when `inExtension`.
    static func nested(under parent: Int, inExtension: Bool) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true,
            kind: .structType,
            file: 0,
            parent: parent,
            inExtension: inExtension,
            fileScoped: false
        )
    }

    /// A draft of one target of `files` files holding `slots` by place,
    /// with `references`, `locals` and `twins`: nothing else.
    static func movable(
        files: Int,
        slots: [Int: SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference],
        locals: [SyntaxModuleDraft.Local],
        twins: [SyntaxModuleDraft.Twin]
    ) -> SyntaxModuleDraft {
        let absent = SyntaxModuleDraft.Slot(
            present: false,
            kind: .structType,
            file: 0,
            parent: 0,
            inExtension: false,
            fileScoped: false
        )
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [files, 1, 1],
            nfdFiles: false,
            slots: (0..<SyntaxModuleGen.poolSize).map { slots[$0] ?? absent },
            references: references,
            locals: locals,
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: twins,
            shadow: .absent
        )
    }

    /// A draft of one target of `files` files holding `slots` with
    /// `references` alone.
    static func movable(
        files: Int,
        slots: [Int: SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference]
    ) -> SyntaxModuleDraft {
        movable(files: files, slots: slots, references: references, locals: [], twins: [])
    }

    /// A reference from the slot at `source` to the one at `target`, of
    /// `form`.
    static func ref(_ source: Int, _ target: Int, _ form: SyntaxModuleDraft.Form) -> SyntaxModuleDraft.Reference {
        SyntaxModuleDraft.Reference(source: source, target: target, form: form)
    }

    @Test("a move is refused for no top-level type, one file, a private slot, a twin and a private family, else made")
    func moveRefusesEachReason() {
        let labels = { (draft: SyntaxModuleDraft) in SyntaxModuleEditGen.move(draft, Self.firstMove).labels }
        let plain = Self.top(file: 0, fileScoped: false)
        let hidden = Self.top(file: 1, fileScoped: true)
        let local = SyntaxModuleDraft.Local(
            host: 1,
            name: 0,
            target: 0,
            form: .stored,
            sibling: false,
            sameTarget: false
        )
        let twin = SyntaxModuleDraft.Twin(place: 0, file: 1, kind: .classType)
        let nestedNaming = Self.movable(
            files: 2,
            slots: [0: plain, 1: hidden, 2: Self.nested(under: 0, inExtension: false)],
            references: [Self.ref(2, 1, .stored)]
        )
        let refused: [(SyntaxModuleDraft, String)] = [
            (Self.movable(files: 2, slots: [:], references: []), SyntaxModuleEditGen.noTopLevel),
            (Self.movable(files: 1, slots: [0: plain], references: []), SyntaxModuleEditGen.oneFile),
            (Self.movable(files: 2, slots: [0: hidden], references: []), SyntaxModuleEditGen.privateSlot),
            (
                Self.movable(files: 2, slots: [0: plain], references: [], locals: [], twins: [twin]),
                SyntaxModuleEditGen.twinSlot
            ),
            (
                Self.movable(files: 2, slots: [0: plain, 1: hidden], references: [Self.ref(0, 1, .stored)]),
                SyntaxModuleEditGen.namesPrivate
            ),
            (nestedNaming, SyntaxModuleEditGen.namesPrivate),
            (
                Self.movable(files: 2, slots: [0: plain, 1: hidden], references: [Self.ref(0, 1, .extensionMember)]),
                SyntaxModuleEditGen.namesPrivate
            ),
            (
                Self.movable(files: 2, slots: [0: plain, 1: hidden], references: [Self.ref(1, 0, .stored)]),
                SyntaxModuleEditGen.namedByPrivate
            ),
            (
                Self.movable(files: 2, slots: [0: plain, 1: hidden], references: [], locals: [local], twins: []),
                SyntaxModuleEditGen.namedByPrivate
            )
        ]

        for (draft, reason) in refused {
            #expect(labels(draft) == [SyntaxModuleEditGen.moveRefused + reason], "\(draft.testDescription)")
        }
        let made = SyntaxModuleEditGen.move(Self.movable(files: 2, slots: [0: plain], references: []), Self.firstMove)
        #expect(made.labels == [SyntaxModuleEditGen.moveKept])
        #expect(made.edited.resolved[0]?.file == 1)
    }

    @Test("the extended branch picks a slot with an extension member's extension and a file crossing one, else any")
    func extendedBranchPicksAnExtendedSlot() {
        let plain = Self.top(file: 0, fileScoped: false)
        let draft = Self.movable(files: 2, slots: [0: plain, 1: plain], references: [Self.ref(1, 0, .extensionMember)])
        let lone = Self.movable(files: 2, slots: [1: plain], references: [])
        let apart = Self.movable(
            files: 3,
            slots: [0: plain, 1: plain],
            references: [Self.ref(1, 0, .stored), Self.ref(1, 0, .signature), Self.ref(0, 1, .extensionMember)]
        )
        let extended = SyntaxModuleEditGen.MoveDraw(pick: 0, file: 0, extended: true)

        let steered = SyntaxModuleEditGen.move(draft, extended)
        let unsteered = SyntaxModuleEditGen.move(draft, Self.firstMove)
        let bare = SyntaxModuleEditGen.move(lone, extended)
        let brought = SyntaxModuleEditGen.move(apart, extended)
        let passed = SyntaxModuleEditGen.move(apart, Self.firstMove)

        #expect(Self.movedPlace(steered) == 1)
        #expect(Self.movedPlace(unsteered) == 0)
        #expect(Self.movedPlace(bare) == 1)
        let labels = [SyntaxModuleEditGen.moveKept, SyntaxModuleEditGen.extensionCrossed]
        #expect(steered.labels == (labels + [SyntaxModuleEditGen.extensionLeft]).sorted())
        #expect(brought.edited.resolved[0]?.file == 2)
        #expect(brought.labels == (labels + [SyntaxModuleEditGen.extensionJoined]).sorted())
        #expect(passed.edited.resolved[0]?.file == 1)
        #expect(passed.labels == [SyntaxModuleEditGen.moveKept])
    }

    @Test("a moved slot takes its conformance's extension and comes to its extension member's file")
    func moveTakesItsConformance() {
        let draft = Self.movable(
            files: 2,
            slots: [0: Self.top(file: 0, fileScoped: false), 1: Self.protocolTop(file: 1)],
            references: [Self.ref(0, 1, .conformance), Self.ref(0, 1, .extensionMember)]
        )

        let edit = SyntaxModuleEditGen.move(draft, Self.firstMove)

        let member = "\nextension A0 {\n    var ext1: A1? { nil }\n}\n"
        #expect(draft.files["Alpha"]?.map(\.source) == [
            "\nstruct A0 {\n}\n\nextension A0: A1 {}\n", "\nprotocol A1 {\n}\n" + member
        ])
        #expect(edit.edited.files["Alpha"]?.map(\.source) == [
            "\n", "\nstruct A0 {\n}\n\nprotocol A1 {\n}\n\nextension A0: A1 {}\n" + member
        ])
        let labels = [
            SyntaxModuleEditGen.moveKept, SyntaxModuleEditGen.inFileConformance, SyntaxModuleEditGen.extensionJoined,
            SyntaxModuleEditGen.extensionCrossed
        ]
        #expect(edit.labels == labels.sorted())
    }

    @Test("a moved nesting parent takes the slot inside it and leaves the one in its extension, uncounted, behind")
    func moveOfANestingParent() {
        let draft = Self.movable(
            files: 3,
            slots: [
                0: Self.top(file: 0, fileScoped: false), 1: Self.nested(under: 0, inExtension: false),
                2: Self.nested(under: 0, inExtension: true)
            ],
            references: []
        )

        let edit = SyntaxModuleEditGen.move(draft, Self.firstMove)

        let parent = "\nstruct A0 {\n    struct A1 {\n    }\n}\n"
        let inExtension = "\nextension A0 {\n    struct A2 {\n    }\n}\n"
        #expect(draft.files["Alpha"]?.map(\.source) == [parent + inExtension, "\n", "\n"])
        #expect(edit.edited.files["Alpha"]?.map(\.source) == [inExtension, parent, "\n"])
        #expect(edit.labels == [SyntaxModuleEditGen.moveKept, SyntaxModuleEditGen.nestingParent])
    }
}
