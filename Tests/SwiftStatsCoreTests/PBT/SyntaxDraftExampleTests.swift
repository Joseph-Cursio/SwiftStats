//
//  SyntaxDraftExampleTests.swift
//  SwiftStatsCoreTests
//
//  Examples of the syntax draft properties past each one's three named
//  ones (`SyntaxDraftPBT`), each calling its property's shared check: a
//  local type in a method of a `private` family has no `typeFile`, as the
//  owner ruled on 2026-12-11 (M7b design §3.6; Spec §2.2's Key adds a file
//  only for a type itself declared `private` or `fileprivate`).
//

@testable import SwiftStatsCore
import Testing

/// More examples of the syntax draft properties.
@Suite("Syntax draft: more examples")
struct SyntaxDraftExampleTests {
    @Test("a local type in a method of a private family has no typeFile, while the family's type has its file")
    func privateFamilyLocalHasNoTypeFile() throws {
        // `Main.swift`: `private struct A0` (2) with `func local0()`
        // declaring `struct Local3`.
        let held = [SyntaxDraftPBT.topLevel(.structType, file: 0, fileScoped: true)]
        let local = SyntaxModuleDraft.Local(
            host: 0, name: 3, target: 0, form: .stored, sibling: false, sameTarget: true
        )
        let draft = SyntaxDraftPBT.alphaDraft(files: (1, false), held: held, locals: [local], groups: [], twins: [])
        let measured = try SyntaxDraftPBT.measured(draft)
        let types = measured.coupling.report.types

        #expect(SyntaxDraftPBT.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(types.contains { $0.typePath == "Local3" && $0.localTo.isEmpty == false && $0.typeFile.isEmpty })
        #expect(types.contains { $0.typePath == "A0" && $0.typeFile == "Sources/Alpha/Main.swift" })
    }
}
