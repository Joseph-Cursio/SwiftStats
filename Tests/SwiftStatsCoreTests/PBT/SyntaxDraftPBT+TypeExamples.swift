//
//  SyntaxDraftPBT+TypeExamples.swift
//  SwiftStatsCoreTests
//
//  The named examples of `storedTypesAreTheDraftsTypes` (M7b PBT round 2,
//  R2.1), each a hand-built draft measured and passed to the property's
//  shared check: a struct nested in a group's extension keeps the group's
//  path (J2); a twin later in the walk's order than its type leaves the
//  type its first declaration's kind and place, though code point order
//  would put the twin first; and two locals of one name in two functions
//  of one host are two identities. The last two drafts (`twinDraft`,
//  `siblingLocalsDraft`) also feed planted defect meta-tests in
//  `+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// A slot the package doesn't declare.
    static let absent = SyntaxModuleDraft.Slot(
        present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
    )

    /// A target's file count when it has two files.
    static let twoFiles = 2

    /// A held top-level slot of `kind` in file `file`.
    static func topLevel(
        _ kind: SyntaxModuleDraft.Kind,
        file: Int,
        fileScoped: Bool
    ) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true, kind: kind, file: file, parent: 0, inExtension: false, fileScoped: fileScoped
        )
    }

    /// A one-target draft (`Alpha`) of `files.count` files, named in NFD
    /// when `files.nfd`, holding `held` as its first slots.
    static func alphaDraft(
        files: (count: Int, nfd: Bool),
        held: [SyntaxModuleDraft.Slot],
        locals: [SyntaxModuleDraft.Local],
        groups: [SyntaxModuleDraft.Group],
        twins: [SyntaxModuleDraft.Twin]
    ) -> SyntaxModuleDraft {
        SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [files.count, 1, 1],
            nfdFiles: files.nfd,
            slots: held + Array(repeating: absent, count: SyntaxModuleGen.poolSize - held.count),
            references: [],
            locals: locals,
            groups: groups,
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: twins,
            shadow: .absent
        )
    }

    /// What a scan of `draft`'s package measures, as the property measures
    /// it.
    static func measured(_ draft: SyntaxModuleDraft) throws -> ScanMeasurements {
        let made = try CouplingPackage(draft)
        defer { made.remove() }
        return PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: configuration,
            moduleNames: made.names,
            platformTable: table
        )
    }

    /// `twinInLaterFileTakesFirstKind`'s draft, which the twin's planted
    /// defect meta-test in `+Defects` shares: `Zf.swift`, first in NFC
    /// order, holds `class A0` (2); `Ze\u{301}ro.swift`, first by code
    /// points, holds `#if TWIN`, then A0 again as an `enum`.
    static func twinDraft() -> SyntaxModuleDraft {
        let held = [Self.topLevel(.classType, file: 1, fileScoped: false)]
        let twin = SyntaxModuleDraft.Twin(place: 0, file: 0, kind: .enumType)
        return Self.alphaDraft(files: (Self.twoFiles, true), held: held, locals: [], groups: [], twins: [twin])
    }

    /// `siblingLocalsShareNoIdentity`'s draft, which the `localTo`
    /// planted defect meta-test in `+Defects` shares: `Main.swift` holds
    /// `struct A0` with `func local0()` and `func local1()`, each
    /// declaring `struct Local1` with `let ref: A0`.
    static func siblingLocalsDraft() -> SyntaxModuleDraft {
        let held = [Self.topLevel(.structType, file: 0, fileScoped: false)]
        let locals = [false, true].map { sibling in
            SyntaxModuleDraft.Local(host: 0, name: 1, target: 0, form: .stored, sibling: sibling, sameTarget: true)
        }
        return Self.alphaDraft(files: (1, false), held: held, locals: locals, groups: [], twins: [])
    }

    @Test("a struct nested in a group's extension, and a type in its parent's extension, keep their paths")
    func nestedInGroupKeepsItsPath() throws {
        // `Main.swift`: `struct A0` (2), `extension A0` holding `struct A1`,
        // and `extension Array` holding `struct Inner0`.
        let held = [
            Self.topLevel(.structType, file: 0, fileScoped: false),
            SyntaxModuleDraft.Slot(
                present: true, kind: .structType, file: 0, parent: 0, inExtension: true, fileScoped: false
            )
        ]
        let group = SyntaxModuleDraft.Group(module: 0, extended: 0, external: false, file: 0, target: 0, nested: true)
        let draft = Self.alphaDraft(files: (1, false), held: held, locals: [], groups: [group], twins: [])
        let measured = try Self.measured(draft)
        let types = measured.coupling.report.types

        #expect(Self.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(types.contains { $0.typePath == "Array.Inner0" && $0.kindClass == .nominal })
        #expect(types.contains { $0.typePath == "A0.A1" && $0.kindClass == .nominal })
        #expect(types.contains { $0.typePath == "Array" && $0.kindClass == .group })
    }

    @Test("a twin later in the walk's order than its type leaves it its first declaration's kind and place")
    func twinInLaterFileTakesFirstKind() throws {
        let draft = Self.twinDraft()
        let measured = try Self.measured(draft)
        let types = measured.coupling.report.types

        #expect(Self.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(
            types.contains { type in
                type.typePath == "A0" && type.kind == .classType
                    && Self.spelledAlike(type.file, "Sources/Alpha/Zf.swift")
            }
        )
    }

    @Test("two locals of one name in two functions of one host are two identities, each with its own localTo")
    func siblingLocalsShareNoIdentity() throws {
        let draft = Self.siblingLocalsDraft()
        let measured = try Self.measured(draft)
        let types = measured.coupling.report.types
        let shared = types.filter { $0.typePath == "Local1" }

        #expect(Self.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(shared.count == 2)
        #expect(Set(shared.map(\.localTo)).count == 2)
        #expect(shared.allSatisfy { $0.localTo.isEmpty == false })
    }
}
