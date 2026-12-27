//
//  IndexAdapter.swift
//  SwiftStatsCore
//
//  The `index` collector (M7, design §2–§4): it reads the index store the
//  T1 build wrote, in process, through indexstore-db's `IndexStore`
//  reader, for the records' USRs, references and coupling. It runs only
//  with the T1 group (`scan --index`, `BuildAdapter`), and, linked rather
//  than run, takes no `path`. A run locates the toolchain's
//  `libIndexStore.dylib` and the store, opens it through the scanner's
//  factory, walks it (`IndexWalk`, classing units with `UnitFilter`),
//  moves stale and other-module units out of the store, joins the
//  definitions to the records (`USRJoin`), gives each record without a
//  USR its reason (`USRReason`), and counts the references, module edges,
//  types and cycles, and M7b's type edges and system modules
//  (`IndexCoupling`). Nothing is partial: anything that doesn't read
//  fails the collector, its reason free of absolute paths.
//

import Foundation

/// The `index` collector.
enum IndexAdapter {
    /// What a run of the collector gave.
    struct Run {
        /// Its result and run time.
        let timed: TimedAdapterResult
        /// The index results mapped onto the scan; nil unless it ran.
        let report: IndexReport?
        /// The USRs whose definitions in the read records have the local
        /// property, which the `periphery` collector classes local
        /// variables by (design §5.3); empty unless it ran.
        let localUSRs: Set<SpelledName>
        /// Whether its quarantine moved the stale and other-module units
        /// out of the store; true even when it failed after that, so the
        /// `periphery` collector leaves the quarantine folder as it is.
        let quarantineRan: Bool
        /// What the dead-code mapping reads from the index (design §5.4);
        /// nil unless it ran.
        let deadCode: DeadCodeIndex?
    }

    /// What a read of the store gave.
    private struct Read {
        /// The results mapped onto the scan.
        let report: IndexReport
        /// The USRs defined local.
        let localUSRs: Set<SpelledName>
        /// What the dead-code mapping reads.
        let deadCode: DeadCodeIndex
        /// The warnings describing the results.
        let warnings: [ScanWarning]
    }

    /// What a read of the store needs from the scan.
    struct Scan {
        /// The package root.
        let root: URL
        /// The scan's records, in its record order.
        let records: [FunctionRecord]
        /// The scan's type records.
        let types: [TypeRecord]
        /// The scanned files.
        let files: [FileRecord]
        /// The scanned targets.
        let targets: [TargetSummary]
        /// Each file's top-level statement lines, by path.
        let topLevelLines: [String: Set<Int>]
        /// Each file's `private` and `fileprivate` types, as dotted paths,
        /// by path.
        let fileScopedTypes: [String: FileScopedPaths]
        /// The scan's warnings, which name its key collisions.
        let warnings: [ScanWarning]
        /// The modules each target's parsed files re-export
        /// (`@_exported import`), by target name.
        var exportedImports: [String: Set<String>] = [:]
        /// The scan's parsed files, by path, which the type edges' sites
        /// are classed from (M7b, design §5.3).
        var parsed: [String: ParsedFile] = [:]
        /// The ranges of each file's freestanding macros, by path.
        var macroArguments: [String: [SourceSpan]] = [:]
    }

    /// A read that can't go on.
    struct Failure: Error, CustomStringConvertible {
        /// Why, for the collector's reason.
        let description: String
    }

    /// The collector's name in a snapshot and in `.swiftstats.yml`.
    static let name = "index"
    /// The collector's options, in order (design §1.8): the reader, where
    /// `libIndexStore.dylib` comes from, and each mapping's rule, M7b's
    /// type edges last (M7b design §5.5).
    static let options = [
        "reader: indexstore-db IndexStore " + IndexStoreReader.pinned.prefix(shortPinLength),
        "libIndexStore: toolchain",
        "units: " + UnitFilter.rule,
        "usr: " + USRJoin.rule,
        "references: " + ReferenceGraph.rule,
        "types: " + TypeOwnership.rule,
        TypeEdges.optionLead + TypeEdges.rule
    ]
    /// Why the collector fails when the store holds none of the package's
    /// units while the scan has records in targets the build compiles.
    static let noUnitsReason = "the store holds no unit of the package's targets"
    /// How many characters of the pinned revision the options name.
    private static let shortPinLength = 7
    /// The kind of target the build never compiles.
    private static let pluginType = "plugin"
    /// The product kind whose targets are library modules.
    static let libraryKind = "library"
    /// How an Objective-C USR starts.
    private static let objcPrefix = "c:"
    /// The compiler option naming the module a task log's command compiles.
    private static let moduleNameOption = "-module-name"

