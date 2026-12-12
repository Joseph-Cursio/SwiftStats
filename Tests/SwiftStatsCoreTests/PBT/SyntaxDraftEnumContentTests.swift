//
//  SyntaxDraftEnumContentTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of what fills an enum `ce` target in `SyntaxDraftModel`'s
//  per-type values (M7b PBT round 2, design §4.1: a reference agrees with
//  a hand-worked input before it judges the product), for the branches the
//  values draft has no slot for (r2p1-10 review): the `Shadow`'s use, in
//  each form, from an enum and from a struct or protocol whose twin enum
//  is read first; a merging extension member of such a struct; and a local
//  type of such a struct or protocol, the protocol's placed in a free
//  function. Each draft is one target, `Alpha`, of two files: `A1`, the
//  slot under test, in `extra.swift`; `struct A2` in `Main.swift`, storing
//  `ref0: A1`; a twin `enum A1 {}`, when drawn, in `Main.swift`, read
//  first. A `Shadow` shadows the unheld slot 0, so nothing is named
//  `Bool`, and its use (`plat`, naming `Swift.Bool`) goes to `A1`: offset
//  (0 + 1 + 0 % 4) % 5. The use names a platform type, so no edge (Spec
//  §7.3); it only fills `A1`.
//

import Testing

/// The value reference reads an enum target's content as its header says
/// (design D12: a reference has examples of its own).
@Suite("Syntax draft enum content")
struct SyntaxDraftEnumContentTests {
    /// One draft of the Shadow test: `A1`'s kind, whether a twin enum is
    /// read first, the Shadow's form (none without one), and the classes
    /// `A1` should be admitted as `A2`'s target.
    private struct ShadowCase: CustomStringConvertible {
        /// `A1`'s declared kind.
        let kind: SyntaxModuleDraft.Kind
        /// Whether a twin `enum A1 {}` is read first.
        let twin: Bool
        /// The Shadow's form; nil for no Shadow.
        let form: SyntaxModuleDraft.Form?
        /// `A1`'s admitted classes as `A2`'s target.
        let classes: Set<SyntaxDraftModel.TargetClass>

        /// The case, readable.
        var description: String {
            "\(kind) twin \(twin) shadow \(form.map { "\($0)" } ?? "none")"
        }

        init(
            _ kind: SyntaxModuleDraft.Kind,
            _ twin: Bool,
            _ form: SyntaxModuleDraft.Form?,
            _ classes: Set<SyntaxDraftModel.TargetClass>
        ) {
            self.kind = kind
            self.twin = twin
            self.form = form
            self.classes = classes
        }
    }

    /// The type under test.
    private static let alpha1 = SyntaxDraftModel.Key(module: "Alpha", typePath: "A1", kindClass: .nominal, localTo: nil)
    /// The struct that stores it.
    private static let alpha2 = SyntaxDraftModel.Key(module: "Alpha", typePath: "A2", kindClass: .nominal, localTo: nil)

