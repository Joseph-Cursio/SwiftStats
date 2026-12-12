//
//  SyntaxPathsPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the shared checks of the
//  syntax paths properties (M7b PBT round 2, R2.4, R2.5; design D15,
//  design-v2 §9): R2.4's three, its walk ordering each target's files by
//  their paths' raw UTF-8 bytes, not by NFC, giving every pass
//  SwiftCodeMetrics' default options, and telling every module pass its
//  target is no test target; and R2.5's reduction merging the part of
//  the records of no walked target with its warnings emptied. Each defect
//  is a function giving the planted product's output on its meta-test's
//  input, a named example's (checked against it in scratch), and each
//  check must fail on it.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// R2.4's hand-planted defects in `SyntaxWalk`.
    enum WalkDefect {
        /// Each target's files ordered by their paths' raw UTF-8 bytes.
        case rawByteOrder
        /// Every pass given SwiftCodeMetrics' default options, not the
        /// scan's (`ignoresCaseStatements` not passed).
        case defaultOptions
        /// Every module pass told its target is no test target (`isTest`
        /// not passed).
        case noTestFlag
    }

    /// The walk `walked(_:ignoresCaseStatements:)` runs, as a `SyntaxWalk`
    /// with `defect` planted would run it: targets by name in code point
    /// order, each target's file passes in NFC order with code points
    /// breaking ties (raw byte order under `rawByteOrder`), then its
    /// module pass, handed over whole and kept slimmed, and the package
    /// pass over the slimmed analyses.
    static func walked(_ inputs: WalkInputs, ignoresCaseStatements: Bool, defect: WalkDefect) -> Walked {
        let options = defect == .defaultOptions
            ? MetricsOptions()
            : SyntaxWalk.options(ignoresCaseStatements: ignoresCaseStatements)
        let table = PlatformTableLocator.locate(Self.table).table
        let targets = inputs.targets.sorted { CodePointOrder.precedes($0.target.name, $1.target.name) }
        var handed: [ModuleSyntax] = []
        for (target, files) in targets {
            let c99 = inputs.names.c99(of: target.name)
            let ordered = files.sorted { lhs, rhs in
                defect == .rawByteOrder
                    ? Array(lhs.path.utf8).lexicographicallyPrecedes(Array(rhs.path.utf8))
                    : filePrecedes(lhs.path, rhs.path)
            }
            let filePasses = ordered.map { file in
                SwiftCodeMetrics.analyzeFile(
                    SourceFileInput(path: file.path, tree: file.tree),
                    module: c99,
                    options: options
                )
            }
            let analysis = SwiftCodeMetrics.analyzeModule(
                name: c99,
                isTest: defect == .noTestFlag ? false : target.isTest,
                files: filePasses,
                options: options,
                platformTable: table
            )
            handed.append(SyntaxWalk.moduleSyntax(target: target, c99: c99, filePasses: filePasses, analysis: analysis))
        }
        let kept = handed.map { $0.with(analysis: slim($0.analysis)) }
        let syntax = PackageSyntax(
            modules: kept,
            package: SwiftCodeMetrics.analyzePackage(kept.map(\.analysis)),
            warnings: SyntaxWalk.warnings(of: kept)
        )
        return Walked(handed: handed, syntax: syntax)
    }

    /// `reduced` with the warnings of the records of no walked target left
    /// out, its records and matches kept: on `ghostAndStrayInputs()` (and
    /// only shown there), the output of a reduction merging that part
    /// with its warnings emptied (R2.5's planted defect, "`merged`
    /// dropping the last part's warnings" read as the reduction's own
    /// merge). It is no general copy of that product: it joins the part
    /// over an empty package, where `finish` passes the walk's, and drops
    /// every warning equal to one of that join's, so a walked part's
    /// equal warning would go too.
    static func silencingUnwalked(_ reduced: ReductionOutcome, inputs: ReductionInputs) -> ReductionOutcome {
        let walked = Set(inputs.targets.map(\.target.name))
        let unwalked = PackageSyntax(modules: [], package: SwiftCodeMetrics.analyzePackage([]), warnings: [])
        let leftOver = SyntaxRecordJoin.join(
            inputs.records.filter { walked.contains($0.module) == false },
            syntax: unwalked,
            files: []
        )
        let silenced = Set(leftOver.warnings)
        let joined = SyntaxRecordJoin.Joined(
            records: reduced.joined.records,
            matches: reduced.joined.matches,
            warnings: reduced.joined.warnings.filter { silenced.contains($0) == false }
        )
        return ReductionOutcome(joined: joined, coupling: reduced.coupling)
    }

    @Test("a planted defect's walk fails oneCallPathIsTheWalk's law: files ordered by their raw bytes")
    func rawByteOrderDefectDetected() {
        // `nfdFileNameWalksInNFCOrder`'s target: `Ze\u{301}ro.swift` and
        // `Zf.swift`, whose raw bytes and NFC order them apart.
        let (target, described) = Self.nfdPair()
        let inputs = Self.walkInputs(described: [described], targets: [target])
        let walked = Self.walked(inputs, ignoresCaseStatements: false)
        let planted = Self.walked(inputs, ignoresCaseStatements: false, defect: .rawByteOrder)

        #expect(Self.checkWalk(walked, against: [target], ignoresCaseStatements: false))
        #expect(planted.handed.first?.analysis.imports.map(\.module) == ["Darwin", "Foundation"])
        PlantedDefect.expectDetected("files ordered by their raw bytes", sourceLocation: #_sourceLocation) {
            Self.checkWalk(planted, against: [target], ignoresCaseStatements: false)
        }
    }

    @Test("a planted defect's walk fails oneCallPathIsTheWalk's law: ignoresCaseStatements not passed")
    func defaultOptionsDefectDetected() throws {
        // `couplingFixtureIsTheOneCallPath`'s inputs, walked with
        // `ignores_case_statements` set, as that example walks them.
        let (inputs, targets) = try Self.couplingFixture()
        let walked = Self.walked(inputs, ignoresCaseStatements: true)
        let planted = Self.walked(inputs, ignoresCaseStatements: true, defect: .defaultOptions)
        let settings = planted.handed.map(\.analysis.options.complexity.swiftLintIgnoresCaseStatements)

        #expect(Self.checkWalk(walked, against: targets, ignoresCaseStatements: true))
        #expect(settings.isEmpty == false && settings.contains(true) == false)
        PlantedDefect.expectDetected("ignoresCaseStatements not passed", sourceLocation: #_sourceLocation) {
            Self.checkWalk(planted, against: targets, ignoresCaseStatements: true)
        }
    }

    @Test("a planted defect's walk fails oneCallPathIsTheWalk's law: isTest not passed")
    func testFlagDefectDetected() throws {
        // `couplingFixtureIsTheOneCallPath`'s inputs, whose
        // `CouplingCoreTests` is a test target.
        let (inputs, targets) = try Self.couplingFixture()
        let walked = Self.walked(inputs, ignoresCaseStatements: true)
        let planted = Self.walked(inputs, ignoresCaseStatements: true, defect: .noTestFlag)
        let flags = (walked: walked.handed.map(\.analysis.isTest), planted: planted.handed.map(\.analysis.isTest))

        #expect(Self.checkWalk(walked, against: targets, ignoresCaseStatements: true))
        #expect(flags.walked.contains(true))
        #expect(flags.planted.contains(true) == false)
        PlantedDefect.expectDetected("isTest not passed", sourceLocation: #_sourceLocation) {
            Self.checkWalk(planted, against: targets, ignoresCaseStatements: true)
        }
    }

    @Test("a planted defect's reduction fails reducedWalkIsTheWholeWalk's law: the unwalked part's warnings emptied")
    func silencedPartDefectDetected() throws {
        // `ghostAndStrayRecordsReduceAsOneJoin`'s inputs: among the records,
        // one of `Ghost`, a target no walk knows.
        let inputs = try Self.ghostAndStrayInputs()
        let reduced = Self.reducedWalk(inputs)
        let whole = Self.wholeWalk(inputs)
        let planted = Self.silencingUnwalked(reduced, inputs: inputs)

        #expect(Self.checkReduction(reduced, against: whole))
        #expect(planted.joined.warnings.count == reduced.joined.warnings.count - 1)
        PlantedDefect.expectDetected("the unwalked part's warnings emptied", sourceLocation: #_sourceLocation) {
            Self.checkReduction(planted, against: whole)
        }
    }
}