    /// The collector's run over the store of the build that left
    /// `products`, for `scan`, opened by `factory`: ran with its results,
    /// or failed, saying why.
    static func run(
        products: BuildSession.Products,
        scan: Scan,
        opening factory: (_ store: URL, _ library: URL) throws -> any IndexStoreSource
    ) -> Run {
        var quarantineRan = false
        let (outcome, milliseconds) = Stopwatch.time {
            Result { try read(products: products, scan: scan, opening: factory, quarantineRan: &quarantineRan) }
        }
        let result: AdapterResult
        switch outcome {
        case .success(let read):
            result = AdapterResult(
                status: CollectorStatus(
                    name: name,
                    state: .ran,
                    version: IndexStoreReader.version,
                    reason: nil,
                    options: options
                ),
                findings: [],
                warnings: read.warnings
            )

        case .failure(let error):
            let replacements = [
                (products.scratch, CoverageCommand.buildPlaceholder),
                (products.toolchain.directory, CoverageCommand.toolchainPlaceholder),
                (scan.root, CoverageCommand.packagePlaceholder)
            ]
            result = .failed(
                name,
                error: Failure(description: SwiftInferTargetRun.reason(for: error, replacing: replacements)),
                options: options
            )
        }
        let read = try? outcome.get()
        return Run(
            timed: TimedAdapterResult(result: result, executable: nil, identity: nil, milliseconds: milliseconds),
            report: read?.report,
            localUSRs: read?.localUSRs ?? [],
            quarantineRan: quarantineRan,
            deadCode: read?.deadCode
        )
    }

    /// The store of `products` read for `scan`: located, opened by
    /// `factory`, walked, its stale and other-module units moved out
    /// (`quarantineRan` set as soon as they are), and its definitions
    /// joined to the records.
    private static func read(
        products: BuildSession.Products,
        scan: Scan,
        opening factory: (_ store: URL, _ library: URL) throws -> any IndexStoreSource,
        quarantineRan: inout Bool
    ) throws -> Read {
        let location = try IndexStoreLocator.locate(products)
        let source = try factory(location.store, location.library)
        let filter = try UnitFilter(
            root: IndexStoreReader.realPath(scan.root.path),
            scratch: products.scratch.path,
            package: products.package
        )
        let snapshot = try IndexWalk.walk(source, filter: filter)
        let quarantined = try filter.quarantine(snapshot)
        quarantineRan = true
        let plugins = Set(products.package.targets.filter { $0.type == pluginType }.map(\.name))
        try needUnits(snapshot, plugins: plugins, records: scan.records)
        let changed = Set(products.changedFiles)
        let files = Set(scan.files.map(\.path))
        let join = USRJoin(snapshot: snapshot, scan: scan, changedFiles: changed)
        let coupling = IndexCoupling(
            snapshot: snapshot,
            join: join,
            scan: scan,
            joinable: files.subtracting(changed),
            packageTargets: Set(filter.modules.values)
        )
        let evidence = evidence(snapshot, join: join, plugins: plugins, records: scan.records, products: products)
        let report = IndexReport(
            store: summary(of: snapshot, quarantined: quarantined.count),
            libraryModules: libraryModules(
                products.package,
                reading: Set(snapshot.readUnits.map(\.module)),
                exports: scan.exportedImports
            ),
            records: recordUSRs(scan.records, join: join, coupling: coupling, evidence: evidence),
            definitions: definitions(of: join),
            disagreements: join.disagreements,
            withoutRecord: join.withoutRecord,
            collisions: join.collisions(records: scan.records, warnings: scan.warnings),
            moduleEdges: coupling.moduleEdges,
            types: coupling.types,
            familyReferences: coupling.familyReferences,
            familyTypeReferences: coupling.familyTypeReferences,
            files: hashedFiles(scan.files.map(\.path), hashes: products.hashes),
            edgeLists: coupling.typeEdges.lists
        )
        return Read(
            report: report,
            localUSRs: localUSRs(in: snapshot),
            deadCode: coupling.deadCode,
            warnings: coupling.warnings
        )
    }

    /// Throws the collector's failure when `snapshot` read no unit of the
    /// package's targets while `records` has a record outside the
    /// `plugins` targets, which the build never compiles.
    private static func needUnits(_ snapshot: IndexSnapshot, plugins: Set<String>, records: [FunctionRecord]) throws {
        if snapshot.readUnits.isEmpty, records.contains(where: { plugins.contains($0.module) == false }) {
            throw Failure(description: noUnitsReason)
        }
    }

