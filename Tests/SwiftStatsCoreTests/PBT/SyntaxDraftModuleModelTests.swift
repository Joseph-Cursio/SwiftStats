//
//  SyntaxDraftModuleModelTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `SyntaxDraftModel`'s module half (M7b PBT round 2,
//  design §4.1: a reference agrees with a hand-worked input before it
//  judges the product): hand-built drafts whose every import pair and
//  every target's module values are worked out by hand from the draft's
//  text and the sections the model's header names, the model's pairs
//  read again from the rendered text of those drafts and of a thousand
//  drawn ones, and its empty list of unresolved extensions checked
//  against every extension head of the same text.
//

import Testing

/// The module reference agrees with hand-worked drafts (design D12: a
/// reference has examples of its own).
@Suite("Syntax draft module model")
struct SyntaxDraftModuleModelTests {
    /// A target's hand-worked values.
    struct Expected {
        /// `ceAll`.
        let ceAll: Int
        /// `cePackage`, and `ceWithReexports`.
        let cePackage: Int
        /// `caDirect`, and `caWithReexports`.
        let caDirect: Int
        /// `caTests`.
        let caTests: Int
        /// `instability`'s bit pattern.
        let bits: UInt64?
        /// `importPairs`' reading.
        let pairs: Int
    }

    /// `0.5`'s bit pattern.
    private static let half: UInt64 = 0x3FE0_0000_0000_0000
    /// `1.0`'s bit pattern.
    static let one: UInt64 = 0x3FF0_0000_0000_0000
    /// The bit pattern of the double nearest 1/3.
    private static let third: UInt64 = 0x3FD5_5555_5555_5555
    /// The bit pattern of the double nearest 2/3.
    private static let twoThirds: UInt64 = 0x3FE5_5555_5555_5555

    /// A slot the package doesn't declare.
    private static let absent = SyntaxModuleDraft.Slot(
        present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
    )

    /// A held top-level slot at `offset` of its target.
    private static func slot(_ kind: SyntaxModuleDraft.Kind, file: Int, offset: Int) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true, kind: kind, file: file, parent: offset, inExtension: false, fileScoped: false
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

    /// Every file slot's extra import: `set` at its place, else none.
    private static func imports(_ set: [Int: SyntaxModuleDraft.Imports]) -> [SyntaxModuleDraft.Imports] {
        (0..<SyntaxModuleGen.fileSlots).map { set[$0] ?? .bare }
    }

    /// A draft of `slots` (a pool's worth), its other decisions given.
    private static func draft(
        fileCounts: [Int],
        slots: [SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference],
        imports set: [Int: SyntaxModuleDraft.Imports],
        thirdIsTest: Bool = false,
        locals: [SyntaxModuleDraft.Local] = [],
        groups: [SyntaxModuleDraft.Group] = [],
        twins: [SyntaxModuleDraft.Twin] = [],
        shadow: SyntaxModuleDraft.Shadow = .absent
    ) -> SyntaxModuleDraft {
        SyntaxModuleDraft(
            targetCount: 3,
            thirdIsTest: thirdIsTest,
            fileCounts: fileCounts,
            nfdFiles: false,
            slots: slots,
            references: references,
            locals: locals,
            groups: groups,
            imports: imports(set),
            twins: twins,
            shadow: shadow
        )
    }

    /// Three targets, the third a test target. Alpha (2 files) names Beta
    /// by a reference; its reference to the test target is dropped and
    /// one inside it gives no import. Beta (3 files) names Alpha only by
    /// a local type's member. gamma-kit (1 file, a test) names Alpha by a
    /// reference and Beta only by a group's member. Alpha imports
    /// `Foundation` in `Main.swift` and `Darwin` in `extra.swift`; Beta
    /// imports `Darwin` in two files; gamma-kit `Foundation`, its unused
    /// second file slot drawing `Darwin`.
    static func imported() -> SyntaxModuleDraft {
        let alpha = [slot(.structType, file: 0, offset: 0), slot(.structType, file: 1, offset: 1)]
        let beta = [slot(.structType, file: 0, offset: 0), slot(.classType, file: 2, offset: 1)]
        let gamma = [slot(.structType, file: 0, offset: 0)]
        let pad = Array(repeating: absent, count: 3)
        return draft(
            fileCounts: [2, 3, 1],
            slots: alpha + pad + beta + pad + gamma + pad + [absent],
            references: [refer(0, 5, .stored), refer(1, 10, .signature), refer(0, 1, .stored), refer(10, 0, .stored)],
            imports: [
                0: .foundation, 1: .conditional, 3: .conditional, 4: .conditional, 6: .foundation, 7: .conditional
            ],
            thirdIsTest: true,
            locals: [
                SyntaxModuleDraft.Local(host: 6, name: 0, target: 0, form: .stored, sibling: false, sameTarget: false)
            ],
            groups: [
                SyntaxModuleDraft.Group(module: 2, extended: 0, external: false, file: 0, target: 5, nested: false)
            ]
        )
    }

