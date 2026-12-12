//
//  SyntaxDraftEdgeModelTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `SyntaxDraftModel`'s edges and cycles (M7b PBT round
//  2, design §4.1: a reference agrees with a hand-worked input before it
//  judges the product): hand-built drafts whose every edge, with its
//  kinds and its first credited reference's place, and every cycle, is
//  worked out by hand from the draft's text and the sections the model's
//  header names. The census of the model's cycle classes is
//  `SyntaxDraftCycleCensusTests`.
//

@testable import SwiftStatsCore
import Testing

/// The edge reference agrees with hand-worked drafts (design D12: a
/// reference has examples of its own).
@Suite("Syntax draft edge model")
struct SyntaxDraftEdgeModelTests {
    /// A slot the package doesn't declare.
    private static let absent = SyntaxModuleDraft.Slot(
        present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
    )

    /// A held top-level or nested slot.
    private static func slot(
        _ kind: SyntaxModuleDraft.Kind,
        file: Int,
        parent: Int,
        fileScoped: Bool = false
    ) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true, kind: kind, file: file, parent: parent, inExtension: false, fileScoped: fileScoped
        )
    }

    /// A reference.
    private static func refer(
        _ source: Int,
        _ target: Int,
        _ form: SyntaxModuleDraft.Form
    ) -> SyntaxModuleDraft.Reference {
        SyntaxModuleDraft.Reference(source: source, target: target, form: form)
    }

    /// The forms draft's references: every form, from each kind, inside
    /// and across targets and families.
    private static func formReferences() -> [SyntaxModuleDraft.Reference] {
        [
            refer(0, 1, .stored), refer(1, 0, .signature), refer(3, 0, .stored), refer(0, 3, .alias),
            refer(1, 2, .inherit), refer(4, 1, .inherit), refer(4, 1, .body), refer(2, 0, .stored),
            refer(2, 3, .body), refer(3, 2, .conformance), refer(0, 4, .extensionMember), refer(5, 0, .stored),
            refer(0, 1, .body), refer(5, 7, .inherit), refer(5, 6, .inherit), refer(6, 5, .inherit),
            refer(8, 7, .inherit), refer(7, 5, .inherit), refer(10, 11, .signature), refer(10, 13, .stored),
            refer(2, 1, .alias), refer(10, 12, .stored), refer(12, 11, .extensionMember), refer(10, 13, .body),
            refer(6, 5, .conformance), refer(9, 5, .stored), refer(9, 8, .inherit), refer(8, 7, .conformance),
            refer(11, 10, .extensionMember)
        ]
    }

    /// The three-target draft of the forms test: plain file names.
    static func forms() -> SyntaxModuleDraft {
        let alpha = [
            slot(.structType, file: 0, parent: 0),
            slot(.classType, file: 1, parent: 1),
            slot(.protocolType, file: 0, parent: 2),
            slot(.enumType, file: 1, parent: 3),
            slot(.classType, file: 1, parent: 1)
        ]
        let beta = [
            slot(.classType, file: 0, parent: 0),
            slot(.classType, file: 0, parent: 1),
            slot(.protocolType, file: 0, parent: 2),
            slot(.protocolType, file: 0, parent: 3),
            slot(.actorType, file: 0, parent: 4)
        ]
        let gamma = [
            slot(.structType, file: 0, parent: 0),
            slot(.structType, file: 0, parent: 1),
            slot(.structType, file: 1, parent: 2, fileScoped: true),
            slot(.structType, file: 0, parent: 3),
            absent
        ]
        let local = { (host: Int, name: Int, target: Int, form: SyntaxModuleDraft.Form) in
            SyntaxModuleDraft.Local(
                host: host, name: name, target: target, form: form, sibling: false, sameTarget: true
            )
        }
        return SyntaxModuleDraft(
            targetCount: 3,
            thirdIsTest: false,
            fileCounts: [2, 1, 2],
            nfdFiles: false,
            slots: alpha + beta + gamma,
            references: formReferences(),
            locals: [local(0, 1, 3, .signature), local(2, 2, 2, .stored), local(1, 3, 4, .stored)],
            groups: [
                SyntaxModuleDraft.Group(module: 0, extended: 0, external: false, file: 1, target: 1, nested: false),
                SyntaxModuleDraft.Group(module: 1, extended: 1, external: false, file: 0, target: 0, nested: false)
            ],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [SyntaxModuleDraft.Twin(place: 10, file: 0, kind: .enumType)],
            shadow: .absent
        )
    }

    /// The one-target draft of the orders test: files named in NFD.
    static func orders() -> SyntaxModuleDraft {
        let alpha = [
            slot(.structType, file: 0, parent: 0),
            slot(.structType, file: 0, parent: 1),
            slot(.classType, file: 1, parent: 2),
            slot(.structType, file: 0, parent: 3),
            absent
        ]
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [2, 1, 1],
            nfdFiles: true,
            slots: alpha + Array(repeating: absent, count: SyntaxModuleGen.poolSize - alpha.count),
            references: [
                refer(0, 1, .stored), refer(0, 1, .extensionMember), refer(2, 1, .stored), refer(2, 1, .signature),
                refer(2, 1, .inherit), refer(2, 3, .stored)
            ],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [
                SyntaxModuleDraft.Twin(place: 0, file: 0, kind: .enumType),
                SyntaxModuleDraft.Twin(place: 1, file: 0, kind: .protocolType)
            ],
            shadow: SyntaxModuleDraft.Shadow(present: true, module: 0, place: 3, source: 1, form: .stored)
        )
    }

    /// A nominal type's key.
    private static func nominal(
        _ module: String,
        _ path: String,
        in function: SyntaxDraftModel.Enclosing? = nil
    ) -> SyntaxDraftModel.Key {
        SyntaxDraftModel.Key(module: module, typePath: path, kindClass: .nominal, localTo: function)
    }

    /// A group's key.
    private static func group(_ module: String, _ path: String) -> SyntaxDraftModel.Key {
        SyntaxDraftModel.Key(module: module, typePath: path, kindClass: .extensionGroup, localTo: nil)
    }

    /// An edge the model should give: its kinds exactly, or at least
    /// (`exact: false`), and its first reference at one of `places`, or
    /// at none too (`orNone`).
    private static func edge(
        _ ends: (source: SyntaxDraftModel.Key, target: SyntaxDraftModel.Key),
        _ kinds: [String],
        at places: [(file: String, line: Int)],
        exact: Bool = true,
        orNone: Bool = false
    ) -> SyntaxDraftModel.StoredEdge {
        SyntaxDraftModel.StoredEdge(
            source: ends.source,
            target: ends.target,
            kinds: SyntaxDraftModel.EdgeKinds(known: Set(kinds), exact: exact),
            first: SyntaxDraftModel.FirstReference(
                admitted: places.map { SyntaxDraftModel.Place(file: $0.file, line: $0.line) },
                admitsNone: orNone
            )
        )
    }

    /// Each edge's every field as spelled, by Unicode scalars: `==` reads
    /// paths by canonical equivalence.
    private static func spelled(_ edges: [SyntaxDraftModel.StoredEdge]) -> [[Unicode.Scalar]] {
        edges.map { Array($0.description.unicodeScalars) }
    }

    /// The forms draft's Beta and gamma-kit edges, worked by hand.
    private static func betaAndGammaEdges() -> [SyntaxDraftModel.StoredEdge] {
        let kind = SyntaxDraftModel.EdgeKindText.self
        // Beta `Main.swift`: `import Alpha`; `class B0: B2, B1` (3), its
        // `ref11: A0` across targets (4); `class B1: B0` (7); `protocol
        // B2: B0` (10); `protocol B3: B2` (13); `actor B4: B3` (16) with
        // `ref25: B0` (17); `extension B1: B0 {}` (20); `extension B3: B2
        // {}` (22); `extension String` naming Alpha's `A0`, across targets.
        let betaMain = "Sources/Beta/Main.swift"
        // gamma-kit `Main.swift`: `struct G0` (2), `sig18(_: G1)` (3, 30
        // bytes from offset 13), `ref19: G3` (4, from 44), `ref21: G2`
        // (5; `G2` is private in `extra.swift`), `body23` spelling `G3` at
        // 7 (from 100); `extension G2` (18), unseen here, so a group, with
        // `ext22: G1?` (19); `extension G1` (22) with `ext28: G0?` (23).
        // `extra.swift`: `private struct G2` (2), then G0's twin `enum G0 {`
        // on line 6 (offsets 33 to 42) closing on 7 (43): a block of G0's
        // in another file that may hold an offset on lines 3 or 4, not 7.
        let gammaMain = "Sources/gamma-kit/Main.swift"
        let (beta0, beta1, beta2) = (Self.nominal("Beta", "B0"), Self.nominal("Beta", "B1"), Self.nominal("Beta", "B2"))
        let (beta3, beta4) = (Self.nominal("Beta", "B3"), Self.nominal("Beta", "B4"))
        let (gamma0, gamma1) = (Self.nominal("gamma-kit", "G0"), Self.nominal("gamma-kit", "G1"))
        return [
            // `B1` is `B0`'s second entry, no superclass, yet a clause
            // entry naming a class is `inheritance` wherever it stands.
            Self.edge((beta0, beta1), [kind.inheritance], at: [(betaMain, 3)]),
            Self.edge((beta0, beta2), [kind.conformance], at: [(betaMain, 3)]),
            // `extension B1: B0 {}`: a class to a class, `inheritance` too.
            Self.edge((beta1, beta0), [kind.inheritance], at: [(betaMain, 7)]),
            // A protocol's class constraint is `inheritance`.
            Self.edge((beta2, beta0), [kind.inheritance], at: [(betaMain, 10)]),
            // `extension B3: B2 {}` is `refinement`, as its clause entry.
            Self.edge((beta3, beta2), [kind.refinement], at: [(betaMain, 13)]),
            Self.edge((beta4, beta0), [kind.storedProperty], at: [(betaMain, 17)]),
            Self.edge((beta4, beta3), [kind.conformance], at: [(betaMain, 16)]),
            Self.edge((gamma0, gamma1), [kind.signature], at: [(gammaMain, 3)], orNone: true),
            Self.edge(
                (gamma0, Self.nominal("gamma-kit", "G3")),
                [kind.body, kind.storedProperty],
                at: [(gammaMain, 4), (gammaMain, 7)]
            ),
            // `ext28: G0?`, a computed property: presence only, and it
            // closes the cycle `G0`, `G1`.
            Self.edge((gamma1, gamma0), [], at: [(gammaMain, 23)], exact: false),
            Self.edge((Self.group("gamma-kit", "G2"), gamma1), [], at: [(gammaMain, 19)], exact: false)
        ]
    }

    @Test("""
        a hand-worked three-target draft gives each form's kinds, no edge across targets, into an unseen private \
        family or inside a family, groups' and locals' edges, each first reference, and cycles over these edges
        """)
    func formsEdges() {
        let draft = Self.forms()
        let kind = SyntaxDraftModel.EdgeKindText.self
        // Alpha `Main.swift`: `struct A0` (2) with `ref0: A1` (3),
        // `typealias Alias3 = A3` (4), `via3: Alias3` (5), `body12` whose
        // `let local: A1?` is 7, `local0`'s `Local1` (11) with
        // `sig(_: A3)` (12); `protocol A2` (17) with `ref7: A0 { get }`
        // (18) and `via20: Alias20 { get }` (19); `extension A2` (22) whose
        // `body8` spells `A3` at 24; `extension A0` (29) with
        // `ext10: A1.A4?` (30); file-scope `typealias Alias20 = A1` (33),
        // in no type; free `local1`'s `Local2` with `ref: A2` (37).
        let alphaMain = "Sources/Alpha/Main.swift"
        // Alpha `extra.swift`: `class A1: A2` (2), `sig1(_: A0)` (3),
        // `local2`'s `Local3` naming `A1.A4`, its own family (6); `class
        // A4: A1` (9), its family, whose `body6` names `A1` (11); `enum A3`
        // (17), `case ref2(A0)` (18); `extension A3: A2 {}` (21);
        // `extension Array` (23), `group0(_: A1)` (24).
        let alphaExtra = "Sources/Alpha/extra.swift"
        let (alpha0, alpha1, alpha2, alpha3) = (
            Self.nominal("Alpha", "A0"), Self.nominal("Alpha", "A1"), Self.nominal("Alpha", "A2"),
            Self.nominal("Alpha", "A3")
        )
        let local1 = Self.nominal("Alpha", "Local1", in: .init(module: "Alpha", host: "A0", function: "local0"))
        let local2 = Self.nominal("Alpha", "Local2", in: .init(module: "Alpha", host: nil, function: "local1"))
        let expected = [
            Self.edge((alpha0, alpha1), [kind.body, kind.storedProperty], at: [(alphaMain, 3)]),
            Self.edge((alpha0, Self.nominal("Alpha", "A1.A4")), [], at: [(alphaMain, 30)], exact: false),
            Self.edge((alpha0, alpha3), [kind.storedProperty, kind.typealiasTarget], at: [(alphaMain, 4)]),
            Self.edge((alpha1, alpha0), [kind.signature], at: [(alphaExtra, 3)]),
            Self.edge((alpha1, alpha2), [kind.conformance], at: [(alphaExtra, 2)]),
            // A protocol's requirement, and its requirement typed through
            // a file-scope typealias: property types, so `signature`.
            Self.edge((alpha2, alpha0), [kind.signature], at: [(alphaMain, 18)]),
            Self.edge((alpha2, alpha1), [kind.signature], at: [(alphaMain, 19)]),
            Self.edge((alpha2, alpha3), [kind.body], at: [(alphaMain, 24)]),
            Self.edge((alpha3, alpha0), [kind.casePayload], at: [(alphaExtra, 18)]),
            Self.edge((alpha3, alpha2), [kind.conformance], at: [(alphaExtra, 21)]),
            Self.edge((local1, alpha3), [kind.signature], at: [(alphaMain, 12)]),
            Self.edge((local2, alpha2), [kind.storedProperty], at: [(alphaMain, 37)]),
            Self.edge((Self.group("Alpha", "Array"), alpha1), [kind.signature], at: [(alphaExtra, 24)])
        ]

        let edges = SyntaxDraftModel.edges(of: draft)
        let keys = Set(SyntaxDraftModel.types(of: draft).map(\.key))
        let (beta0, beta1, beta2) = (Self.nominal("Beta", "B0"), Self.nominal("Beta", "B1"), Self.nominal("Beta", "B2"))
        let (gamma0, gamma1) = (Self.nominal("gamma-kit", "G0"), Self.nominal("gamma-kit", "G1"))

        #expect(edges == expected + Self.betaAndGammaEdges())
        #expect(edges.allSatisfy { keys.contains($0.source) && keys.contains($0.target) })
        // `A1.A4` reaches its own family only, so it is in no cycle.
        #expect(
            Set(SyntaxDraftModel.cycles(of: draft))
                == [[alpha0, alpha1, alpha2, alpha3], [beta0, beta1, beta2], [gamma0, gamma1]]
        )
    }

    @Test("""
        files named in NFD order first references by code points, a slot whose twin is read first gives no kind \
        from its own declaration, inherit kinds need declared and merged kinds to agree, and Swift.Bool names none
        """)
    func ordersEdges() {
        // `Ze\u{301}ro.swift`: `struct A0` (2), `ref0: A1` (3, offsets 13
        // to 28), `plat: Swift.Bool` (4); `struct A1` (7); `struct Bool`
        // (10). `Zf.swift`: `class A2: A1` (2), `ref2: A1` (3),
        // `sig3(_: A1)` (4), `ref5: Bool` (5); `extension A0` (8, from 85)
        // with `ext1: A1?` (9, from 100); twins `enum A0` (13) and
        // `protocol A1` (18). NFC reads `Zf` first, so both twins are read
        // first: `A0` merges to an enum and `A1` to a protocol. Code points
        // put `Ze\u{301}ro` first. A0's blocks in the other file lie after
        // line 3's bytes, and its declaration (to offset 56) before line
        // 9's, so both credits are sure.
        let zero = "Sources/Alpha/Ze\u{301}ro.swift"
        let sibling = "Sources/Alpha/Zf.swift"
        let kind = SyntaxDraftModel.EdgeKindText.self
        let (alpha0, alpha1, alpha2) = (
            Self.nominal("Alpha", "A0"), Self.nominal("Alpha", "A1"), Self.nominal("Alpha", "A2")
        )
        let expected = [
            Self.edge((alpha0, alpha1), [], at: [(zero, 3)], exact: false),
            // `A2: A1` reads struct as declared, protocol as merged.
            Self.edge((alpha2, alpha1), [kind.signature, kind.storedProperty], at: [(sibling, 2)], exact: false),
            Self.edge((alpha2, Self.nominal("Alpha", "Bool")), [kind.storedProperty], at: [(sibling, 5)])
        ]

        let edges = SyntaxDraftModel.edges(of: Self.orders())

        #expect(edges == expected)
        #expect(Self.spelled(edges) == Self.spelled(expected))
        #expect(SyntaxDraftModel.cycles(of: Self.orders()).isEmpty)
    }

    @Test("an edge's clauses admit exact kinds, a superset of a lower bound, and each admitted first place")
    func clauses() {
        let exact = SyntaxDraftModel.EdgeKinds(known: ["body"], exact: true)
        let bound = SyntaxDraftModel.EdgeKinds(known: ["body"], exact: false)
        let zero = "Sources/Alpha/Ze\u{301}ro.swift"
        let first = SyntaxDraftModel.FirstReference(
            admitted: [SyntaxDraftModel.Place(file: zero, line: 3)],
            admitsNone: true
        )

        #expect(exact.admits(["body"]))
        #expect(exact.admits(["body", "signature"]) == false)
        #expect(bound.admits(["body", "signature"]))
        #expect(bound.admits(["signature"]) == false)
        #expect(first.admits(file: zero, line: 3))
        #expect(first.admits(file: nil, line: nil))
        #expect(first.admits(file: "Sources/Alpha/Z\u{E9}ro.swift", line: 3) == false)
        #expect(first.admits(file: zero, line: 4) == false)
        #expect(first.isSpecified == false)
    }
}
