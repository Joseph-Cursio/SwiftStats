//
//  SyntaxDraftModelTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `SyntaxDraftModel` (M7b PBT round 2, design §4.1:
//  a reference agrees with a hand-worked input before it judges the
//  product): hand-built drafts whose every stored type, with its identity,
//  kind, `isTest` and place, is worked out by hand from the draft's text
//  and the sections the model's header names.
//

@testable import SwiftStatsCore
import Testing

/// The types reference agrees with hand-worked drafts (design D12: a
/// reference has examples of its own).
@Suite("Syntax draft model")
struct SyntaxDraftModelTests {
    /// A slot the package doesn't declare.
    private static let absent = SyntaxModuleDraft.Slot(
        present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
    )

    /// A held slot.
    private static func slot(
        _ kind: SyntaxModuleDraft.Kind,
        file: Int,
        parent: Int,
        inExtension: Bool,
        fileScoped: Bool
    ) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true, kind: kind, file: file, parent: parent, inExtension: inExtension, fileScoped: fileScoped
        )
    }

    /// A stored type the model should give.
    private static func type(
        _ module: String,
        _ typePath: String,
        _ kind: String,
        at place: (file: String, line: Int),
        typeFile: SyntaxDraftModel.Clause = .specified(""),
        localTo: SyntaxDraftModel.Enclosing? = nil
    ) -> SyntaxDraftModel.StoredType {
        SyntaxDraftModel.StoredType(
            module: module,
            typePath: typePath,
            typeFile: typeFile,
            kindClass: kind == SyntaxDraftModel.groupKind ? .extensionGroup : .nominal,
            localTo: localTo,
            kind: kind,
            isTest: module == "gamma-kit",
            file: place.file,
            line: place.line
        )
    }

    /// The three-target draft of `threeTargetsTypes`: files named in NFD,
    /// the third a test target.
    private static func threeTargets() -> SyntaxModuleDraft {
        let alpha = [
            slot(.structType, file: 0, parent: 0, inExtension: false, fileScoped: false),
            slot(.classType, file: 1, parent: 0, inExtension: true, fileScoped: false),
            slot(.structType, file: 1, parent: 2, inExtension: false, fileScoped: true),
            slot(.actorType, file: 0, parent: 2, inExtension: false, fileScoped: false),
            absent
        ]
        let beta = [slot(.protocolType, file: 0, parent: 0, inExtension: false, fileScoped: false)]
            + Array(repeating: absent, count: 4)
        let gamma = [
            slot(.structType, file: 0, parent: 0, inExtension: false, fileScoped: true),
            slot(.structType, file: 0, parent: 1, inExtension: false, fileScoped: false)
        ]
            + Array(repeating: absent, count: 3)
        let local = { (host: Int, name: Int, target: Int, form: SyntaxModuleDraft.Form, sibling: Bool) in
            SyntaxModuleDraft.Local(
                host: host, name: name, target: target, form: form, sibling: sibling, sameTarget: true
            )
        }
        let group = { (module: Int, extended: Int, external: Bool, file: Int, target: Int, nested: Bool) in
            SyntaxModuleDraft.Group(
                module: module, extended: extended, external: external, file: file, target: target, nested: nested
            )
        }
        return SyntaxModuleDraft(
            targetCount: 3,
            thirdIsTest: true,
            fileCounts: [2, 1, 1],
            nfdFiles: true,
            slots: alpha + beta + gamma,
            references: [
                SyntaxModuleDraft.Reference(source: 2, target: 0, form: .extensionMember),
                SyntaxModuleDraft.Reference(source: 1, target: 0, form: .stored),
                SyntaxModuleDraft.Reference(source: 3, target: 0, form: .extensionMember),
                SyntaxModuleDraft.Reference(source: 10, target: 11, form: .conformance)
            ],
            locals: [
                local(0, 1, 1, .stored, false), local(3, 9, 1, .stored, true), local(5, 2, 0, .signature, false),
                local(2, 3, 0, .stored, false)
            ],
            groups: [
                group(0, 0, false, 1, 0, true), group(0, 0, false, 0, 1, false), group(2, 0, true, 0, 10, true),
                group(1, 1, false, 0, 0, false)
            ],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [SyntaxModuleDraft.Twin(place: 0, file: 0, kind: .enumType)],
            shadow: .absent
        )
    }

    /// Each type's every field as spelled, by Unicode scalars: `==` on a
    /// `String` reads canonical equivalence, so it can't tell an NFD path
    /// or `typeFile` from its NFC spelling, which the draft's NFD files
    /// are here to tell apart.
    private static func spelled(_ types: [SyntaxDraftModel.StoredType]) -> [[Unicode.Scalar]] {
        types.map { Array($0.description.unicodeScalars) }
    }

    @Test("""
        a hand-worked three-target draft stores each slot, twin-merged in the walk's order, each local in its own \
        function, each group's struct, and each group at its first fact in code point order, the invisible \
        private type's extensions among them and a private type's extension in its own file not
        """)
    func threeTargetsTypes() {
        // Alpha's files are `Ze\u{301}ro.swift` (file 0) and `Zf.swift`
        // (file 1): NFC orders `Zf` first, code points `Ze\u{301}ro` first.
        // Zéro: `struct A0` (2) with functions `local0` (`Local1`, 4) and
        // `local1` (`Local1`, 9); `extension A2` (15), `extension A2.A3`
        // (19), `extension Array` (23). Zf: `private struct A2` (2) with
        // `local3` (`Local3`, 4) and `actor A3` (8); `extension A0` (12)
        // holding `class A1` (13); `extension Array` (18) holding `Inner0`
        // (20); `#if TWIN` `enum A0` (24). Beta's `Ze\u{301}ro.swift`:
        // `import Alpha`, `protocol B0` (3), free `local2` (`Local2`, 7),
        // `extension String` (12). gamma-kit's, a test target's:
        // `private struct G0` (2), `struct G1` (5), `extension G0: G1` (8),
        // in `G0`'s own file, so no group, `extension Double` (10) holding
        // `Inner2` (12).
        let alphaZero = "Sources/Alpha/Ze\u{301}ro.swift"
        let alphaZf = "Sources/Alpha/Zf.swift"
        let betaZero = "Sources/Beta/Ze\u{301}ro.swift"
        let gammaZero = "Tests/gamma-kit/Ze\u{301}ro.swift"
        let group = SyntaxDraftModel.groupKind
        let function = { (module: String, host: String?, name: String) in
            SyntaxDraftModel.Enclosing(module: module, host: host, function: name)
        }
        let expected = [
            // NFC puts the twin in `Zf` first: its kind and place win.
            Self.type("Alpha", "A0", "enum", at: (alphaZf, 24)),
            Self.type("Alpha", "A0.A1", "class", at: (alphaZf, 13)),
            Self.type("Alpha", "A2", "struct", at: (alphaZf, 2), typeFile: .specified(alphaZf)),
            Self.type("Alpha", "A2.A3", "actor", at: (alphaZf, 8), typeFile: .specified(alphaZf)),
            Self.type("Alpha", "Array.Inner0", "struct", at: (alphaZf, 20)),
            Self.type("Alpha", "Local1", "struct", at: (alphaZero, 4), localTo: function("Alpha", "A0", "local0")),
            Self.type("Alpha", "Local1", "struct", at: (alphaZero, 9), localTo: function("Alpha", "A0", "local1")),
            // In `private` `A2`'s method, but not itself `private`: no
            // `typeFile` (Spec §2.2's Key; ruled 2026-12-11).
            Self.type("Alpha", "Local3", "struct", at: (alphaZf, 4), localTo: function("Alpha", "A2", "local3")),
            // `A2` is private in `Zf`, so `Zéro`'s extensions of it and of
            // `A2.A3` are groups.
            Self.type("Alpha", "A2", group, at: (alphaZero, 15)),
            Self.type("Alpha", "A2.A3", group, at: (alphaZero, 19)),
            // Code points put `Zéro`'s fact first, NFC would put `Zf`'s.
            Self.type("Alpha", "Array", group, at: (alphaZero, 23)),
            Self.type("Beta", "B0", "protocol", at: (betaZero, 3)),
            Self.type("Beta", "Local2", "struct", at: (betaZero, 7), localTo: function("Beta", nil, "local2")),
            Self.type("Beta", "String", group, at: (betaZero, 12)),
            Self.type("gamma-kit", "Double.Inner2", "struct", at: (gammaZero, 12)),
            // `G0` is private in an NFD-named file: its `typeFile` keeps
            // the NFD spelling.
            Self.type("gamma-kit", "G0", "struct", at: (gammaZero, 2), typeFile: .specified(gammaZero)),
            Self.type("gamma-kit", "G1", "struct", at: (gammaZero, 5)),
            Self.type("gamma-kit", "Double", group, at: (gammaZero, 10))
        ]

        let types = SyntaxDraftModel.types(of: Self.threeTargets())

        #expect(types == expected)
        #expect(Self.spelled(types) == Self.spelled(expected))
        #expect(Set(types.map(\.key)).count == types.count)
    }

    @Test("a twin in its type's own file follows it, so the type keeps its kind and place")
    func twinInOneFileFollows() {
        // One file, `Main.swift`: `class A0` (2), then `#if TWIN` (5) and
        // `protocol A0` (6).
        let slots = [Self.slot(.classType, file: 0, parent: 0, inExtension: false, fileScoped: false)]
            + Array(repeating: Self.absent, count: SyntaxModuleGen.poolSize - 1)
        let draft = SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: slots,
            references: [],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [SyntaxModuleDraft.Twin(place: 0, file: 2, kind: .protocolType)],
            shadow: .absent
        )

        let expected = [Self.type("Alpha", "A0", "class", at: ("Sources/Alpha/Main.swift", 2))]

        #expect(SyntaxDraftModel.types(of: draft) == expected)
    }

    @Test("the walk's order compares files by NFC, then code points, then lines; a group's facts by code points")
    func orders() {
        let zero = "Sources/Alpha/Ze\u{301}ro.swift"
        let composed = "Sources/Alpha/Z\u{E9}ro.swift"
        let sibling = "Sources/Alpha/Zf.swift"

        #expect(SyntaxDraftModel.walkPrecedes((sibling, 9), (zero, 1)))
        #expect(SyntaxDraftModel.walkPrecedes((zero, 1), (sibling, 9)) == false)
        #expect(SyntaxDraftModel.walkPrecedes((zero, 3), (composed, 1)))
        #expect(SyntaxDraftModel.walkPrecedes((sibling, 1), (sibling, 2)))
        #expect(SyntaxDraftModel.factPrecedes((zero, 9), (sibling, 1)))
        #expect(SyntaxDraftModel.factPrecedes((sibling, 1), (composed, 1)))
        #expect(SyntaxDraftModel.factPrecedes((sibling, 2), (sibling, 1)) == false)
    }
}
