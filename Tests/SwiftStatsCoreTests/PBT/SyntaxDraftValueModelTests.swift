//
//  SyntaxDraftValueModelTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `SyntaxDraftModel`'s per-type values (M7b PBT round
//  2, design §4.1: a reference agrees with a hand-worked input before it
//  judges the product): hand-built drafts whose every type's `ceTotal`,
//  `ce` split, `caWithinModule` and LCOM4 clause are worked out by hand
//  from the draft's text and the sections the model's header names.
//

import Testing

/// The value reference agrees with hand-worked drafts (design D12: a
/// reference has examples of its own).
@Suite("Syntax draft value model")
struct SyntaxDraftValueModelTests {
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

    /// A local type naming a slot of its placed target.
    private static func local(
        host: Int,
        name: Int,
        target: Int,
        form: SyntaxModuleDraft.Form,
        sibling: Bool = false
    ) -> SyntaxModuleDraft.Local {
        SyntaxModuleDraft.Local(host: host, name: name, target: target, form: form, sibling: sibling, sameTarget: true)
    }

    /// The values draft's references, by their place among the decisions.
    private static func valueReferences() -> [SyntaxModuleDraft.Reference] {
        [
            // Alpha, 0 to 6.
            refer(0, 1, .stored), refer(0, 2, .signature), refer(0, 3, .body), refer(0, 4, .inherit),
            refer(4, 1, .stored), refer(3, 0, .stored), refer(2, 4, .inherit),
            // Beta, 7 to 12: 11 is odd, so its extension is in `extra.swift`.
            refer(5, 6, .stored), refer(5, 7, .stored), refer(5, 8, .stored), refer(5, 9, .stored),
            refer(7, 5, .extensionMember), refer(6, 5, .extensionMember),
            // gamma-kit, 13 to 19.
            refer(11, 10, .stored), refer(11, 12, .stored), refer(11, 13, .stored), refer(11, 14, .stored),
            refer(12, 11, .signature), refer(13, 11, .alias), refer(14, 11, .inherit),
            // Beta again, 20: `B3` stores `B0`.
            refer(8, 5, .stored)
        ]
    }