    /// What tells why a record of `records` has no USR: `snapshot`'s units
    /// and read files, `join`'s definitions and disagreements, the
    /// `plugins` targets and what `products`' build changed and compiled.
    private static func evidence(
        _ snapshot: IndexSnapshot,
        join: USRJoin,
        plugins: Set<String>,
        records: [FunctionRecord],
        products: BuildSession.Products
    ) -> USRReason.Evidence {
        USRReason.Evidence(
            pluginTargets: plugins,
            changedFiles: Set(products.changedFiles),
            definitions: join.definitionPositions,
            unitModules: Set(snapshot.units.map(\.module)),
            readFiles: readFiles(of: snapshot),
            inDisagreement: join.inDisagreement,
            compiles: compiled(records, snapshot: snapshot, products: products).contains
        )
    }

    /// The USRs that `snapshot`'s records define with the local property.
    static func localUSRs(in snapshot: IndexSnapshot) -> Set<SpelledName> {
        var usrs: Set<SpelledName> = []
        for record in snapshot.records {
            for occurrence in record.occurrences
            where occurrence.roles & IndexSymbolKind.Role.definition != 0
                && occurrence.properties & IndexSymbolKind.Property.local != 0 {
                usrs.insert(occurrence.usr)
            }
        }
        return usrs
    }

    /// Each of `records`' USRs from `join`, or the reason from `evidence`
    /// that it has none, with its coupling from `coupling`.
    private static func recordUSRs(
        _ records: [FunctionRecord],
        join: USRJoin,
        coupling: IndexCoupling,
        evidence: USRReason.Evidence
    ) -> [IndexRecordUSR] {
        records.map { record in
            IndexRecordUSR(
                key: record.key,
                usr: join.primary[record.key]?.text,
                usrAccessor: join.secondary[record.key]?.text,
                reason: join.primary[record.key] == nil ? USRReason.first(for: record, evidence: evidence) : nil,
                coupling: coupling.records[record.key]
            )
        }
    }

    /// The scanned files at `paths` with their hashes after the build
    /// (`hashes`, by path), by path in NFC by its bytes (decided
    /// 2026-12-08), as the scan lists its files.
    static func hashedFiles(_ paths: [String], hashes: [String: String]) -> [IndexFileHash] {
        paths.sorted(by: NFC.precedes).map { IndexFileHash(path: $0, sha256: hashes[$0]) }
    }

    /// What `join` counted.
    private static func definitions(of join: USRJoin) -> IndexDefinitions {
        IndexDefinitions(
            joined: join.joinedCount,
            implicit: join.implicitCount,
            secondary: join.secondary.count,
            objc: join.primary.values.count { $0.text.hasPrefix(objcPrefix) }
        )
    }

    /// The main files of the units `snapshot` read, by module.
    private static func readFiles(of snapshot: IndexSnapshot) -> [String: Set<String>] {
        Dictionary(grouping: snapshot.readUnits, by: \.module).mapValues { Set($0.map(\.path)) }
    }

    /// The store as `snapshot` read it, `quarantined` units moved out.
    private static func summary(of snapshot: IndexSnapshot, quarantined: Int) -> IndexStoreSummary {
        IndexStoreSummary(
            layout: IndexStoreSummary.swiftBuildLayout,
            counts: IndexUnitCounts(snapshot.units.map(\.unitClass), quarantined: quarantined),
            records: snapshot.records.count,
            occurrences: snapshot.records.reduce(0) { $0 + $1.occurrences.count },
            units: snapshot.units.filter(\.unitClass.isListed).map { unit in
                IndexUnitRow(
                    name: unit.name,
                    target: unit.module,
                    mainFile: unit.path,
                    triple: unit.triple,
                    unitClass: unit.unitClass
                )
            }
        )
    }

    /// The targets of `records` that no unit of `snapshot` names but whose
    /// compile the build's task log names (`-module-name <C99 name>`); the
    /// log is read only when some target has no unit.
    private static func compiled(
        _ records: [FunctionRecord],
        snapshot: IndexSnapshot,
        products: BuildSession.Products
    ) -> Set<String> {
        let unindexed = Set(records.map(\.module)).subtracting(snapshot.units.map(\.module))
        guard unindexed.isEmpty == false, let log = try? Data(contentsOf: products.log) else {
            return []
        }
        let text = String(bytes: log, encoding: .utf8) ?? String(bytes: log, encoding: .isoLatin1) ?? ""
        let named = moduleNames(inLog: text)
        let modules = Dictionary(products.package.targets.map { ($0.name, $0.c99name) }) { first, _ in first }
        return unindexed.filter { modules[$0].map(named.contains) ?? false }
    }

    /// Every module a compile in the task log `log` names: each word
    /// following `-module-name`.
    private static func moduleNames(inLog log: String) -> Set<String> {
        var names: Set<String> = []
        for line in log.split(whereSeparator: \.isNewline) where line.contains(moduleNameOption) {
            let words = line.split(whereSeparator: \.isWhitespace)
            for (index, word) in zip(words.indices, words) where word == moduleNameOption && index + 1 < words.count {
                names.insert(String(words[index + 1]))
            }
        }
        return names
    }
}
