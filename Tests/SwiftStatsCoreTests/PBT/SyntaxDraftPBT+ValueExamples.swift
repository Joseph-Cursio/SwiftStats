//
//  SyntaxDraftPBT+ValueExamples.swift
//  SwiftStatsCoreTests
//
//  The named examples of `valuesFollowTheDraftsEdges` (M7b PBT round 2,
//  R2.3), each a hand-built draft measured and passed to the property's
//  shared check, its module values worked by hand from Spec §10.1–§10.2
//  and design §2.5: imports under `#if` count as conditional facts of
//  their pair, the condition kept once; a test target's import feeds
//  `caTests`, never `caDirect`; a target no production target imports,
//  importing none itself, has a nil instability, its `_Concurrency`
//  import a pair left out of `ceAll`; and two locals of one name in one
//  host, naming one type, are two of its in-edge sources (Spec §9.5,
//  design §3.5), so its `caWithinModule` is 2. The first three drafts
//  (`conditionalImportDraft`, `testTargetDraft`,
//  `noProductionImportDraft`) also feed planted defect meta-tests in
//  `+EdgeValueDefects` and `+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// The pool place of `Beta`'s first slot.
    static let betaSlot = SyntaxModuleDraft.slotsPerTarget

    /// The pool place of `gamma-kit`'s first slot: the third target's,
    /// two targets of `slotsPerTarget` slots in.
    static let gammaSlot = 10

    /// The file slot of `Beta`'s first file: the second target's, one
    /// target of `fileNames.count` files in.
    static let betaFile = SyntaxModuleDraft.fileNames.count

    /// A draft of one target for each of `files`, with that many files,
    /// the third a test target when `thirdIsTest`, holding `held` (by pool
    /// place) and `references`, each file slot importing `imports` at its
    /// place (target × 3 + file), else nothing more.
    static func valueDraft(
        files: [Int],
        thirdIsTest: Bool,
        held: [Int: SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference],
        imports: [Int: SyntaxModuleDraft.Imports]
    ) -> SyntaxModuleDraft {
        SyntaxModuleDraft(
            targetCount: files.count,
            thirdIsTest: thirdIsTest,
            fileCounts: files + Array(repeating: 1, count: SyntaxModuleDraft.targetNames.count - files.count),
            nfdFiles: false,
            slots: (0..<SyntaxModuleGen.poolSize).map { held[$0] ?? absent },
            references: references,
            locals: [],
            groups: [],
            imports: (0..<SyntaxModuleGen.fileSlots).map { imports[$0] ?? .bare },
            twins: [],
            shadow: .absent
        )
    }

    /// What a scan of `draft`'s package stores for the module half: its
    /// import pairs by (from, to), and its module values by target.
    static func modules(
        of draft: SyntaxModuleDraft
    ) throws -> (report: SyntaxCouplingReport, values: [String: SyntaxModuleValues]) {
        let coupling = try measured(draft).coupling
        return (coupling.report, coupling.moduleValues)
    }

    /// `conditionalImportCountsConditional`'s draft, which a planted
    /// defect meta-test in `+EdgeValueDefects` shares: `Alpha/Main.swift`
    /// holds `import Beta`, `#if canImport(Darwin)` `import Darwin`
    /// `#endif`, and `struct A0` with `let ref0: B0`; `Alpha/extra.swift`
    /// the same imports, and `struct A1` with `func sig1(_ value: B0)`;
    /// `Beta/Main.swift` `import Foundation` and `struct B0`.
    static func conditionalImportDraft() -> SyntaxModuleDraft {
        Self.valueDraft(
            files: [Self.twoFiles, 1],
            thirdIsTest: false,
            held: [
                0: Self.topStruct(at: 0, file: 0, fileScoped: false),
                1: Self.topStruct(at: 1, file: 1, fileScoped: false),
                Self.betaSlot: Self.topStruct(at: 0, file: 0, fileScoped: false)
            ],
            references: [Self.refer(0, Self.betaSlot, .stored), Self.refer(1, Self.betaSlot, .signature)],
            imports: [0: .conditional, 1: .conditional, Self.betaFile: .foundation]
        )
    }

    /// `testTargetFeedsCaTests`' draft, which the dashed target's planted
    /// defect meta-test in `+Defects` shares: `Beta/Main.swift` holds
    /// `import Alpha` and `struct B0` with `let ref0: A0`;
    /// `gamma-kit/Main.swift` (a test target, C99 `gamma_kit`) `import
    /// Alpha`, `import Beta` and `struct G0` with `let ref1: A0` and `func
    /// sig2(_ value: B0)`; `Alpha/Main.swift` `struct A0`.
    static func testTargetDraft() -> SyntaxModuleDraft {
        Self.valueDraft(
            files: [1, 1, 1],
            thirdIsTest: true,
            held: [0, Self.betaSlot, Self.gammaSlot].reduce(into: [:]) { held, place in
                held[place] = Self.topStruct(at: 0, file: 0, fileScoped: false)
            },
            references: [
                Self.refer(Self.betaSlot, 0, .stored),
                Self.refer(Self.gammaSlot, 0, .stored),
                Self.refer(Self.gammaSlot, Self.betaSlot, .signature)
            ],
            imports: [:]
        )
    }

    /// `noProductionImportGivesNilInstability`'s draft, which the
    /// `_Concurrency` planted defect meta-test in `+EdgeValueDefects`
    /// shares: `Alpha/Main.swift` holds `import _Concurrency` and `struct
    /// A0`; `Alpha/extra.swift` `import Foundation`; `Beta/Main.swift`
    /// nothing; `gamma-kit/Main.swift` (a test target) `import Alpha` and
    /// `struct G0` with `let ref0: A0`.
    static func noProductionImportDraft() -> SyntaxModuleDraft {
        Self.valueDraft(
            files: [Self.twoFiles, 1, 1],
            thirdIsTest: true,
            held: [
                0: Self.topStruct(at: 0, file: 0, fileScoped: false),
                Self.gammaSlot: Self.topStruct(at: 0, file: 0, fileScoped: false)
            ],
            references: [Self.refer(Self.gammaSlot, 0, .stored)],
            imports: [0: .implicit, 1: .foundation]
        )
    }

    @Test("imports under #if count as conditional facts of their pair, the condition kept once")
    func conditionalImportCountsConditional() throws {
        let draft = Self.conditionalImportDraft()
        let (report, values) = try Self.modules(of: draft)
        let darwin = report.moduleEdges.first { $0.fromModule == "Alpha" && $0.toModule == "Darwin" }

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(report.moduleEdges.map { "\($0.fromModule) -> \($0.toModule)" }
            == ["Alpha -> Beta", "Alpha -> Darwin", "Beta -> Foundation"])
        #expect(darwin?.facts == 2)
        #expect(darwin?.conditionalFacts == 2)
        #expect(darwin?.conditions == ["canImport(Darwin)"])
        #expect(darwin?.files == 2)
        #expect(values["Alpha"]?.ceAll == 2)
        #expect(values["Alpha"]?.cePackage == 1)
        #expect(values["Alpha"]?.instability == 1)
        #expect(values["Beta"]?.caDirect == 1)
        #expect(values["Beta"]?.instability == 0)
    }

    @Test("a test target's imports feed caTests, never caDirect")
    func testTargetFeedsCaTests() throws {
        let draft = Self.testTargetDraft()
        let (report, values) = try Self.modules(of: draft)

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(values["Alpha"]?.caDirect == 1)
        #expect(values["Alpha"]?.caTests == 1)
        #expect(values["Alpha"]?.instability == 0)
        #expect(values["Beta"]?.caDirect == 0)
        #expect(values["Beta"]?.caTests == 1)
        #expect(values["Beta"]?.instability == 1)
        #expect(values["gamma-kit"]?.cePackage == 2)
        #expect(values["gamma-kit"]?.caDirect == 0)
    }

    @Test("a target no production target imports, importing none, has no instability; _Concurrency is no ce")
    func noProductionImportGivesNilInstability() throws {
        let draft = Self.noProductionImportDraft()
        let (report, values) = try Self.modules(of: draft)
        let alpha = values["Alpha"]

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(report.moduleEdges.contains { $0.fromModule == "Alpha" && $0.toModule == "_Concurrency" })
        #expect(alpha?.ceAll == 1)
        #expect(alpha?.cePackage == 0)
        #expect(alpha?.caDirect == 0)
        #expect(alpha?.caTests == 1)
        #expect(alpha != nil && alpha?.instability == nil)
        #expect(values["Beta"].map { $0.ceAll == 0 && $0.instability == nil } == true)
    }

    @Test("two locals of one name in one host, naming one type, are two of its in-edge sources")
    func siblingLocalsAreTwoSources() throws {
        // `Alpha/Main.swift`: `struct A0` with `func local0()` and `func
        // local1()`, each declaring `struct Local1` with `let ref: A1`;
        // `struct A1`. The two locals share a three-part key (module,
        // path, kind class) and differ by `localTo`, so A1 has two
        // distinct in-edge sources by full identity, one by that key.
        let held = [0, 1].map { Self.topStruct(at: $0, file: 0, fileScoped: false) }
        let locals = [false, true].map { sibling in
            SyntaxModuleDraft.Local(host: 0, name: 1, target: 1, form: .stored, sibling: sibling, sameTarget: true)
        }
        let draft = Self.alphaDraft(files: (1, false), held: held, locals: locals, groups: [], twins: [])
        let (report, values) = try Self.modules(of: draft)

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(report.types.first { $0.typePath == "A1" }?.caWithinModule == 2)
    }
}
