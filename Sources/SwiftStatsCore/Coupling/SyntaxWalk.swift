//
//  SyntaxWalk.swift
//  SwiftStatsCore
//
//  One SwiftCodeMetrics walk over the scan's own parse (M7b, design §1.3),
//  giving complexity and coupling from the same records. SwiftCodeMetrics'
//  output depends on input order (a merged type's kind and inheritance come
//  from its first declaration), so the walk fixes the order itself: targets
//  by name in code point order, each target's files by NFC bytes with code
//  point order breaking ties. Per target, the file pass runs on every core,
//  each result stored at its file's place, so the order never depends on
//  scheduling; then the module pass, one target at a time; and the file
//  passes are released before the next target. Each target's module
//  analysis is kept whole until the walk ends (`ModuleSyntax.analysis`),
//  so the peak holds every target's: the reduction of each one, before
//  the next target, to what the scan stores (design §1.3 item 4) is still
//  to come. The package pass runs once at the end, over slim copies of
//  the module analyses: it reads only each one's module, test flag,
//  imports and version (`PackagePass.swift:13-79`), so its result is the
//  same.
//  SwiftCodeMetrics is given C99 module names, which imports use.
//

import SwiftCodeMetrics

/// Runs SwiftCodeMetrics over every target of a scan.
enum SyntaxWalk {
    /// How the file passes of one target run.
    enum FileConcurrency: Sendable {
        /// On every core, each result stored at its file's place.
        case parallel
        /// One file after another.
        case serial
    }

    /// The options a scan analyses with: SwiftCodeMetrics' defaults, with
    /// SwiftLint's `ignores_case_statements` as the package sets it.
    static func options(ignoresCaseStatements: Bool) -> MetricsOptions {
        var options = MetricsOptions()
        options.complexity.swiftLintIgnoresCaseStatements = ignoresCaseStatements
        return options
    }

    /// The analysis of every target in `targets`, whose parsed files are
    /// `parsedByTarget`'s at the same place, with the file passes on every
    /// core.
    static func run(
        targets: [TargetSummary],
        parsedByTarget: [[ParsedFile]],
        names: ModuleNames,
        options: MetricsOptions,
        table: PlatformTable
    ) -> PackageSyntax {
        run(
            Array(zip(targets, parsedByTarget)),
            names: names,
            options: options,
            table: table,
            fileConcurrency: .parallel
        )
    }

    /// The analysis of every target in `targets`, each with its parsed
    /// files, with the file passes run as `fileConcurrency` says.
    static func run(
        _ targets: [(target: TargetSummary, files: [ParsedFile])],
        names: ModuleNames,
        options: MetricsOptions,
        table: PlatformTable,
        fileConcurrency: FileConcurrency
    ) -> PackageSyntax {
        let ordered = targets
            .map { target, files in (target: target, files: files.sorted(by: fileOrder)) }
            .sorted { CodePointOrder.precedes($0.target.name, $1.target.name) }
        var modules: [ModuleSyntax] = []
        var slim: [ModuleAnalysis] = []
        for (target, files) in ordered {
            let c99 = names.c99(of: target.name)
            let inputs = files.map { SourceFileInput(path: $0.path, tree: $0.tree) }
            let filePasses = filePasses(of: inputs, module: c99, options: options, concurrency: fileConcurrency)
            let analysis = SwiftCodeMetrics.analyzeModule(
                name: c99,
                isTest: target.isTest,
                files: filePasses,
                options: options,
                platformTable: table
            )
            let module = moduleSyntax(target: target, c99: c99, filePasses: filePasses, analysis: analysis)
            modules.append(module)
            slim.append(slimmed(module.analysis))
        }
        return PackageSyntax(
            modules: modules,
            package: SwiftCodeMetrics.analyzePackage(slim),
            warnings: warnings(of: modules)
        )
    }

    /// What the walk keeps of `target`, given its C99 name, the file passes
    /// of its files in walk order and the module pass over them: the files
    /// with the positions of their records, counted from the file passes,
    /// and the module pass, unless it reordered the records, when the
    /// module keeps the file passes' records and no coupling.
    static func moduleSyntax(
        target: TargetSummary,
        c99: String,
        filePasses: [FileAnalysis],
        analysis: ModuleAnalysis
    ) -> ModuleSyntax {
        var files: [ModuleSyntax.File] = []
        var start = 0
        for filePass in filePasses {
            files.append(ModuleSyntax.File(path: filePass.path, records: start ..< start + filePass.functions.count))
            start += filePass.functions.count
        }
        let keepsOrder = keepsOrder(
            filePasses: filePasses.map { $0.functions.map(\.lines) },
            modulePass: analysis.functions.map(\.lines)
        )
        var kept = analysis
        if keepsOrder == false {
            kept.functions = filePasses.flatMap(\.functions)
        }
        return ModuleSyntax(
            module: target.name,
            c99: c99,
            isTest: target.isTest,
            files: files,
            hasCoupling: keepsOrder,
            analysis: kept
        )
    }

    /// Whether the module pass's records, by their positions, are the file
    /// passes' records file by file in input order: as many, and each one
    /// at the place of the file-pass record it came from.
    static func keepsOrder<Position: Equatable>(filePasses: [[Position]], modulePass: [Position]) -> Bool {
        let concatenated = filePasses.flatMap(\.self)
        return concatenated.count == modulePass.count && zip(concatenated, modulePass).allSatisfy { $0 == $1 }
    }

    /// A warning, on no file, for each of `modules` whose module pass
    /// reordered its records, in walk order.
    static func warnings(of modules: [ModuleSyntax]) -> [ScanWarning] {
        modules.filter { $0.hasCoupling == false }.map { module in
            let message = "SwiftCodeMetrics' module pass reordered the records of \(module.module); "
                + "its coupling isn't joined"
            return ScanWarning(file: nil, message: message)
        }
    }

    /// Files by path in NFC byte order, code point order breaking ties.
    private static func fileOrder(_ lhs: ParsedFile, _ rhs: ParsedFile) -> Bool {
        if NFC.precedes(lhs.path, rhs.path) {
            return true
        }
        return NFC.precedes(rhs.path, lhs.path) == false && CodePointOrder.precedes(lhs.path, rhs.path)
    }

    /// The file pass of each of `inputs`, in input order.
    private static func filePasses(
        of inputs: [SourceFileInput],
        module: String,
        options: MetricsOptions,
        concurrency: FileConcurrency
    ) -> [FileAnalysis] {
        switch concurrency {
        case .parallel:
            Parallel.map(inputs) { input in
                SwiftCodeMetrics.analyzeFile(input, module: module, options: options)
            }

        case .serial:
            inputs.map { input in
                SwiftCodeMetrics.analyzeFile(input, module: module, options: options)
            }
        }
    }

    /// `analysis` with only what the package pass reads: its module, test
    /// flag, imports, version and options.
    private static func slimmed(_ analysis: ModuleAnalysis) -> ModuleAnalysis {
        var slim = analysis
        slim.functions = []
        slim.types = []
        slim.typeEdges = []
        slim.typeCycles = []
        slim.unresolvedExtensions = []
        return slim
    }
}
