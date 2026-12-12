//
//  SyntaxPathsPBT.swift
//  SwiftStatsCoreTests
//
//  Properties of the syntax walk's paths (M7b PBT round 2, PR 1, R2.4):
//  over small drafted packages (`SyntaxModuleGen.drafted`), each with
//  SwiftLint's `ignores_case_statements` drawn, the walk a scan runs
//  (`SyntaxWalk`, its file passes on every core) gives the analyses
//  SwiftCodeMetrics' own one-call path gives (`analyzeModule(_:)` over a
//  `ModuleInput`, then `analyzePackage`), the path the checker's probe was
//  built on (design §10.2). Its shared check is in `+WalkChecks`, its named
//  examples in `+WalkExamples`, the census of its cases in
//  `SyntaxPathsCensusTests`, and the planted defect meta-tests of R2.4 and
//  R2.5 in `+Defects`. And the scan's reduced walk gives what one
//  join and one build over the whole walk give (R2.5, `+Reduction`).
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the syntax walk against SwiftCodeMetrics' one-call path,
/// and of its reduction against the whole walk.
@Suite("Syntax paths: properties", .tags(.pbt))
struct SyntaxPathsPBT {
    /// A drafted package, and whether its `.swiftlint.yml` sets
    /// `cyclomatic_complexity.ignores_case_statements`.
    struct WalkCase: Sendable, CustomTestStringConvertible {
        /// The package.
        let draft: SyntaxModuleDraft
        /// The SwiftLint setting the walk's options carry.
        let ignoresCaseStatements: Bool

        /// The setting, then the package's files.
        var testDescription: String {
            "// ignores_case_statements: \(ignoresCaseStatements)\n" + draft.testDescription
        }
    }

    /// How often the case sets `ignores_case_statements`: half the time,
    /// so both options are walked in most runs.
    static let ignoresCaseRate: Float = 0.5

    /// The cases: a draft, then the setting.
    static let walkCases = zip(SyntaxModuleGen.drafted, Gen.bool(ignoresCaseRate)).map { draft, ignores in
        WalkCase(draft: draft, ignoresCaseStatements: ignores)
    }

    /// The platform table the walk is given: the Coupling fixture's
    /// trimmed one, through the scan's own source (`PlatformTableSource`),
    /// as every drafted property takes it, so no value depends on the SDK.
    static let table = SyntaxWalkHarness.fixtureTable

    /// When the third target, `gamma-kit`, is walked as a test target,
    /// whether or not it holds a type: the class where a module pass not
    /// given its target's test flag shows (`SyntaxModuleDraft.testTarget`
    /// counts only one holding a type).
    static let walkedTestTarget = "a test target walked"
    /// When the case sets `ignores_case_statements`.
    static let ignoresCases = "ignores_case_statements set"
    /// When a walked target has two files whose names order one way by
    /// their raw UTF-8 bytes and the other by their NFC's, and both files
    /// import a module: SwiftCodeMetrics lists every file's imports in file
    /// order, each naming its file, so a file order shows in the module
    /// analysis whatever else the files hold. `nfcOrderDiffers` counts the
    /// names alone, where the walk's own file list shows the order.
    static let importsShowFileOrder = "two files whose orders disagree, both importing"

    /// The base runs of `oneCallPathIsTheWalk` (design-v2 R2.4): a run
    /// costs about 10 ms. `SyntaxPathsCensusTests` pins every count below,
    /// out of its 1,000 cases. The card's 100 runs, with its 1.5× margin,
    /// ask for a count of 194. The card's required classes clear it: NFC
    /// order differing from raw-byte order (313) and the dashed target
    /// (322). So do the narrower class where the imports show a file order
    /// (241, raised from 149 by `SyntaxModuleGen.nfdFileRate`), the setting
    /// set (506) and several targets (655). A test target walked, the only
    /// class where a module pass not given its test flag shows, comes in
    /// 160, under 194, and the weight deciding it
    /// (`SyntaxModuleGen.testTargetRate`) also decides which slots every
    /// other target may name, so the runs rise instead, as R2.2's and
    /// R2.6's cards let theirs (design-v2 §2.3 would raise the weight; the
    /// owner is asked which), to D14's count for it with the margin:
    /// ln(10⁻⁶)/ln(1 − 0.160/1.5) = 122.5, so 123. Unmargined, 123 runs
    /// miss it with chance `(1 - 0.160)^123`, about 4.9 × 10⁻¹⁰ (D14
    /// asks 80).
    static let walkRuns = 123