    /// Three production targets, one file each but gamma-kit's two:
    /// Alpha → Beta (inheritance), Beta → Alpha (an extension member) and
    /// → gamma-kit (a stored property), gamma-kit → Alpha (a body),
    /// gamma-kit importing `Foundation` in `extra.swift`. Beta imports the
    /// dashed target by its C99 name, `gamma_kit`. Alpha's instability is
    /// 1/3, Beta's 2/3.
    static func thirds() -> SyntaxModuleDraft {
        let held = [slot(.classType, file: 0, offset: 0)] + Array(repeating: absent, count: 4)
        return draft(
            fileCounts: [1, 1, 2],
            slots: held + held + held,
            references: [
                refer(0, 5, .inherit), refer(5, 0, .extensionMember), refer(10, 0, .body), refer(5, 10, .stored)
            ],
            imports: [7: .foundation]
        )
    }

    /// Three production targets: Alpha imports `Foundation` in both its
    /// files, Beta → Alpha (a signature), and gamma-kit names nothing: its
    /// slot named `Bool`, its other slot's `Swift.Bool` and a twin under
    /// `#if TWIN` import nothing. Alpha's instability is 0, gamma-kit's nil.
    static func lone() -> SyntaxModuleDraft {
        let first = [slot(.structType, file: 0, offset: 0)] + Array(repeating: absent, count: 4)
        let gamma = [slot(.structType, file: 0, offset: 0), slot(.structType, file: 0, offset: 1)]
        return draft(
            fileCounts: [2, 1, 1],
            slots: first + first + gamma + Array(repeating: absent, count: 3),
            references: [refer(5, 0, .signature)],
            imports: [0: .foundation, 1: .foundation],
            twins: [SyntaxModuleDraft.Twin(place: 11, file: 0, kind: .enumType)],
            shadow: SyntaxModuleDraft.Shadow(present: true, module: 2, place: 0, source: 0, form: .stored)
        )
    }

    /// Three production targets, one file each but Alpha's two: Alpha
    /// imports `_Concurrency` in `Main.swift` and `Foundation` in
    /// `extra.swift`, and Beta → Alpha (a signature). `_Concurrency` is a
    /// pair of Alpha's but no `ceAll` (Spec §10.2 leaves it out), so
    /// Alpha's `ceAll` is 1, `Foundation`'s.
    static func implicit() -> SyntaxModuleDraft {
        let first = [slot(.structType, file: 0, offset: 0)] + Array(repeating: absent, count: 4)
        return draft(
            fileCounts: [2, 1, 1],
            slots: first + first + Array(repeating: absent, count: 5),
            references: [refer(5, 0, .signature)],
            imports: [0: .implicit, 1: .foundation]
        )
    }

    /// A pair of `facts` import declarations in `files` files, the
    /// `conditional` of them under `#if canImport(Darwin)`, whose condition
    /// text is the expression after `#if` (Spec §10.1, `Spec.md:1747`:
    /// "The enclosing `IfConfigClauseSyntax.condition` is kept"), spelled
    /// here by hand, not taken from the model.
    private static func pair(
        _ importer: String,
        _ imported: String,
        facts: Int,
        files: Int,
        conditional: Int = 0
    ) -> SyntaxDraftModel.ImportPair {
        SyntaxDraftModel.ImportPair(
            importer: importer,
            imported: imported,
            facts: facts,
            conditionalFacts: conditional,
            exportedFacts: 0,
            conditions: conditional > 0 ? ["canImport(Darwin)"] : [],
            files: files
        )
    }

