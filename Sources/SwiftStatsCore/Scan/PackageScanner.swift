//
//  PackageScanner.swift
//  SwiftStatsCore
//
//  The T0 scan (PRD M0): ask SwiftPM for the package's targets and their
//  source files, parse every Swift file once, and derive both the function
//  records and the Sitrep-compatible counts from the same trees.
//

import Foundation

/// Scans a SwiftPM package at the syntax level.
public struct PackageScanner {
    /// Where package descriptions come from.
    let describer: any PackageDescriber
    /// Where the external collectors' tools come from.
    let tools: ToolLocator
    /// When set, the external tool adapters are skipped for this reason
    /// (SwiftStats' own measurements and the dependency graph still run);
    /// set after `init` through `skippingTools(for:)`.
    var toolSkipReason: String?
    /// What a scan that stores its snapshot adds to the SwiftMutator run
    /// it asks for (`MutationSaving`); nil for any other scan.
    private(set) var saving: MutationSaving?
    /// What a scan that stores its snapshot adds to the T1 group it asks
    /// for (`IndexSaving`); nil for any other scan.
    private(set) var indexSaving: IndexSaving?
    /// Where a scan records the task log of a T1 build it ran that failed;
    /// nil when nobody asks.
    private(set) var failedBuild: FailedBuildLog?
    /// Opens an index store (the directory holding `v5`) with a
    /// libIndexStore.dylib, for the `index` collector: the product's
    /// `IndexStoreReader`, or a test's recorded source.
    var indexSource: @Sendable (_ store: URL, _ library: URL) throws -> any IndexStoreSource = IndexStoreReader.open
    /// Where the scan takes SwiftCodeMetrics' platform table from: found
    /// beside the binary by default, or a test's own (M7b, design §1.4).
    var platformTable: PlatformTableSource = .located

    /// Creates a scanner that learns a package's targets through
    /// `describer` and finds external tools with `tools`, or skips them
    /// for `toolSkipReason` when it is given.
    public init(describer: any PackageDescriber, tools: ToolLocator = .path, toolSkipReason: String? = nil) {
        self.describer = describer
        self.tools = tools
        self.toolSkipReason = toolSkipReason
    }

    /// Creates a scanner that asks SwiftPM for package descriptions and
    /// finds external tools with `tools`.
    public init(tools: ToolLocator = .path) {
        self.init(describer: SwiftPMPackageDescriber(), tools: tools)
    }

    /// Records by file, then start position, then key, texts by NFC bytes.
    static func recordOrder(_ lhs: FunctionRecord, _ rhs: FunctionRecord) -> Bool {
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        if lhs.range.start != rhs.range.start {
            return lhs.range.start < rhs.range.start
        }
        return NFC.precedes(lhs.key, rhs.key)
    }

    /// Types by file, then start position, then name, texts by NFC bytes.
    static func typeOrder(_ lhs: TypeRecord, _ rhs: TypeRecord) -> Bool {
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        if lhs.range.start != rhs.range.start {
            return lhs.range.start < rhs.range.start
        }
        return NFC.precedes(lhs.name, rhs.name)
    }

    /// Warnings by file, then message, by NFC bytes (decided 2026-12-08).
    /// A warning with no file reads as an empty file, in the equality check
    /// as in the order, as `findingOrder` reads a missing file; otherwise
    /// one with no file and one with an empty file would tie without their
    /// messages being compared, and the order would not be a strict weak one.
    static func warningOrder(_ lhs: ScanWarning, _ rhs: ScanWarning) -> Bool {
        let (lhsFile, rhsFile) = (lhs.file ?? "", rhs.file ?? "")
        if lhsFile != rhsFile {
            return NFC.precedes(lhsFile, rhsFile)
        }
        return NFC.precedes(lhs.message, rhs.message)
    }

    /// Test records by file, then key, by NFC bytes.
    static func testOrder(_ lhs: TestRecord, _ rhs: TestRecord) -> Bool {
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        return NFC.precedes(lhs.key, rhs.key)
    }

    /// Reads and parses each target's files (`SourceDecoding`), warning
    /// about unreadable ones.
    private static func parseFiles(of targets: [TargetSummary], root: URL) -> ([[ParsedFile]], [ScanWarning]) {
        var warnings: [ScanWarning] = []
        let parsedByTarget = targets.map { target in
            target.files.compactMap { file -> ParsedFile? in
                guard let data = try? Data(contentsOf: root.appendingPathComponent(file)),
                      let parsed = SourceDecoding.parsedFile(data, path: file) else {
                    warnings.append(ScanWarning(file: file, message: "not readable as UTF-8; skipped"))
                    return nil
                }
                return parsed
            }
        }
        return (parsedByTarget, warnings)
    }

