//
//  SyntaxDraftPBT+EdgeExamples.swift
//  SwiftStatsCoreTests
//
//  The named examples of `storedEdgesAreTheDraftsReferences` (M7b PBT
//  round 2, R2.2), each a hand-built draft measured and passed to the
//  property's shared check: a member typed through the source's typealias
//  gives one edge of two kinds; a reference into another target gives no
//  edge (edges are module-local, Spec §9.4); and a reference into a
//  `private` family from another file gives none, while one from the
//  family's own file does (Spec §2.2, §7.3). The typealias draft
//  (`aliasDraft`) also feeds two planted defect meta-tests in
//  `+EdgeValueDefects`.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// The targets `pairDraft` holds: `Alpha` and `Beta`.
    static let pairTargets = 2

    /// A reference from the slot at `source` to the one at `target`.
    static func refer(
        _ source: Int,
        _ target: Int,
        _ form: SyntaxModuleDraft.Form
    ) -> SyntaxModuleDraft.Reference {
        SyntaxModuleDraft.Reference(source: source, target: target, form: form)
    }

    /// A held top-level struct at offset `offset` of its target, in file
    /// `file` (a slot whose parent is itself is top level).
    static func topStruct(at offset: Int, file: Int, fileScoped: Bool) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true, kind: .structType, file: file, parent: offset, inExtension: false, fileScoped: fileScoped
        )
    }

    /// A two-target draft (`Alpha`, `Beta`), one file each, holding
    /// `alpha` and `beta` as each target's first slots, with `references`.
    static func pairDraft(
        alpha: [SyntaxModuleDraft.Slot],
        beta: [SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference]
    ) -> SyntaxModuleDraft {
        let width = SyntaxModuleDraft.slotsPerTarget
        let slots = alpha + Array(repeating: absent, count: width - alpha.count)
            + beta + Array(repeating: absent, count: SyntaxModuleGen.poolSize - width - beta.count)
        return SyntaxModuleDraft(
            targetCount: pairTargets,
            thirdIsTest: false,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: slots,
            references: references,
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [],
            shadow: .absent
        )
    }

    /// `aliasGivesTypealiasAndStored`'s draft, which two planted defect
    /// meta-tests in `+EdgeValueDefects` share: `Main.swift` holds `struct
    /// A0`, with `typealias Alias0 = A1` and `let via0: Alias0`, then
    /// `struct A1`.
    static func aliasDraft() -> SyntaxModuleDraft {
        let held = [0, 1].map { Self.topStruct(at: $0, file: 0, fileScoped: false) }
        return Self.alphaDraft(files: (1, false), held: held, locals: [], groups: [], twins: [])
            .adding([Self.refer(0, 1, .alias)])
    }

    @Test("a member typed through the source's typealias gives one edge, typealias and stored_property")
    func aliasGivesTypealiasAndStored() throws {
        let draft = Self.aliasDraft()
        let report = try Self.measured(draft).coupling.report

        #expect(Self.checkEdges(of: draft, report: report))
        #expect(report.typeEdges.count == 1)
        #expect(
            report.typeEdges.contains { edge in
                edge.source.typePath == "A0" && edge.target.typePath == "A1"
                    && edge.kinds == [.storedProperty, .typeAlias]
            }
        )
    }

    @Test("a reference into another target gives no edge, while one inside the target does")
    func crossTargetGivesNoEdge() throws {
        // `Alpha/Main.swift`: `import Beta`, `struct A0` with `let ref0:
        // B0` and `func sig1(_ value: B0)`, `struct A1` with `let ref2:
        // A0`. `Beta/Main.swift`: `struct B0`.
        let draft = Self.pairDraft(
            alpha: [0, 1].map { Self.topStruct(at: $0, file: 0, fileScoped: false) },
            beta: [Self.topStruct(at: 0, file: 0, fileScoped: false)],
            references: [Self.refer(0, 5, .stored), Self.refer(0, 5, .signature), Self.refer(1, 0, .stored)]
        )
        let report = try Self.measured(draft).coupling.report
        let edges = report.typeEdges

        #expect(Self.checkEdges(of: draft, report: report))
        #expect(edges.count == 1)
        #expect(edges.contains { $0.source.typePath == "A1" && $0.target.typePath == "A0" })
        #expect(edges.allSatisfy { $0.source.module == "Alpha" && $0.target.module == "Alpha" })
    }

    @Test("a reference into a private family from another file gives no edge, one from its own file does")
    func privateFamilyFromAnotherFileGivesNoEdge() throws {
        // `Main.swift`: `private struct A0`, `struct A2` with `let ref1:
        // A0`. `extra.swift`: `struct A1` with `let ref0: A0`.
        let held = [
            Self.topStruct(at: 0, file: 0, fileScoped: true),
            Self.topStruct(at: 1, file: 1, fileScoped: false),
            Self.topStruct(at: 2, file: 0, fileScoped: false)
        ]
        let draft = Self.alphaDraft(files: (2, false), held: held, locals: [], groups: [], twins: [])
            .adding([Self.refer(1, 0, .stored), Self.refer(2, 0, .stored)])
        let report = try Self.measured(draft).coupling.report

        #expect(Self.checkEdges(of: draft, report: report))
        #expect(report.typeEdges.count == 1)
        #expect(
            report.typeEdges.contains { edge in
                edge.source.typePath == "A2" && edge.target.typePath == "A0" && edge.kinds == [.storedProperty]
            }
        )
        #expect(report.typeEdges.contains { $0.source.typePath == "A1" } == false)
    }
}