    /// A one-target draft: `A1` of `kind` in `extra.swift`, with a twin
    /// enum read first when `twin`; `struct A2` storing it; `extra`
    /// references after that one; a `Shadow` whose use `A1` makes in
    /// `form`, when given; `locals`.
    private static func draft(
        _ kind: SyntaxModuleDraft.Kind,
        twin: Bool,
        shadow form: SyntaxModuleDraft.Form?,
        extra: [SyntaxModuleDraft.Reference] = [],
        locals: [SyntaxModuleDraft.Local] = []
    ) -> SyntaxModuleDraft {
        let absent = SyntaxModuleDraft.Slot(
            present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
        )
        let held = { (kind: SyntaxModuleDraft.Kind, file: Int, parent: Int) in
            SyntaxModuleDraft.Slot(
                present: true, kind: kind, file: file, parent: parent, inExtension: false, fileScoped: false
            )
        }
        let alpha = [absent, held(kind, 1, 1), held(.structType, 0, 2), absent, absent]
        let shadow = form.map { SyntaxModuleDraft.Shadow(present: true, module: 0, place: 0, source: 0, form: $0) }
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [2, 1, 1],
            nfdFiles: false,
            slots: alpha + Array(repeating: absent, count: SyntaxModuleGen.poolSize - alpha.count),
            references: [SyntaxModuleDraft.Reference(source: 2, target: 1, form: .stored)] + extra,
            locals: locals,
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: twin ? [SyntaxModuleDraft.Twin(place: 1, file: 0, kind: .enumType)] : [],
            shadow: shadow ?? .absent
        )
    }

    /// Values with the model's `values(of:)`, keyed.
    private static func keyed(
        _ values: [SyntaxDraftModel.TypeValues]
    ) -> [SyntaxDraftModel.Key: SyntaxDraftModel.TypeValues] {
        Dictionary(values.map { ($0.key, $0) }) { first, _ in first }
    }

    /// A type's expected values: its targets with their classes, its
    /// in-edge sources' number, whether its kind has no cohesion.
    private static func expect(
        _ key: SyntaxDraftModel.Key,
        _ targets: [(key: SyntaxDraftModel.Key, classes: Set<SyntaxDraftModel.TargetClass>)],
        caWithinModule: Int,
        cohesionless: Bool
    ) -> SyntaxDraftModel.TypeValues {
        SyntaxDraftModel.TypeValues(
            key: key,
            ceTotal: targets.count,
            split: SyntaxDraftModel.CeSplit(
                targets: targets.map { SyntaxDraftModel.CeTarget(key: $0.key, admitted: $0.classes) }
            ),
            caWithinModule: caWithinModule,
            cohesion: SyntaxDraftModel.Cohesion(notApplicable: cohesionless)
        )
    }

    /// The two types of a draft with no extra reference or local: `A1`, a
    /// merged enum (its own kind, or its twin's, read first), naming
    /// nothing, stored by `A2`; `A2` naming `A1` alone, as `classes` say.
    private static func pair(_ classes: Set<SyntaxDraftModel.TargetClass>) -> [SyntaxDraftModel.TypeValues] {
        [
            expect(alpha1, [], caWithinModule: 1, cohesionless: true),
            expect(alpha2, [(alpha1, classes)], caWithinModule: 0, cohesionless: false)
        ]
    }

    @Test("""
        the Shadow's use fills an enum in every form; a twin enum read first is filled by it as a method, or in a \
        protocol as any member, and left between two classes by a struct's stored property alone
        """)
    func shadowUse() {
        // Worked by hand. An enum's `case plat(Swift.Bool)`, method or body
        // method is a case or a member (Spec §9.4, §2.3). A struct's
        // `func plat` is a member of the merged enum; its `let plat` a
        // stored property alone (the header's unspecified clause). A
        // protocol's `var plat: Swift.Bool { get }` and `func plat(_:)`
        // are a computed property and a method (§2.3, §2.4); its body form
        // is a method in `extension A1` in `extra.swift`, which merges.
        let cases = [
            ShadowCase(.enumType, false, nil, [.namespace]),
            ShadowCase(.enumType, false, .stored, [.concrete]),
            ShadowCase(.enumType, false, .signature, [.concrete]),
            ShadowCase(.enumType, false, .body, [.concrete]),
            ShadowCase(.structType, true, nil, [.namespace]),
            ShadowCase(.structType, true, .signature, [.concrete]),
            ShadowCase(.structType, true, .body, [.concrete]),
            ShadowCase(.structType, true, .stored, [.namespace, .concrete]),
            ShadowCase(.protocolType, true, nil, [.namespace]),
            ShadowCase(.protocolType, true, .stored, [.concrete]),
            ShadowCase(.protocolType, true, .signature, [.concrete]),
            ShadowCase(.protocolType, true, .body, [.concrete])
        ]
        for shadowCase in cases {
            let draft = Self.draft(shadowCase.kind, twin: shadowCase.twin, shadow: shadowCase.form)
            let expected = Self.pair(shadowCase.classes)

            let values = SyntaxDraftModel.values(of: draft)

            #expect(Self.keyed(values) == Self.keyed(expected), "\(shadowCase): \(values)")
            #expect(values.count == expected.count, "\(shadowCase)")
        }
    }

    @Test("a merging extension member of a struct whose twin enum is read first fills the merged enum")
    func foreignExtensionMember() {
        // `extension A1 { var ext1: A2? { nil } }`, in `extra.swift` (1 % 2),
        // merges into `A1`: a computed property, a member, so `A1` is
        // concrete. It names `A2`, so `A1` -> `A2` too.
        let extensionMember = SyntaxModuleDraft.Reference(source: 1, target: 2, form: .extensionMember)
        let draft = Self.draft(.structType, twin: true, shadow: nil, extra: [extensionMember])
        let expected = [
            Self.expect(Self.alpha1, [(Self.alpha2, [.concrete])], caWithinModule: 1, cohesionless: true),
            Self.expect(Self.alpha2, [(Self.alpha1, [.concrete])], caWithinModule: 1, cohesionless: false)
        ]

        let values = SyntaxDraftModel.values(of: draft)

        #expect(Self.keyed(values) == Self.keyed(expected))
        #expect(values.count == expected.count)
    }

    @Test("""
        a local type fills a merged enum declared as a struct, whose function holds it, but not one declared as a \
        protocol, whose local sits in a free function
        """)
    func foreignLocal() {
        // `struct Local1 { let ref: A2 }` in `func local0()`: a method of
        // the struct `A1`, so a member; for the protocol, a free function
        // of `Main.swift`, so `A1` holds nothing and stays a namespace.
        let local = SyntaxModuleDraft.Local(
            host: 1, name: 1, target: 2, form: .stored, sibling: false, sameTarget: true
        )
        let hosts: [SyntaxModuleDraft.Kind: (host: String?, classes: Set<SyntaxDraftModel.TargetClass>)] = [
            .structType: ("A1", [.concrete]),
            .protocolType: (nil, [.namespace])
        ]
        for (kind, reading) in hosts.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let draft = Self.draft(kind, twin: true, shadow: nil, locals: [local])
            let function = SyntaxDraftModel.Enclosing(module: "Alpha", host: reading.host, function: "local0")
            let local1 = SyntaxDraftModel.Key(
                module: "Alpha", typePath: "Local1", kindClass: .nominal, localTo: function
            )
            let expected = [
                Self.expect(Self.alpha1, [], caWithinModule: 1, cohesionless: true),
                Self.expect(Self.alpha2, [(Self.alpha1, reading.classes)], caWithinModule: 1, cohesionless: false),
                Self.expect(local1, [(Self.alpha2, [.concrete])], caWithinModule: 0, cohesionless: false)
            ]

            let values = SyntaxDraftModel.values(of: draft)

            #expect(Self.keyed(values) == Self.keyed(expected), "\(kind): \(values)")
            #expect(values.count == expected.count, "\(kind)")
        }
    }
}