    /// The classes `oneCallPathIsTheWalk` must reach: the card's two (NFC
    /// order differing from raw-byte order, and the dashed target, whose
    /// C99 name the module passes take), the narrower file-order class the
    /// analyses show, a test target walked, the setting set, and several
    /// targets, so the package pass reads more than one module.
    static let walkAntecedents = [
        walkedTestTarget, importsShowFileOrder, SyntaxModuleDraft.nfcOrderDiffers, SyntaxModuleDraft.dashedTarget,
        ignoresCases, SyntaxModuleDraft.severalTargets
    ]

    /// The classes `walkCase` falls in: its draft's, and this property's
    /// own, read from its decisions and its files' text (`targets`).
    static func walkLabels(of walkCase: WalkCase, targets: [OneCallTarget]) -> [String] {
        let draft = walkCase.draft
        var labels = draft.labels
        if draft.thirdIsTest, draft.targetCount > SyntaxModuleDraft.dashedPlace {
            labels.append(Self.walkedTestTarget)
        }
        if walkCase.ignoresCaseStatements {
            labels.append(Self.ignoresCases)
        }
        if targets.contains(where: Self.importsShowAnOrder) {
            labels.append(Self.importsShowFileOrder)
        }
        return labels
    }

    /// Whether two of `target`'s files order one way by their names' raw
    /// UTF-8 bytes and the other by their NFC's (Foundation's, as the
    /// draft's own label reads them), and both hold an `import` line.
    static func importsShowAnOrder(_ target: OneCallTarget) -> Bool {
        let importing = target.files.filter { file in
            file.source.split(separator: "\n").contains { $0.hasPrefix("import ") }
        }
        let names = importing.map { $0.path.split(separator: "/").last.map(String.init) ?? $0.path }
        return SyntaxModuleDraft.holdsOrderDisagreement(names)
    }

    /// Invariant: the walk a scan runs over a drafted package hands its
    /// reduction, target by target, a module whose name, C99 name, test
    /// flag, files, per-file record ranges and coupling flag are the
    /// target's, and whose SwiftCodeMetrics analysis, encoded with sorted
    /// keys, has the bytes of SwiftCodeMetrics' one-call path over the
    /// target; keeps each module with that analysis slimmed; gives the
    /// one-call package pass's bytes; and warns of nothing.
    /// Why it holds: M7b design §1.2 (C99 names in), §1.3 (targets by name
    /// in code point order, files by `NFC.precedes`, the file passes in
    /// parallel, each result at its file's place, the module pass given
    /// the C99 name, the test flag, the scan's options and the table, the
    /// per-file record counts, the slim package pass) and §1.4 (the table
    /// from its source); Spec §13.1 (`analyzeModule` over a `ModuleInput`
    /// is the file pass of every file, then the module pass).
    /// Why it might not: drafts reach no module pass that reorders its
    /// records (`hasCoupling` false, and its warning, are examples in
    /// `SyntaxWalkTests`), no name tie under `NFC.precedes`, and no switch,
    /// so the setting shows through the options the analysis carries, not
    /// through a score; the walk is handed its targets and files in one
    /// order only, the reverse of `TargetResolver`'s NFC order
    /// (`walkIsOrderFree` tries others).
    /// Oracle: differential (SwiftCodeMetrics' one-call path, as the
    /// checker's probe calls it, design §10.2); shares: SwiftCodeMetrics
    /// itself, SwiftParser, the normaliser `NFC.precedes` (pinned by
    /// `NFCTests`), and the drafts' literal C99 names; it doesn't share
    /// the walk's order, table source, options, `ModuleNames` or
    /// `CodePointOrder` (it decodes the table itself, sets the option
    /// itself and breaks ties by code points itself); planted defects:
    /// files ordered by raw bytes (meta-test), files or targets left in
    /// the order given, `ignoresCaseStatements` not passed (meta-test),
    /// `isTest` not passed (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "the walk's module and package analyses are SwiftCodeMetrics' one-call path's, byte for byte",
        .timeLimit(PBTBudget.timeLimit)
    )
    func oneCallPathIsTheWalk() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.walkRuns), input: Self.walkCases) { walkCase in
            PBTTrace.note(walkCase)
            let targets = Self.oneCallTargets(of: walkCase.draft)
            Self.walkLabels(of: walkCase, targets: targets).forEach(tally.fire)
            let walked = Self.walked(
                Self.walkInputs(described: walkCase.draft.describedTargets, targets: targets),
                ignoresCaseStatements: walkCase.ignoresCaseStatements
            )
            if Self.checkWalk(walked, against: targets, ignoresCaseStatements: walkCase.ignoresCaseStatements)
                == false {
                PBTTrace.firstFailure(walkCase, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.walkAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
