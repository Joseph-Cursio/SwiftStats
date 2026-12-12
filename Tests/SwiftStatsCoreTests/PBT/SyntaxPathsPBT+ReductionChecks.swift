//
//  SyntaxPathsPBT+ReductionChecks.swift
//  SwiftStatsCoreTests
//
//  The inputs, subject, oracle and shared check of
//  `reducedWalkIsTheWholeWalk` (M7b PBT round 2, R2.5). The inputs are a
//  package measured as a scan measures it (`PackageScanner.measure`): its
//  function records, keys resolved, with the scores and coupling the
//  scan's own join gave them cleared, its type records and file-scoped
//  paths, its parsed files and its module names; the walk is given the
//  targets and files the case walks. The subject is the scan's reduced
//  walk: `SyntaxWalk`'s reducing `run` handing each target to
//  `SyntaxReduction.reduce`, then `finish`. The oracle is the other
//  product path: `SyntaxWalk`'s `run` that keeps every analysis, one
//  `SyntaxRecordJoin.join` and one `SyntaxCouplingBuilder.build` over it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// What both paths are given.
    struct ReductionInputs {
        /// The walked targets, each with its walked files.
        let targets: [(target: TargetSummary, files: [ParsedFile])]
        /// The package's module names.
        let names: ModuleNames
        /// The function records, keys resolved, neither scored nor coupled.
        let records: [FunctionRecord]
        /// The type records and file-scoped paths.
        let collected: CollectedRecords

        /// The walked files, each with its target's name.
        var parsed: [(module: String, file: ParsedFile)] {
            targets.flatMap { target, files in files.map { (module: target.name, file: $0) } }
        }
    }

    /// What a path gives: the records joined and the syntax coupling.
    struct ReductionOutcome {
        /// The records, their matches and the join's warnings.
        let joined: SyntaxRecordJoin.Joined
        /// The block, the module values and the builder's warnings.
        let coupling: SyntaxCouplingBuilder.Built
    }

    /// The platform table both walks are given: the Coupling fixture's
    /// trimmed one, through the scan's own source, as every drafted
    /// property takes it.
    static let reductionTable = PlatformTableLocator.locate(table).table

    /// The inputs of `reductionCase`: its package written, described and
    /// measured as a scan measures it, then removed, its walk leaving out
    /// what the case leaves out; nil when the package can't be written.
    static func reductionInputs(of reductionCase: ReductionCase) -> ReductionInputs? {
        let names = SyntaxModuleDraft.targetNames
        let file = reductionCase.unwalkedFile.map { (target: names[$0.target], name: $0.name) }
        return reductionInputs(
            files: reductionCase.files,
            described: reductionCase.described,
            unwalkedTarget: reductionCase.unwalkedTarget.map { names[$0] },
            unwalkedFile: file,
            reversesRecords: reductionCase.reversesRecords
        )
    }

    /// The inputs of the package of `files`, by target name, described as
    /// `described`, measured as a scan measures it: the walk leaves out
    /// target `unwalkedTarget` and the file `unwalkedFile` names, and the
    /// records are reversed when `reversesRecords`; nil when the package
    /// can't be written.
    static func reductionInputs(
        files: [String: [(name: String, source: String)]],
        described: [DescribedTarget],
        unwalkedTarget: String?,
        unwalkedFile: (target: String, name: String)?,
        reversesRecords: Bool
    ) -> ReductionInputs? {
        guard let made = try? CouplingPackage(files: files, described: described) else {
            return nil
        }
        defer { made.remove() }
        let measured = PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: SwiftStatsConfiguration(),
            moduleNames: made.names,
            platformTable: table
        )
        let left = unwalkedFile.map { "/\($0.target)/\($0.name)" }
        let walked = made.targets.filter { $0.name != unwalkedTarget }.map { target in
            let walkedFiles = measured.parsed
                .filter { parsed in
                    parsed.module == target.name && left.map { parsed.file.path.hasSuffix($0) } != true
                }
                .map(\.file)
            let summary = TargetSummary(
                name: target.name,
                type: target.type,
                isTest: target.isTest,
                path: target.path,
                files: walkedFiles.map(\.path),
                dependencies: target.dependencies
            )
            return (target: summary, files: walkedFiles)
        }
        let records = measured.records.map { record in
            var cleared = record
            cleared.complexity = nil
            cleared.coupling = nil
            return cleared
        }
        var collected = CollectedRecords()
        collected.types = measured.types
        collected.fileScopedTypes = measured.fileScopedTypes
        return ReductionInputs(
            targets: walked,
            names: made.names,
            records: reversesRecords ? records.reversed() : records,
            collected: collected
        )
    }

    /// The subject: the walk a scan runs over `inputs`, each target's
    /// whole analysis handed to a `SyntaxReduction` of the records, then
    /// the reduction finished.
    static func reducedWalk(_ inputs: ReductionInputs) -> ReductionOutcome {
        var reduction = SyntaxReduction(
            inputs.records,
            collected: inputs.collected,
            parsed: inputs.parsed,
            names: inputs.names
        )
        let syntax = SyntaxWalk.run(
            inputs.targets,
            names: inputs.names,
            options: SyntaxWalk.options(ignoresCaseStatements: false),
            table: reductionTable
        ) { reduction.reduce($0) }
        let (joined, coupling) = reduction.finish(syntax)
        return ReductionOutcome(joined: joined, coupling: coupling)
    }

    /// The oracle: the walk over `inputs` that keeps every analysis whole,
    /// its file passes on every core as the scan's, then one join of every
    /// record and one build.
    static func wholeWalk(_ inputs: ReductionInputs) -> ReductionOutcome {
        let syntax = SyntaxWalk.run(
            inputs.targets,
            names: inputs.names,
            options: SyntaxWalk.options(ignoresCaseStatements: false),
            table: reductionTable,
            fileConcurrency: .parallel
        )
        let joined = SyntaxRecordJoin.join(inputs.records, syntax: syntax, files: inputs.parsed)
        let coupling = SyntaxCouplingBuilder.build(
            syntax,
            joined,
            inputs.collected,
            inputs.targets.map(\.files),
            names: inputs.names
        )
        return ReductionOutcome(joined: joined, coupling: coupling)
    }

    /// Whether `reduced` is `whole`, one issue recorded per part that
    /// isn't: the records, in order, with their scores and coupling; their
    /// matches; the join's warnings; the block's JSON bytes; the module
    /// values; and the builder's warnings.
    static func checkReduction(_ reduced: ReductionOutcome, against whole: ReductionOutcome) -> Bool {
        var holds = checkRecords(reduced.joined.records, whole.joined.records)
        let parts = [
            (reduced.joined.matches == whole.joined.matches, """
            the matches are \(reduced.joined.matches.map(describe)), not \(whole.joined.matches.map(describe))
            """),
            (reduced.joined.warnings == whole.joined.warnings, """
            the join warned \(reduced.joined.warnings.map(\.message)), not \(whole.joined.warnings.map(\.message))
            """),
            (reduced.coupling.moduleValues == whole.coupling.moduleValues, """
            the module values are \(reduced.coupling.moduleValues), not \(whole.coupling.moduleValues)
            """),
            (reduced.coupling.warnings == whole.coupling.warnings, """
            the builder warned \(reduced.coupling.warnings.map(\.message)), \
            not \(whole.coupling.warnings.map(\.message))
            """)
        ]
        for (agrees, message) in parts where agrees == false {
            Issue.record("reduced: \(message)")
            holds = false
        }
        let block = (encoded(reduced.coupling.report), encoded(whole.coupling.report))
        return checkBytes(block.0, block.1, what: "the reduced block", oracle: "one build's") && holds
    }

    /// Whether `reduced` are `whole`, recording an issue at the first
    /// place they part when not.
    static func checkRecords(_ reduced: [FunctionRecord], _ whole: [FunctionRecord]) -> Bool {
        guard reduced != whole else {
            return true
        }
        let first = zip(reduced, whole).prefix { $0 == $1 }.count
        let show = { (records: [FunctionRecord]) in
            records.indices.contains(first) ? String(describing: records[first]) : "none"
        }
        Issue.record("""
        reduced: \(reduced.count) records, one join \(whole.count); the first to differ, at \(first): \
        reduced \(show(reduced)), one join \(show(whole))
        """)
        return false
    }

    /// `match` as an issue shows it.
    static func describe(_ match: SyntaxRecordJoin.Match?) -> String {
        match.map { "\($0.module).\($0.record)" } ?? "-"
    }
}