    /// A target's hand-worked values: `counts` are `ceAll`, `cePackage`,
    /// `caDirect` and `caTests`.
    static func values(_ counts: [Int], bits: UInt64?, pairs: Int) -> Expected {
        Expected(
            ceAll: counts[0], cePackage: counts[1], caDirect: counts[2], caTests: counts[3], bits: bits, pairs: pairs
        )
    }

    /// Checks `model`'s values against `rows`, one per target in order,
    /// and that each re-export count equals its direct one.
    static func expectValues(_ model: SyntaxDraftModel.ModuleModel, _ rows: [Expected]) {
        #expect(model.modules.map(\.module) == SyntaxModuleDraft.targetNames)
        for (values, row) in zip(model.modules, rows) {
            #expect(values.ceAll == row.ceAll, "\(values)")
            #expect(values.cePackage == row.cePackage, "\(values)")
            #expect(values.caDirect == row.caDirect, "\(values)")
            #expect(values.caTests == row.caTests, "\(values)")
            #expect(values.instabilityBits == row.bits, "\(values)")
            #expect(values.importPairs == .unspecified(reading: row.pairs), "\(values)")
            #expect(values.importPairs.admits(row.pairs + 1), "\(values)")
            #expect(values.ceWithReexports == row.cePackage && values.caWithReexports == row.caDirect, "\(values)")
        }
    }

    /// The imports draft: pairs from references, a local and a group, a
    /// dropped reference into the test target, conditional imports in two
    /// files of one target, and the test target feeding `caTests`.
    @Test
    func importsDraftModules() {
        let model = SyntaxDraftModel.modules(of: Self.imported())
        let expected = [
            Self.pair("Alpha", "Beta", facts: 2, files: 2),
            Self.pair("Alpha", "Darwin", facts: 1, files: 1, conditional: 1),
            Self.pair("Alpha", "Foundation", facts: 1, files: 1),
            Self.pair("Beta", "Alpha", facts: 3, files: 3),
            Self.pair("Beta", "Darwin", facts: 2, files: 2, conditional: 2),
            Self.pair("gamma-kit", "Alpha", facts: 1, files: 1),
            Self.pair("gamma-kit", "Beta", facts: 1, files: 1),
            Self.pair("gamma-kit", "Foundation", facts: 1, files: 1)
        ]
        #expect(model.pairs == expected, "\(model.pairs)")
        Self.expectValues(model, [
            Self.values([3, 1, 1, 1], bits: Self.half, pairs: 3),
            Self.values([2, 1, 1, 1], bits: Self.half, pairs: 2),
            Self.values([3, 2, 0, 0], bits: Self.one, pairs: 3)
        ])
        #expect(model.modules.map(\.isTest) == [false, false, true])
    }

    /// The instability drafts: 1/3, 2/3, 1/2, 1 and 0 by their bit patterns,
    /// nil for a target that imports and is imported by no target, and
    /// `Foundation` alone counted in `ceAll`, never in `cePackage`.
    @Test
    func instabilityDraftModules() {
        let thirds = SyntaxDraftModel.modules(of: Self.thirds())
        let thirdsPairs = [
            Self.pair("Alpha", "Beta", facts: 1, files: 1),
            Self.pair("Beta", "Alpha", facts: 1, files: 1),
            Self.pair("Beta", "gamma-kit", facts: 1, files: 1),
            Self.pair("gamma-kit", "Alpha", facts: 2, files: 2),
            Self.pair("gamma-kit", "Foundation", facts: 1, files: 1)
        ]
        #expect(thirds.pairs == thirdsPairs, "\(thirds.pairs)")
        Self.expectValues(thirds, [
            Self.values([1, 1, 2, 0], bits: Self.third, pairs: 1),
            Self.values([2, 2, 1, 0], bits: Self.twoThirds, pairs: 2),
            Self.values([2, 1, 1, 0], bits: Self.half, pairs: 2)
        ])
        let lone = SyntaxDraftModel.modules(of: Self.lone())
        let lonePairs = [
            Self.pair("Alpha", "Foundation", facts: 2, files: 2),
            Self.pair("Beta", "Alpha", facts: 1, files: 1)
        ]
        #expect(lone.pairs == lonePairs, "\(lone.pairs)")
        Self.expectValues(lone, [
            Self.values([1, 0, 1, 0], bits: 0, pairs: 1),
            Self.values([1, 1, 0, 0], bits: Self.one, pairs: 1),
            Self.values([0, 0, 0, 0], bits: nil, pairs: 0)
        ])
        #expect(lone.modules.allSatisfy { $0.isTest == false })
    }