    /// The three-target draft of the values test: enums with and without
    /// cases and members, twins read first (of a protocol with a
    /// requirement, of empty and storing structs), sibling locals of one
    /// name.
    static func values() -> SyntaxModuleDraft {
        let alpha = [
            slot(.structType, file: 0, parent: 0),
            slot(.enumType, file: 0, parent: 1),
            slot(.enumType, file: 0, parent: 2),
            slot(.structType, file: 0, parent: 2),
            slot(.protocolType, file: 1, parent: 4)
        ]
        let beta = [
            slot(.structType, file: 0, parent: 0),
            slot(.enumType, file: 0, parent: 1),
            slot(.enumType, file: 0, parent: 2, fileScoped: true),
            slot(.structType, file: 1, parent: 3),
            slot(.structType, file: 1, parent: 4)
        ]
        let gamma = [
            slot(.enumType, file: 0, parent: 0),
            slot(.structType, file: 0, parent: 1),
            slot(.enumType, file: 0, parent: 2),
            slot(.enumType, file: 0, parent: 3),
            slot(.structType, file: 1, parent: 4)
        ]
        return SyntaxModuleDraft(
            targetCount: 3,
            thirdIsTest: false,
            fileCounts: [2, 2, 2],
            nfdFiles: false,
            slots: alpha + beta + gamma,
            references: valueReferences(),
            locals: [
                local(host: 5, name: 1, target: 6, form: .stored),
                local(host: 0, name: 9, target: 6, form: .stored, sibling: true),
                local(host: 10, name: 2, target: 11, form: .signature)
            ],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [
                SyntaxModuleDraft.Twin(place: 4, file: 0, kind: .enumType),
                SyntaxModuleDraft.Twin(place: 8, file: 0, kind: .enumType),
                SyntaxModuleDraft.Twin(place: 9, file: 0, kind: .protocolType),
                SyntaxModuleDraft.Twin(place: 14, file: 0, kind: .enumType)
            ],
            shadow: .absent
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

    /// The values the model should give `key`: its targets, each with
    /// its admitted classes, its in-edge sources' number, and whether its
    /// kind has no cohesion (an enum or a protocol, `cohesionless`, or a
    /// group).
    private static func expect(
        _ key: SyntaxDraftModel.Key,
        _ targets: [(key: SyntaxDraftModel.Key, classes: Set<SyntaxDraftModel.TargetClass>)],
        caWithinModule: Int,
        cohesionless: Bool = false
    ) -> SyntaxDraftModel.TypeValues {
        SyntaxDraftModel.TypeValues(
            key: key,
            ceTotal: targets.count,
            split: SyntaxDraftModel.CeSplit(
                targets: targets.map { SyntaxDraftModel.CeTarget(key: $0.key, admitted: $0.classes) }
            ),
            caWithinModule: caWithinModule,
            cohesion: SyntaxDraftModel.Cohesion(notApplicable: cohesionless || key.kindClass == .extensionGroup)
        )
    }

    /// The values draft's Alpha values, worked by hand. `Main.swift`:
    /// `struct A0: A4` with `ref0: A1`, `sig1(_: A2)` and `body2` naming
    /// `A2.A3`; `enum A1 {}`; `enum A2: A4` holding only `struct A3`, whose
    /// `ref5` names `A0`; the twin `enum A4`, read first. `extra.swift`:
    /// `protocol A4` requiring `ref4: A1`. `A1` and `A2` hold no case and
    /// no member (a nested type is allowed), so both are namespaces. `A4`
    /// is an enum whose `{ get }` requirement is a member, so concrete.
    private static func alphaValues() -> [SyntaxDraftModel.TypeValues] {
        let (alpha0, alpha1, alpha2) = (nominal("Alpha", "A0"), nominal("Alpha", "A1"), nominal("Alpha", "A2"))
        let (alpha3, alpha4) = (nominal("Alpha", "A2.A3"), nominal("Alpha", "A4"))
        return [
            expect(
                alpha0,
                [(alpha1, [.namespace]), (alpha2, [.namespace]), (alpha3, [.concrete]), (alpha4, [.concrete])],
                caWithinModule: 1
            ),
            expect(alpha1, [], caWithinModule: 2, cohesionless: true),
            expect(alpha2, [(alpha4, [.concrete])], caWithinModule: 1, cohesionless: true),
            expect(alpha3, [(alpha0, [.concrete])], caWithinModule: 1),
            expect(alpha4, [(alpha1, [.namespace])], caWithinModule: 2, cohesionless: true)
        ]
    }

    /// The values draft's Beta values, worked by hand. `Main.swift`:
    /// `struct B0` storing `B1`, `B2`, `B3` and `B4`, with `local0` and
    /// `local1` each declaring a `Local1` that stores `B1`; `enum B1 {}`,
    /// extended there by `ext12: B0?`, an instance member, so concrete;
    /// `private enum B2 {}`; the twins `enum B3` and `protocol B4`, read
    /// before their `extra.swift` structs. `extra.swift`: `struct B3`
    /// storing `ref20: B0`, `struct B4`, and `extension B2` with
    /// `ext11: B0?`, which can't see `B2`, so it forms the group `B2` and
    /// `B2` stays a namespace. `B4` is a protocol, its first declaration's
    /// kind; `B3` an enum holding only a stored property.
    private static func betaValues() -> [SyntaxDraftModel.TypeValues] {
        let (beta0, beta1, beta2) = (nominal("Beta", "B0"), nominal("Beta", "B1"), nominal("Beta", "B2"))
        let (beta3, beta4) = (nominal("Beta", "B3"), nominal("Beta", "B4"))
        let first = nominal("Beta", "Local1", in: .init(module: "Beta", host: "B0", function: "local0"))
        let second = nominal("Beta", "Local1", in: .init(module: "Beta", host: "B0", function: "local1"))
        return [
            // `B3`, an enum holding a struct's stored property alone, is
            // unspecified between namespace and concrete.
            expect(
                beta0,
                [
                    (beta1, [.concrete]), (beta2, [.namespace]), (beta3, [.namespace, .concrete]),
                    (beta4, [.protocolTarget])
                ],
                caWithinModule: 3
            ),
            // Its sources are `B0` and two locals of one three-part key.
            expect(beta1, [(beta0, [.concrete])], caWithinModule: 3, cohesionless: true),
            expect(beta2, [], caWithinModule: 1, cohesionless: true),
            expect(beta3, [(beta0, [.concrete])], caWithinModule: 1, cohesionless: true),
            expect(beta4, [], caWithinModule: 1, cohesionless: true),
            expect(first, [(beta1, [.concrete])], caWithinModule: 0),
            expect(second, [(beta1, [.concrete])], caWithinModule: 0),
            expect(group("Beta", "B2"), [(beta0, [.concrete])], caWithinModule: 0)
        ]
    }

    /// The values draft's gamma-kit values, worked by hand. `Main.swift`:
    /// `enum G0` holding `local2`, whose `Local2` takes a `G1`; `struct G1`
    /// storing `G0`, `G2`, `G3` and `G4`; `enum G2` with `sig17(_: G1)`;
    /// `enum G3` with `typealias Alias18 = G1` and `case via18(Alias18)`;
    /// the twin `enum G4`, read first. `extra.swift`: `struct G4: G1 {}`.
    /// Only `G4`, an enum holding nothing, is a namespace: a method, a case
    /// or a local type's function fills the others.
    private static func gammaValues() -> [SyntaxDraftModel.TypeValues] {
        let (gamma0, gamma1) = (nominal("gamma-kit", "G0"), nominal("gamma-kit", "G1"))
        let gamma2 = nominal("gamma-kit", "G2")
        let (gamma3, gamma4) = (nominal("gamma-kit", "G3"), nominal("gamma-kit", "G4"))
        let local = nominal("gamma-kit", "Local2", in: .init(module: "gamma-kit", host: "G0", function: "local2"))
        return [
            expect(gamma0, [], caWithinModule: 1, cohesionless: true),
            expect(
                gamma1,
                [(gamma0, [.concrete]), (gamma2, [.concrete]), (gamma3, [.concrete]), (gamma4, [.namespace])],
                caWithinModule: 4
            ),
            expect(gamma2, [(gamma1, [.concrete])], caWithinModule: 1, cohesionless: true),
            expect(gamma3, [(gamma1, [.concrete])], caWithinModule: 1, cohesionless: true),
            expect(gamma4, [(gamma1, [.concrete])], caWithinModule: 1, cohesionless: true),
            expect(local, [(gamma1, [.concrete])], caWithinModule: 0)
        ]
    }

    @Test("""
        a hand-worked draft gives each type's ce, its split with empty and filled enums, twins read first classed \
        by the merged kind (an enum holding a struct's stored property alone left between two classes), \
        caWithinModule counting locals of one name apart, and enums', protocols' and groups' not_applicable_kind
        """)
    func valuesDraftValues() {
        let draft = Self.values()
        let expected = Self.alphaValues() + Self.betaValues() + Self.gammaValues()

        let values = SyntaxDraftModel.values(of: draft)

        #expect(values == expected)
        #expect(values.map(\.key) == SyntaxDraftModel.types(of: draft).map(\.key))
        #expect(values.filter { $0.split.isSpecified == false }.map(\.key) == [Self.nominal("Beta", "B0")])
    }

    @Test("the edge model's forms draft gives each type ce, its split and caWithinModule as its edges count")
    func formsDraftValues() {
        let draft = SyntaxDraftEdgeModelTests.forms()
        let alpha = ["A0", "A1", "A1.A4", "A2", "A3"].map { Self.nominal("Alpha", $0) }
        let beta = ["B0", "B1", "B2", "B3", "B4"].map { Self.nominal("Beta", $0) }
        let gamma = ["G0", "G1", "G2", "G3"].map { Self.nominal("gamma-kit", $0) }
        let locals = [
            Self.nominal("Alpha", "Local1", in: .init(module: "Alpha", host: "A0", function: "local0")),
            Self.nominal("Alpha", "Local2", in: .init(module: "Alpha", host: nil, function: "local1")),
            Self.nominal("Alpha", "Local3", in: .init(module: "Alpha", host: "A1", function: "local2"))
        ]
        // Each type's ce as concrete, protocol, view and namespace, then
        // its caWithinModule. `A3` stores a case, so it is concrete.
        let expected: [(key: SyntaxDraftModel.Key, counts: [Int])] = [
            (alpha[0], [3, 0, 0, 0, 3]), (alpha[1], [1, 1, 0, 0, 3]), (alpha[2], [0, 0, 0, 0, 1]),
            (alpha[3], [3, 0, 0, 0, 3]), (alpha[4], [1, 1, 0, 0, 3]), (locals[0], [1, 0, 0, 0, 0]),
            (locals[1], [0, 1, 0, 0, 0]), (locals[2], [0, 0, 0, 0, 0]),
            (Self.group("Alpha", "Array"), [1, 0, 0, 0, 0]),
            (beta[0], [1, 1, 0, 0, 3]), (beta[1], [1, 0, 0, 0, 1]), (beta[2], [1, 0, 0, 0, 2]),
            (beta[3], [0, 1, 0, 0, 1]), (beta[4], [1, 1, 0, 0, 0]),
            (Self.group("Beta", "String"), [0, 0, 0, 0, 0]),
            (gamma[0], [2, 0, 0, 0, 1]), (gamma[1], [1, 0, 0, 0, 2]), (gamma[2], [0, 0, 0, 0, 0]),
            (gamma[3], [0, 0, 0, 0, 1]), (Self.group("gamma-kit", "G2"), [1, 0, 0, 0, 0])
        ]

        let values = SyntaxDraftModel.values(of: draft)

        #expect(values.map(\.key) == expected.map(\.key))
        for (value, row) in zip(values, expected) {
            let counts = row.counts
            #expect(value.ceTotal == counts[0] + counts[1] + counts[2] + counts[3], "\(value)")
            #expect(value.split.isSpecified, "\(value)")
            let admitted = value.split.admits(
                ceConcrete: counts[0], ceProtocol: counts[1], ceView: counts[2], ceNamespace: counts[3]
            )
            #expect(admitted, "\(value)")
            #expect(value.caWithinModule == counts[4], "\(value)")
            let cohesionless = [alpha[3], alpha[4], beta[2], beta[3]].contains(value.key)
                || value.key.kindClass == .extensionGroup
            #expect(value.cohesion.notApplicable == cohesionless, "\(value)")
        }
    }

    @Test("a split admits exactly the counts some choice of one admitted class per target gives, in §9.4's order")
    func splitAdmits() {
        let beta = Self.betaValues()[0].split
        let alpha = Self.alphaValues()[0].split
        // `B1` concrete, `B2` namespace, `B3` namespace or concrete, `B4`
        // a protocol. Counts as concrete, protocol, view and namespace.
        // `[2, 0, 0, 2]` meets every class's own bound, yet only three
        // targets may be concrete or a namespace. `[1, 1, 0, 1]` meets
        // every set's bound but sums to three, not four.
        let admitted = [[2, 1, 0, 1], [1, 1, 0, 2]]
        let refused = [
            [4, 0, 0, 0], [1, 2, 0, 1], [2, 2, 0, 0], [2, 0, 1, 1], [3, 0, 0, 0], [5, -1, 0, 0], [0, 1, 0, 3],
            [3, 0, 0, 1], [3, 1, 0, 0], [2, 0, 0, 2], [1, 1, 0, 1]
        ]
        let admits = { (split: SyntaxDraftModel.CeSplit, counts: [Int]) in
            split.admits(ceConcrete: counts[0], ceProtocol: counts[1], ceView: counts[2], ceNamespace: counts[3])
        }

        #expect(admitted.allSatisfy { admits(beta, $0) })
        #expect(refused.allSatisfy { admits(beta, $0) == false })
        #expect(admits(alpha, [2, 0, 0, 2]))
        #expect(admits(alpha, [1, 1, 0, 2]) == false)
        #expect(admits(SyntaxDraftModel.CeSplit(targets: []), [0, 0, 0, 0]))
        #expect(SyntaxDraftModel.TargetClass.checkOrder == [.protocolTarget, .view, .namespace, .concrete])
    }
}
