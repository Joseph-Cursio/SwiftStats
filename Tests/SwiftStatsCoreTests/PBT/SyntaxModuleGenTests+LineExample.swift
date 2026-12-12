//
//  SyntaxModuleGenTests+LineExample.swift
//  SwiftStatsCoreTests
//
//  The example pinning the lines a hand-built draft's rendering reports
//  (M7b, design §2.3's group place, §2.4's first reference;
//  `SyntaxModuleRendering+Lines`), every mark's target, file and line
//  worked out by hand from its text.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    @Test("a hand-built draft reports each declaration's and reference's file and line")
    func linesOfAHandBuiltDraft() {
        // One target of two files: a struct `A0` in the first, a class
        // `A1` nested in it through an extension and a protocol `A2` in the
        // second; references of form stored, alias (`A0` to `A2`), body
        // (`A2` to `A0`), inherit (`A1` to `A2`) and extension member (`A0`
        // to `A1`); a local type in a function of `A0` whose method takes
        // `A2`; a group extending `String` with a nested struct; and a twin
        // of `A0`. The first file imports `Foundation`.
        let absent = SyntaxModuleDraft.Slot(
            present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
        )
        let held = { (kind: SyntaxModuleDraft.Kind, file: Int, parent: Int, inExtension: Bool) in
            SyntaxModuleDraft.Slot(
                present: true, kind: kind, file: file, parent: parent, inExtension: inExtension, fileScoped: false
            )
        }
        let fixed = [
            held(.structType, 0, 4, false), held(.classType, 1, 0, true), held(.protocolType, 1, 4, false)
        ]
        let refer = { (source: Int, target: Int, form: SyntaxModuleDraft.Form) in
            SyntaxModuleDraft.Reference(source: source, target: target, form: form)
        }
        let bare = Array(repeating: SyntaxModuleDraft.Imports.bare, count: SyntaxModuleGen.fileSlots - 1)
        let draft = SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [2, 1, 1],
            nfdFiles: false,
            slots: fixed + Array(repeating: absent, count: SyntaxModuleGen.poolSize - fixed.count),
            references: [
                refer(0, 2, .stored), refer(0, 2, .alias), refer(2, 0, .body), refer(1, 2, .inherit),
                refer(0, 1, .extensionMember)
            ],
            locals: [
                SyntaxModuleDraft.Local(
                    host: 0, name: 0, target: 2, form: .signature, sibling: false, sameTarget: false
                )
            ],
            groups: [
                SyntaxModuleDraft.Group(module: 0, extended: 1, external: false, file: 1, target: 0, nested: true)
            ],
            imports: [.foundation] + bare,
            twins: [SyntaxModuleDraft.Twin(place: 0, file: 0, kind: .structType)],
            shadow: .absent
        )

        let lines = draft.lines

        let main = { (line: Int) in SyntaxModuleRendering.Line(target: 0, file: 0, line: line) }
        let extra = { (line: Int) in SyntaxModuleRendering.Line(target: 0, file: 1, line: line) }
        let expected: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line] = [
            .slot(0): main(3), .reference(0): main(4), .reference(1): main(5), .aliased(1): main(6),
            .local(0): main(8), .localMember(0): main(9), .head(.reference(4)): main(14), .reference(4): main(15),
            .slot(2): extra(2), .head(.slot(1)): extra(5), .slot(1): extra(6), .reference(3): extra(6),
            .head(.reference(2)): extra(10), .reference(2): extra(12),
            .group(0): extra(17), .groupMember(0): extra(18), .groupInner(0): extra(19), .twin(0): extra(23)
        ]
        #expect(lines == expected)
        #expect(Self.lineFindings(draft).isEmpty)
        #expect(draft.path(of: extra(23)) == "Sources/Alpha/extra.swift")
    }
}
