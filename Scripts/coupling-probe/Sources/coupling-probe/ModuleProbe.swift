//
//  ModuleProbe.swift
//  coupling-probe
//
//  One target: its files are read and parsed in NFC-byte order, then
//  SwiftCodeMetrics' one-call path, `analyzeModule(ModuleInput(...),
//  platformTable:)`, gives the module analysis (not SwiftStats' separate
//  `analyzeFile` and `analyzeModule(name:...)` calls). `RecordFiles` gives
//  each record its file.
//

import Foundation
import SwiftCodeMetrics

/// Analyses one target.
struct ModuleProbe {
    /// The target.
    let target: ProbeTarget
    /// The package root.
    let root: URL
    /// The options for every pass.
    let options: MetricsOptions
    /// The platform table, passed explicitly.
    let table: PlatformTable

    /// The type declarations of a parsed file.
    private static func typeDeclarations(of source: SourceFile) -> [TypeDeclarationOutput] {
        guard let tree = source.tree else {
            return []
        }
        let visitor = TypeDeclarationVisitor(tree: tree, path: source.path)
        visitor.walk(tree)
        return visitor.declarations
    }

    /// The module's output, its analysis and its failed self-checks.
    func run() -> ModuleResult {
        let sources = target.files.map { SourceFile(path: $0, root: root) }
        let inputs = sources.compactMap { source in
            source.tree.map { SourceFileInput(path: source.path, tree: $0) }
        }
        let analysis = SwiftCodeMetrics.analyzeModule(
            ModuleInput(name: target.module, files: inputs, isTest: target.isTest),
            options: options,
            platformTable: table
        )
        let recordFiles = RecordFiles(
            target: target.name,
            module: target.module,
            inputs: inputs,
            analysis: analysis,
            options: options
        )
        let unread = sources.filter { $0.tree == nil }.map { source in
            "\(target.name): \(source.path) doesn't read as UTF-8, so it isn't analysed"
        }
        let files = sources.map { source in
            FileOutput(
                path: source.path,
                decoded: source.tree != nil,
                byteOrderMark: source.hasByteOrderMark,
                records: recordFiles.counts[source.path] ?? 0,
                typeDeclarations: Self.typeDeclarations(of: source),
                ifConfigBlocks: source.tree.map(IfConfigBlocks.ranges) ?? []
            )
        }
        let functions = analysis.functions.enumerated().map { index, record in
            FunctionOutput(record, index: index, file: recordFiles.files[index])
        }
        return ModuleResult(
            output: output(files: files, functions: functions, analysis: analysis),
            analysis: analysis,
            checks: unread + recordFiles.checks
        )
    }

    /// The JSON for the target.
    private func output(files: [FileOutput], functions: [FunctionOutput], analysis: ModuleAnalysis) -> ModuleOutput {
        ModuleOutput(
            target: target.name,
            module: target.module,
            computedModuleName: target.computedModuleName,
            targetType: target.type,
            isTest: target.isTest,
            describedSources: target.describedSources,
            files: files,
            functions: functions,
            types: analysis.types,
            typeEdges: analysis.typeEdges,
            typeCycles: analysis.typeCycles,
            unresolvedExtensions: analysis.unresolvedExtensions,
            imports: analysis.imports,
            version: analysis.version
        )
    }
}
