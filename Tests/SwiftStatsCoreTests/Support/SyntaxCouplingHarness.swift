//
//  SyntaxCouplingHarness.swift
//  SwiftStatsCoreTests
//
//  The syntax coupling builder's inputs (M7b, design §3, step 4) for the
//  Coupling fixture and for source texts of one target `Lib`, or of
//  several library targets: the walk, SwiftStats' measured records and
//  type records, and the parsed files.
//  A test edits SwiftCodeMetrics' analysis of one target, leaves out
//  function or type records, or changes the file-scoped paths, then builds
//  the block as a scan builds it, so each warning of design §3.7 can be
//  raised on purpose. This file imports SwiftCodeMetrics, so it spells
//  none of the four names both modules declare.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore

/// The syntax coupling builder's inputs, editable.
struct SyntaxCouplingHarness {
    /// The package's walk inputs.
    let inputs: SyntaxWalkHarness.Inputs
    /// SwiftStats' measurements of the package.
    let measured: ScanMeasurements
    /// The walk, as edited.
    private(set) var syntax: PackageSyntax
    /// The type records and file-scoped paths the builder reads.
    var collected: CollectedRecords
    /// The keys of the function records left out of the function join.
    var droppedRecords: Set<String> = []

    /// The inputs of `inputs`, measured and walked as a scan does.
    init(_ inputs: SyntaxWalkHarness.Inputs) {
        self.inputs = inputs
        measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        var records = CollectedRecords()
        records.types = measured.types
        records.fileScopedTypes = measured.fileScopedTypes
        collected = records
    }

    /// The Coupling fixture's inputs.
    static func coupling() throws -> Self {
        Self(try SyntaxWalkHarness.coupling())
    }

    /// The inputs of `sources`, each a file name under `Sources/Lib/` and
    /// its text, as the files of one library target `Lib`, written to a
    /// temporary package that is removed once they are measured.
    static func files(_ sources: [(name: String, source: String)]) throws -> Self {
        try targets(["Lib": sources])
    }

    /// The inputs of `sources`, by library target name, each a file name
    /// under `Sources/<target>/` and its text, written to a temporary
    /// package that is removed once they are measured.
    static func targets(_ sources: [String: [(name: String, source: String)]]) throws -> Self {
        var files: [String: String] = [:]
        for (target, texts) in sources {
            for (name, source) in texts {
                files["Sources/\(target)/\(name)"] = source
            }
        }
        let described = sources.keys.sorted().map { target in
            DescribedTarget(
                name: target,
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/\(target)",
                sources: (sources[target] ?? []).map(\.name).sorted()
            )
        }
        let package = try TemporaryPackage(files, targets: described)
        defer {
            package.remove()
        }
        let targets = TargetResolver.resolve(DescribedPackage(name: "Probe", targets: package.targets))
        let parsedByTarget = try targets.map { target in
            try target.files.map { path in
                let data = try Data(contentsOf: package.root.appendingPathComponent(path))
                guard let parsed = SourceDecoding.parsedFile(data, path: path) else {
                    throw CocoaError(.fileReadInapplicableStringEncoding)
                }
                return parsed
            }
        }
        return Self(SyntaxWalkHarness.Inputs(
            root: package.root,
            targets: targets,
            parsedByTarget: parsedByTarget,
            names: ModuleNames(targets: package.targets)
        ))
    }

    /// The inputs of `source` as the one file `File.swift` of target `Lib`.
    static func single(_ source: String) throws -> Self {
        try files([(name: "File.swift", source: source)])
    }

    /// The function join of the measured records, those in
    /// `droppedRecords` left out, to the walk.
    func functions() -> SyntaxRecordJoin.Joined {
        let files = zip(inputs.targets, inputs.parsedByTarget).flatMap { target, parsed in
            parsed.map { (module: target.name, file: $0) }
        }
        let records = measured.records.filter { droppedRecords.contains($0.key) == false }
        return SyntaxRecordJoin.join(records, syntax: syntax, files: files)
    }

    /// The type join, as the builder makes it.
    func typeJoin() -> SyntaxTypeJoin.Joined {
        let offsets = TreeOffsets(inputs.parsedByTarget.flatMap(\.self))
        return SyntaxTypeJoin.join(
            syntax,
            types: collected.types,
            functions: functions(),
            offsets: offsets,
            names: inputs.names
        )
    }

    /// The block, module values and warnings, built as a scan builds them.
    func built() -> SyntaxCouplingBuilder.Built {
        SyntaxCouplingBuilder.build(syntax, functions(), collected, inputs.parsedByTarget, names: inputs.names)
    }

    /// Edits SwiftCodeMetrics' analysis of target `module` with `edit`.
    mutating func editAnalysis(of module: String, _ edit: (inout ModuleAnalysis) -> Void) {
        let modules = syntax.modules.map { walked in
            guard walked.module == module else {
                return walked
            }
            var analysis = walked.analysis
            edit(&analysis)
            return ModuleSyntax(
                module: walked.module,
                c99: walked.c99,
                isTest: walked.isTest,
                files: walked.files,
                hasCoupling: walked.hasCoupling,
                analysis: analysis
            )
        }
        syntax = PackageSyntax(modules: modules, package: syntax.package, warnings: syntax.warnings)
    }

    /// Leaves out the type records `drop` names.
    mutating func dropTypes(where drop: (TypeRecord) -> Bool) {
        collected.types.removeAll(where: drop)
    }
}