    /// The listing order: NFC bytes first (`Zf` before `Zéro` in NFD,
    /// though `e` comes before `f`), code points breaking a tie between
    /// canonically equal texts (NFD `é` before NFC `é`), from before to.
    @Test
    func pairOrder() {
        #expect(SyntaxDraftModel.listPrecedes("Zf", "Ze\u{301}ro"))
        #expect(SyntaxDraftModel.listPrecedes("Ze\u{301}ro", "Zf") == false)
        #expect(SyntaxDraftModel.listPrecedes("e\u{301}", "\u{E9}"))
        #expect(SyntaxDraftModel.listPrecedes("\u{E9}", "e\u{301}") == false)
        #expect(SyntaxDraftModel.listPrecedes("Beta", "Beta") == false)
        let rows = [
            Self.pair("Beta", "Alpha", facts: 1, files: 1),
            Self.pair("Alpha", "gamma-kit", facts: 1, files: 1),
            Self.pair("Alpha", "Foundation", facts: 1, files: 1)
        ]
        let sorted = rows.sorted(by: SyntaxDraftModel.pairPrecedes)
        #expect(sorted.map(\.imported) == ["Foundation", "gamma-kit", "Alpha"])
    }

    /// The model's pairs are the import declarations of the rendered text:
    /// the four hand-built drafts, and a thousand drawn ones from the
    /// census's seed, read line by line (`SyntaxDraftImportText`).
    @Test
    func pairsReadTheText() throws {
        for draft in [Self.imported(), Self.thirds(), Self.lone(), Self.implicit()] {
            #expect(SyntaxDraftModel.modules(of: draft).pairs == SyntaxDraftImportText.pairs(of: draft))
        }
        var random = SyntaxModuleGenTests.seeded
        var conditional = 0
        for _ in 0..<SyntaxModuleGenTests.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            let pairs = SyntaxDraftModel.modules(of: draft).pairs
            #expect(pairs == SyntaxDraftImportText.pairs(of: draft), "\(draft.testDescription)")
            conditional += pairs.contains { $0.conditionalFacts > 0 } ? 1 : 0
        }
        // The census's "a conditional import" count: the model's pairs,
        // checked against the text above, meet it as often as the
        // generator draws it.
        #expect(conditional == SyntaxModuleGenTests.census["a conditional import"])
    }

    /// The model's unresolved extensions are none, and no extension head
    /// of the three hand-built drafts or of a thousand drawn ones from the
    /// census's seed, read from the text (`SyntaxDraftExtensionHeads`), is
    /// `A.B` with `A` a type of its target and `A.B` no held slot (design
    /// §2.5). Drawn heads include dotted ones, where one could arise, and
    /// the reading sees a head that is one.
    @Test
    func noHeadIsUnresolved() throws {
        let missing = SyntaxDraftExtensionHeads.Head(module: "Alpha", extendedType: "A0.Missing")
        #expect(SyntaxDraftExtensionHeads.unresolvable([missing], of: Self.lone()) == [missing])
        for draft in [Self.imported(), Self.thirds(), Self.lone()] {
            #expect(SyntaxDraftModel.modules(of: draft).unresolvedExtensions.isEmpty)
            let heads = SyntaxDraftExtensionHeads.heads(of: draft)
            let unresolvable = SyntaxDraftExtensionHeads.unresolvable(heads, of: draft)
            #expect(unresolvable.isEmpty, "\(unresolvable)")
        }
        var random = SyntaxModuleGenTests.seeded
        var dotted = 0
        for _ in 0..<SyntaxModuleGenTests.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            let heads = SyntaxDraftExtensionHeads.heads(of: draft)
            #expect(SyntaxDraftModel.modules(of: draft).unresolvedExtensions.isEmpty)
            let unresolvable = SyntaxDraftExtensionHeads.unresolvable(heads, of: draft)
            #expect(unresolvable.isEmpty, "\(unresolvable) in \(draft.testDescription)")
            dotted += heads.contains { $0.extendedType.contains(".") } ? 1 : 0
        }
        #expect(dotted > 0)
    }
}