    /// The function, type and file records of every parsed file, target by
    /// target; files matching `generated` or carrying a known header are
    /// marked generated.
    private static func collect(
        _ targets: [TargetSummary],
        _ parsedByTarget: [[ParsedFile]],
        generated: [GlobPattern]
    ) -> CollectedRecords {
        var collected = CollectedRecords()
        // A test target's XCTestCase subclasses may descend from a base class
        // in another of the package's targets (swift-collections'
        // `CollectionTestCase`), so the whole package is indexed too.
        let packageTestCases = TestCaseClassIndex.testCaseClasses(in: parsedByTarget.flatMap { $0.map(\.tree) })
        let packageModules = Set(targets.map(\.name))
        for (target, parsed) in zip(targets, parsedByTarget) {
            let testCaseClasses = target.isTest
                ? TestCaseClassIndex.testCaseClasses(in: parsed.map(\.tree)).union(packageTestCases)
                : []
            let typeAccess = SourceDecoding.typeAccess(of: parsed, module: target.name)
            for file in parsed {
                let context = SourceDecoding.context(
                    of: file,
                    module: target.name,
                    isTestTarget: target.isTest,
                    testCaseClasses: testCaseClasses,
                    typeAccess: typeAccess
                )
                let functions = FunctionCollector.walked(file.tree, context: context)
                collected.records += functions.records
                collected.selectors[file.path] = functions.selectors
                collected.signatures[file.path] = functions.signatures
                collected.macroArguments[file.path] = functions.macroArguments
                collected.types += TypeCollector.collect(file.tree, context: context)
                collected.declarations += DeclarationCollector.collect(file.tree, context: context)
                collected.markers += MarkerCollector.collect(file.tree, context: context)
                collected.checkProperties.merge(CheckPropertyKind.collect(file, context: context)) { first, _ in first }
                collected.laws.append(LawSyntaxCollector.collect(
                    file.tree,
                    context: context,
                    packageModules: packageModules
                ))
                for identity in target.isTest ? PropertyTestLinks.stubIdentities(in: file.tree) : [] {
                    collected.stubs[identity, default: []].insert(file.path)
                }
                collected.fileScopedTypes[file.path] = FileScopedTypes.paths(in: file.tree)
                collected.topLevelLines[file.path] = FunctionCollector.topLevelLines(
                    in: file.tree,
                    converter: context.converter
                )
                collected.files.append(FileMeasure.record(
                    of: file,
                    module: target.name,
                    generated: GeneratedCode.isGenerated(file, globs: generated)
                ))
            }
        }
        return collected
    }

    /// The targets with the files `configuration` excludes left out, and
    /// those files, sorted.
    static func excluding(
        _ targets: [TargetSummary],
        by configuration: SwiftStatsConfiguration
    ) -> (targets: [TargetSummary], excluded: [String]) {
        let globs = configuration.excluded.map(GlobPattern.init)
        var excluded: [String] = []
        let kept = targets.map { target in
            let files = target.files.filter { file in
                let isExcluded = globs.contains { $0.matches(file) }
                if isExcluded {
                    excluded.append(file)
                }
                return isExcluded == false
            }
            return TargetSummary(
                name: target.name,
                type: target.type,
                isTest: target.isTest,
                path: target.path,
                files: files,
                dependencies: target.dependencies
            )
        }
        return (kept, excluded.sorted(by: NFC.precedes))
    }

    /// A warning for each key of `.swiftstats.yml` no collector reads yet.
    static func unusedKeyWarnings(_ configuration: SwiftStatsConfiguration) -> [ScanWarning] {
        configuration.unusedKeys.map { key in
            ScanWarning(
                file: configuration.source,
                message: "`\(key)` is accepted but not used yet; it has no effect on this scan"
            )
        }
    }

    /// The Sitrep facts of every file, in path order, and a warning for each
    /// type name declared with different first parents.
    private static func sitrep(_ parsedByTarget: [[ParsedFile]]) -> (SitrepReport, [ScanWarning]) {
        let sitrepFiles = parsedByTarget.flatMap(\.self)
            .sorted { NFC.precedes($0.path, $1.path) }
            .map { SitrepFileVisitor.facts(for: $0.tree, source: $0.source, path: $0.path) }
        let warnings = SitrepCounter.namesWithConflictingParents(in: sitrepFiles).map { name in
            ScanWarning(
                file: nil,
                message: "sitrep: \(name) is declared with different first parents; "
                    + "its UIKit and SwiftUI line counts follow the first declaration in path order"
            )
        }
        return (SitrepCounter.report(for: sitrepFiles), warnings)
    }

