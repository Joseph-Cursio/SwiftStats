//
//  SyntaxModuleEditGenTests+AdditionExamples.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the additions: fresh
//  types in a fresh target, `Delta`, its file's text and description
//  pinned; a fresh cycle of three in a fresh file renumbers an old 2-cycle,
//  and one of two, named after it, doesn't; an added import bumps a pair
//  its target has and adds one it hasn't, and is refused with one target
//  and never names a test target from a library; an import from a file
//  of its own bumps a pair its target names, alone in `Fresh.swift`, and
//  goes into a file as before where no target names another; a closing
//  reference
//  closes a path, and joins two old cycles, and is refused with no path
//  or with a cycle already there; the edge model keeps a reference into a
//  `private` type only from its file; a reference beside an old edge is
//  added only where it gives the edge a kind it lacks (an extension of a
//  `private` type moved out of its file gives none); and a reference into
//  another target adds a module pair.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleEditGenTests {
    /// A draft of `targets` targets of one file each, the third a test
    /// target when `thirdIsTest`, holding `slots` by place with
    /// `references`: nothing else.
    static func targets(
        _ targets: Int,
        thirdIsTest: Bool,
        slots: [Int: SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference]
    ) -> SyntaxModuleDraft {
        let one = movable(files: 1, slots: slots, references: references)
        return SyntaxModuleDraft(
            targetCount: targets,
            thirdIsTest: thirdIsTest,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: one.slots,
            references: references,
            locals: [],
            groups: [],
            imports: one.imports,
            twins: [],
            shadow: .absent
        )
    }

    /// An unrelated addition's draw: fresh types of `kinds`, each naming
    /// the next by a method's parameter where `signatures` says, closing
    /// a cycle when `closed`, in the fresh target when `newTarget`, else
    /// in the first target.
    static func freshDraw(
        newTarget: Bool,
        kinds: [SyntaxModuleDraft.Kind],
        signatures: [Bool],
        closed: Bool
    ) -> SyntaxModuleEditGen.FreshDraw {
        let all = SyntaxModuleDraft.Kind.allCases
        return SyntaxModuleEditGen.FreshDraw(
            newTarget: newTarget,
            module: 0,
            count: kinds.count,
            kinds: kinds.compactMap(all.firstIndex(of:)),
            signatures: signatures,
            closed: closed
        )
    }

    /// A growing addition's draw: an import when `imports` (into one of
    /// the target's files), else a reference of `form`, closing a cycle
    /// when `closes`, beside an old edge when `beside`; the first source,
    /// target and file.
    static func growthDraw(
        imports: Bool,
        closes: Bool,
        beside: Bool,
        form: SyntaxModuleDraft.Form
    ) -> SyntaxModuleEditGen.GrowthDraw {
        SyntaxModuleEditGen.GrowthDraw(
            imports: imports,
            ownFile: false,
            closes: closes,
            beside: beside,
            source: 0,
            target: 0,
            file: 0,
            form: form
        )
    }

    @Test("fresh types in a fresh target: Delta, described as a library holding Fresh.swift alone, text pinned")
    func freshTargetHoldsTheFreshFile() {
        let draft = Self.movable(files: 1, slots: [0: Self.top(file: 0, fileScoped: false)], references: [])
        let draw = Self.freshDraw(
            newTarget: true,
            kinds: [.structType, .enumType],
            signatures: [false, true],
            closed: true
        )

        let edit = SyntaxModuleEditGen.addFresh(draft, draw)

        let text = "struct Fresh0 {\n    let next0: Fresh1\n}\n\nenum Fresh1 {\n    func next1(_ value: Fresh0) {}\n}\n"
        #expect(edit.edited.files["Delta"]?.map(\.name) == ["Fresh.swift"])
        #expect(edit.edited.files["Delta"]?.map(\.source) == [text])
        #expect(edit.edited.files["Alpha"]?.map(\.source) == draft.files["Alpha"]?.map(\.source))
        let delta = edit.edited.describedTargets.last
        #expect(edit.edited.describedTargets.count == 2)
        #expect(delta?.name == "Delta" && delta?.c99name == "Delta" && delta?.type == "library")
        #expect(delta?.path == "Sources/Delta" && delta?.sources == ["Fresh.swift"])
        #expect(edit.labels == [SyntaxModuleEditGen.freshCycle, SyntaxModuleEditGen.freshTarget])
    }

    @Test("a fresh cycle of three in a fresh file renumbers an old 2-cycle; one of two, named after it, doesn't")
    func freshCycleRenumbersAnOldOne() {
        let plain = Self.top(file: 0, fileScoped: false)
        let draft = Self.movable(
            files: 1,
            slots: [0: plain, 1: plain],
            references: [Self.ref(0, 1, .stored), Self.ref(1, 0, .stored)]
        )
        let three = Self.freshDraw(
            newTarget: false,
            kinds: [.protocolType, .classType, .actorType],
            signatures: [false, true, false],
            closed: true
        )
        let two = Self.freshDraw(
            newTarget: false,
            kinds: [.structType, .structType],
            signatures: [false, false],
            closed: true
        )
        let lone = Self.freshDraw(newTarget: false, kinds: [.structType], signatures: [false], closed: true)

        let larger = SyntaxModuleEditGen.addFresh(draft, three)
        let after = SyntaxModuleEditGen.addFresh(draft, two)
        let single = SyntaxModuleEditGen.addFresh(draft, lone)

        let text = "protocol Fresh0 {\n    var next0: Fresh1 { get }\n}\n\nclass Fresh1 {\n"
            + "    func next1(_ value: Fresh2) {}\n}\n\nactor Fresh2 {\n    let next2: Fresh0\n}\n"
        #expect(larger.edited.files["Alpha"]?.map(\.name) == ["Main.swift", "Fresh.swift"])
        #expect(larger.edited.files["Alpha"]?.last?.source == text)
        #expect(larger.edited.describedTargets.map(\.sources) == [["Fresh.swift", "Main.swift"]])
        let file = SyntaxModuleEditGen.freshFile
        #expect(larger.labels == [SyntaxModuleEditGen.freshCycle, file, SyntaxModuleEditGen.freshRenumbers].sorted())
        #expect(after.labels == [SyntaxModuleEditGen.freshCycle, file])
        #expect(single.labels == [file, SyntaxModuleEditGen.loneFresh])
        #expect(single.edited.fresh?.closed == false)
    }

    @Test("an added import bumps a pair its target has, adds one it hasn't, and names no test target from a library")
    func addedImportAddsOrBumpsAPair() {
        let plain = Self.top(file: 0, fileScoped: false)
        let width = SyntaxModuleDraft.slotsPerTarget
        let draft = Self.targets(
            2,
            thirdIsTest: false,
            slots: [0: plain, width: plain],
            references: [Self.ref(0, width, .stored)]
        )
        let tested = Self.targets(3, thirdIsTest: true, slots: [0: plain], references: [])
        let lone = Self.movable(files: 1, slots: [0: plain], references: [])
        let first = Self.growthDraw(imports: true, closes: false, beside: false, form: .stored)
        let second = SyntaxModuleEditGen.GrowthDraw(
            imports: true,
            ownFile: false,
            closes: false,
            beside: false,
            source: 1,
            target: 0,
            file: 0,
            form: .stored
        )

        let bumped = SyntaxModuleEditGen.grow(draft, first)
        let added = SyntaxModuleEditGen.grow(draft, second)
        let refused = SyntaxModuleEditGen.grow(lone, first)

        let twice = "import Beta\nimport Beta\n\nstruct A0 {\n    let ref0: B0\n}\n"
        #expect(bumped.edited.files["Alpha"]?.map(\.source) == [twice])
        #expect(bumped.labels == [SyntaxModuleEditGen.importAdded, SyntaxModuleEditGen.importBumpsPair])
        #expect(added.edited.files["Beta"]?.map(\.source) == ["import Alpha\n\nstruct B0 {\n}\n"])
        #expect(added.labels == [SyntaxModuleEditGen.importAdded, SyntaxModuleEditGen.importAddsPair])
        #expect(refused.labels == [SyntaxModuleEditGen.importRefused + SyntaxModuleEditGen.noImport])
        #expect(refused.edited.addedImport == nil)
        let pairs = SyntaxModuleEditGen.importPairs(tested).map { [$0.source, $0.target] }
        #expect(pairs == [[0, 1], [1, 0], [2, 0], [2, 1]])
    }

    @Test("an import from a file of its own bumps a pair its target names, in Fresh.swift alone, else joins a file")
    func ownFileImportBumpsAPair() {
        let plain = Self.top(file: 0, fileScoped: false)
        let width = SyntaxModuleDraft.slotsPerTarget
        let slots = [0: plain, width: plain]
        let draft = Self.targets(2, thirdIsTest: false, slots: slots, references: [Self.ref(0, width, .stored)])
        let unnamed = Self.targets(2, thirdIsTest: false, slots: slots, references: [])
        let draw = SyntaxModuleEditGen.GrowthDraw(
            imports: true,
            ownFile: true,
            closes: false,
            beside: false,
            source: 1,
            target: 1,
            file: 0,
            form: .stored
        )

        let bumped = SyntaxModuleEditGen.grow(draft, draw)
        let joined = SyntaxModuleEditGen.grow(unnamed, draw)

        let alpha = bumped.edited.files["Alpha"]
        #expect(alpha?.map(\.name) == ["Main.swift", SyntaxModuleDraft.freshFileName])
        #expect(alpha?.map(\.source) == ["import Beta\n\nstruct A0 {\n    let ref0: B0\n}\n", "import Beta\n"])
        #expect(bumped.edited.files["Beta"]?.map(\.source) == ["\nstruct B0 {\n}\n"])
        #expect(bumped.edited.describedTargets.map(\.sources) == [["Fresh.swift", "Main.swift"], ["Main.swift"]])
        let labels = [
            SyntaxModuleEditGen.importAdded, SyntaxModuleEditGen.importBumpsPair, SyntaxModuleEditGen.importOwnFile
        ]
        #expect(bumped.labels == labels.sorted())
        #expect(joined.labels == [SyntaxModuleEditGen.importAdded, SyntaxModuleEditGen.importAddsPair])
        #expect(joined.edited.files["Beta"]?.map(\.source) == ["import Alpha\n\nstruct B0 {\n}\n"])
        #expect(joined.edited.addedImport?.ownFile == false)
    }

    @Test("a closing reference closes a path, joins two old cycles, and is refused with no path or a cycle there")
    func closingReferenceClosesACycle() {
        let plain = Self.top(file: 0, fileScoped: false)
        let slots = [0: plain, 1: plain, 2: plain, 3: plain]
        let path = Self.movable(files: 1, slots: slots, references: [Self.ref(0, 1, .stored)])
        let cycles = Self.movable(
            files: 1,
            slots: slots,
            references: [
                Self.ref(0, 1, .stored), Self.ref(1, 0, .stored), Self.ref(2, 3, .stored), Self.ref(3, 2, .stored),
                Self.ref(1, 2, .stored)
            ]
        )
        let none = Self.movable(files: 1, slots: slots, references: [])
        let closed = Self.movable(files: 1, slots: slots, references: [Self.ref(0, 1, .stored), Self.ref(1, 0, .body)])
        let draw = Self.growthDraw(imports: false, closes: true, beside: false, form: .signature)

        let edit = SyntaxModuleEditGen.grow(path, draw)
        let joined = SyntaxModuleEditGen.grow(cycles, draw)

        #expect(edit.edited.references.last.map { [$0.source, $0.target] } == [1, 0])
        #expect(edit.labels == [SyntaxModuleEditGen.referenceAdded, SyntaxModuleEditGen.closesCycle].sorted())
        #expect(edit.edited.edgeCycles == [[0, 1]] && path.edgeCycles.isEmpty)
        #expect(joined.edited.references.last.map { [$0.source, $0.target] } == [2, 0])
        let labels = [
            SyntaxModuleEditGen.referenceAdded, SyntaxModuleEditGen.closesCycle, SyntaxModuleEditGen.joinsCycles
        ]
        #expect(joined.labels == labels.sorted())
        let refusal = [SyntaxModuleEditGen.closeRefused + SyntaxModuleEditGen.noPath]
        #expect(SyntaxModuleEditGen.grow(none, draw).labels == refusal)
        #expect(SyntaxModuleEditGen.grow(closed, draw).labels == refusal)
    }

    @Test("the edge model keeps a reference to a private type from its file, not from another or a moved extension")
    func edgeModelFollowsPrivacy() {
        let draft = Self.movable(
            files: 2,
            slots: [
                0: Self.top(file: 0, fileScoped: true), 1: Self.top(file: 0, fileScoped: false),
                2: Self.top(file: 1, fileScoped: false)
            ],
            references: [
                Self.ref(1, 0, .stored), Self.ref(0, 1, .stored), Self.ref(2, 0, .stored),
                Self.ref(0, 2, .extensionMember), Self.ref(0, 2, .stored)
            ]
        )
        let draw = Self.growthDraw(imports: false, closes: true, beside: false, form: .stored)

        #expect(draft.edgeReferences.map(\.index) == [0, 1, 4])
        #expect(draft.edgeCycles == [[0, 1]])
        let refusal = [SyntaxModuleEditGen.closeRefused + SyntaxModuleEditGen.noPath]
        #expect(SyntaxModuleEditGen.grow(draft, draw).labels == refusal)
    }

    @Test("a reference beside an old edge is added only where it gives that edge a kind it lacks")
    func besideReferenceAddsAKind() {
        let plain = Self.top(file: 0, fileScoped: false)
        let draft = Self.movable(files: 1, slots: [0: plain, 1: plain], references: [Self.ref(0, 1, .stored)])
        let requirement = Self.movable(
            files: 1,
            slots: [0: Self.protocolTop(file: 0), 1: plain],
            references: [Self.ref(0, 1, .stored)]
        )
        let hidden = Self.movable(
            files: 2,
            slots: [0: Self.top(file: 0, fileScoped: true), 1: plain],
            references: [Self.ref(0, 1, .stored)]
        )
        let draw = { (form: SyntaxModuleDraft.Form) in
            Self.growthDraw(imports: false, closes: false, beside: true, form: form)
        }
        let beside = [SyntaxModuleEditGen.besideEdge, SyntaxModuleEditGen.referenceAdded].sorted()
        let refusal = [SyntaxModuleEditGen.besideRefused + SyntaxModuleEditGen.noEdge]

        #expect(SyntaxModuleEditGen.grow(draft, draw(.signature)).labels == beside)
        #expect(SyntaxModuleEditGen.grow(draft, draw(.alias)).labels == beside)
        #expect(SyntaxModuleEditGen.grow(draft, draw(.stored)).labels == refusal)
        #expect(SyntaxModuleEditGen.grow(requirement, draw(.signature)).labels == refusal)
        #expect(SyntaxModuleEditGen.grow(requirement, draw(.body)).labels == beside)
        #expect(SyntaxModuleEditGen.grow(hidden, draw(.extensionMember)).labels == refusal)
        #expect(SyntaxModuleEditGen.grow(hidden, draw(.signature)).labels == beside)
    }

    @Test("a reference into another target that its target doesn't import adds a module pair")
    func referenceIntoAnotherTargetAddsAPair() {
        let plain = Self.top(file: 0, fileScoped: false)
        let width = SyntaxModuleDraft.slotsPerTarget
        let draft = Self.targets(2, thirdIsTest: false, slots: [0: plain, width: plain], references: [])

        let draw = Self.growthDraw(imports: false, closes: false, beside: false, form: .stored)

        let edit = SyntaxModuleEditGen.grow(draft, draw)

        #expect(edit.edited.references.last.map { [$0.source, $0.target] } == [0, width])
        #expect(edit.edited.files["Alpha"]?.map(\.source) == ["import Beta\n\nstruct A0 {\n    let ref0: B0\n}\n"])
        let labels = [
            SyntaxModuleEditGen.referenceAdded,
            SyntaxModuleEditGen.crossReference,
            SyntaxModuleEditGen.referenceAddsPair
        ]
        #expect(edit.labels == labels.sorted())
    }
}