    /// SwiftStats' own measurements of `targets`' files, with the
    /// package's module names and the platform table `platformTable`
    /// gives, whose warnings join the scan's. SwiftCodeMetrics walks the
    /// parsed files once (`SyntaxWalk`), and each target's analysis is
    /// reduced before the next is walked (`SyntaxReduction`): its records
    /// joined to the function records (`SyntaxRecordJoin`), and its types
    /// to the type records, giving the syntax coupling
    /// (`SyntaxCouplingBuilder`).
    static func measure(
        _ targets: [TargetSummary],
        root: URL,
        configuration: SwiftStatsConfiguration,
        moduleNames: ModuleNames,
        platformTable: PlatformTableSource
    ) -> ScanMeasurements {
        let table = PlatformTableLocator.locate(platformTable)
        let (parsedByTarget, readWarnings) = parseFiles(of: targets, root: root)
        let collected = collect(targets, parsedByTarget, generated: configuration.generated.map(GlobPattern.init))
        let (resolved, collisionWarnings) = KeyCollisions.resolve(collected.records)
        let ignoresCases = SwiftLintSettings.ignoresCaseStatements(packageRoot: root)
        let parsed = zip(targets, parsedByTarget).flatMap { target, files in files.map { (target.name, $0) } }
        var reduction = SyntaxReduction(resolved, collected: collected, parsed: parsed, names: moduleNames)
        let syntax = SyntaxWalk.run(
            Array(zip(targets, parsedByTarget)),
            names: moduleNames,
            options: SyntaxWalk.options(ignoresCaseStatements: ignoresCases),
            table: table.table
        ) { reduction.reduce($0) }
        let (joined, coupling) = reduction.finish(syntax)
        let (sitrep, sitrepWarnings) = sitrep(parsedByTarget)
        let generatedFiles = Set(collected.files.filter(\.generated).map(\.path))
        let testModules = Set(targets.filter(\.isTest).map(\.name))
        let inventory = TestInventory.inventory(
            of: joined.records, in: parsed, testModules: testModules, generatedFiles: generatedFiles
        )
        return ScanMeasurements(
            records: joined.records,
            keysInFile: KeyCollisions.keysInFile(of: collected.records, resolved: resolved),
            types: collected.types,
            files: collected.files,
            declarations: collected.declarations,
            markers: collected.markers,
            topLevelLines: collected.topLevelLines,
            macroArguments: collected.macroArguments,
            fileScopedTypes: collected.fileScopedTypes,
            tests: inventory.tests,
            testReferences: inventory.references,
            helperReferences: inventory.helperReferences,
            testIdentities: inventory.identities,
            testTraits: inventory.traits,
            testSuites: inventory.suites,
            testAliases: inventory.aliases,
            testProperties: inventory.properties,
            selectors: collected.selectors,
            signatures: collected.signatures,
            stubs: collected.stubs,
            checkProperties: collected.checkProperties,
            laws: LawCheckCollector.detect(collected.laws, generatedFiles: generatedFiles),
            parsed: parsed,
            sitrep: sitrep,
            metrics: ComplexityScorer.metricsInfo(ignoresCaseStatements: ignoresCases, platformTable: table.sdkVersion),
            coupling: coupling,
            warnings: readWarnings + collisionWarnings + joined.warnings + coupling.warnings + syntax.warnings
                + sitrepWarnings + moduleNames.warnings + table.warnings
        )
    }

    /// `raw` findings attached to the measured records, types and files.
    static func attach(_ raw: [RawFinding], to measured: ScanMeasurements) -> [Finding] {
        let mapper = FindingMapper(measured: measured)
        return raw.map(mapper.finding(for:))
    }

    /// Scans the package rooted at `packageRoot`, with the `.swiftstats.yml`
    /// in its root when there is one; the coverage collector, the T1 group
    /// and the SwiftMutator collector run only when `tiers` asks for them
    /// (`scan --coverage`, `scan --index`, `scan --mutation`).
    public func scan(packageAt packageRoot: URL, tiers: RequestedTiers = .syntaxOnly) throws -> ScanReport {
        let file = packageRoot.standardizedFileURL.appendingPathComponent(SwiftStatsConfiguration.fileName)
        return try scan(
            packageAt: packageRoot,
            configurationFile: FileManager.default.fileExists(atPath: file.path) ? file : nil,
            tiers: tiers
        )
    }

    /// The same scanner, its scans storing their snapshots as `mutation`
    /// and `index` say.
    func saving(_ mutation: MutationSaving?, index: IndexSaving?) -> Self {
        var scanner = self
        scanner.saving = mutation
        scanner.indexSaving = index
        return scanner
    }

    /// The same scanner, its scans recording in `record` the task log of a
    /// T1 build they ran that failed, so the log can be named whether or
    /// not the scan then returns.
    public func recording(failedBuild record: FailedBuildLog?) -> Self {
        var scanner = self
        scanner.failedBuild = record
        return scanner
    }

    /// Scans the package rooted at `packageRoot` with the configuration in
    /// `configurationFile`, or the default configuration when it is nil;
    /// the coverage collector, the T1 group and the SwiftMutator collector
    /// run only when `tiers` asks for them.
    public func scan(
        packageAt packageRoot: URL,
        configurationFile: URL?,
        tiers: RequestedTiers = .syntaxOnly
    ) throws -> ScanReport {
        try run(packageAt: packageRoot, configurationFile: configurationFile, tiers: tiers, git: nil, ignoring: [])
            .report
    }
}
