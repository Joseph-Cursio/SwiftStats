//
//  ScanReport.swift
//  SwiftStatsCore
//
//  The output of `swiftstats scan` (PRD M0, M1a): the package's function,
//  type and file records, their roll-ups, the Sitrep-compatible counts and
//  what each collector found.
//  It holds no timestamps or absolute paths, so scanning the same tree twice
//  gives byte-identical JSON.
//

/// The result of scanning one package.
public struct ScanReport: Codable, Hashable, Sendable {
    /// The version of this output format. Bumped on any change a reader
    /// would notice: 2 adds complexity, size and shape (M1a); 3 adds
    /// generated files, findings, risk markers, API surface, the test
    /// inventory and dependencies (M1b); 4 adds each function's body lines
    /// (M2); 5 adds history (M3); 6 adds side effects, conformances, law
    /// checks, property-test suggestions and clones (M4); 7 adds the
    /// coverage collector, its coverage mapped to records and rolled up,
    /// and each record's access level and owning type (M5); 8 adds each
    /// file's SHA-256 and the SwiftMutator collector, whose status every
    /// scan lists and whose results are mapped to records (M6); 9 adds the
    /// T1 group's collectors, `build`, `index` and `periphery`, whose
    /// statuses every scan lists, the build's type-check timings mapped to
    /// records and its warnings as `swiftc` findings, the index's USRs,
    /// referrers and coupling (module edges, types, USR type cycles, family
    /// references), rolled up for every scope, and outskirts' dead code
    /// mapped to records, with each line ratio's dead lines (M7); 10 adds
    /// the SwiftCodeMetrics coupling definition, platform table and
    /// swift-syntax release to `metrics`, each record's SwiftCodeMetrics
    /// coupling values, the `syntaxCoupling` block (types, type edges,
    /// type cycles, import pairs, unresolved extensions and the
    /// cross-check), the index's type edges and system modules, and the
    /// roll-ups' coupling figures (M7b); 11 adds the tests that refer to
    /// each public function themselves (`directTests`), to its coverage and
    /// the roll-ups' (issue 57); 12 adds to the coverage its crash markers
    /// the lines' counts don't settle, the attached regions that using an
    /// instance runs, and whether files and attachments are generated
    /// (issue 65); 13 adds to each syntax type edge its references inside
    /// an `#if` (issue 147); 14 adds to each record's coverage whether a
    /// program the tests started ran it (`inStartedPrograms`, issue 182); 15
    /// adds the local packages in the folder that the scan left out
    /// (`leftOutPackages`, issue 178).
    public static let currentSchemaVersion = 15

    /// The output format version (`currentSchemaVersion` when written).
    public let schemaVersion: Int
    /// The tool that wrote the report.
    public let tool: ToolInfo
    /// The SwiftCodeMetrics versions behind the complexity and coupling
    /// values.
    public let metrics: MetricsInfo
    /// The package name from `Package.swift`.
    public let package: String
    /// What `.swiftstats.yml` excluded.
    public let configuration: ScanConfigurationSummary
    /// The scanned targets, sorted by name.
    public let targets: [TargetSummary]
    /// Function records, sorted by file, then position, then key.
    public let records: [FunctionRecord]
    /// Type records, sorted by file, then position.
    public let types: [TypeRecord]
    /// File records, sorted by path.
    public let files: [FileRecord]
    /// Size, shape and complexity per module and for the project.
    public internal(set) var rollups: [Rollup]
    /// Sitrep-compatible project counts (PRD §7.1).
    public let sitrep: SitrepReport
    /// Each external collector's run, sorted by name (PRD §6.5).
    public let collectors: [CollectorStatus]
    /// Every finding, in `PackageScanner.findingOrder`'s total order: by
    /// first location, then tool, rule and message, then severity, kind,
    /// category, symbol and every location, each string by its UTF-8 bytes
    /// (PRD §7.16, decided 2026-12-03): `String`'s order for NFC text, but
    /// two spellings of one text need not sort together, and two findings
    /// tie only when they are the same, byte for byte.
    public internal(set) var findings: [Finding]
    /// The test inventory, sorted by file, then key (PRD §7.8).
    public let tests: [TestRecord]
    /// Direct dependencies, pins and the resolved graph (PRD §7.14).
    public let dependencies: DependencyReport
    /// Non-fatal problems, sorted.
    public internal(set) var warnings: [ScanWarning]
    /// What the side-effect run produced beyond each record's facts; absent
    /// when SwiftEffectInference didn't run (PRD §7.10).
    public let effects: EffectSummary?
    /// SwiftInferProperties' suggestions, attached to records; absent when
    /// it didn't run (PRD §7.11).
    public let properties: PropertyReport?
    /// SwiftCloneDetector's clone classes in the production files, attached
    /// to records; absent when it didn't run (PRD §7.12).
    public let clones: CloneReport?
    /// Law checks per production conformance; always present (PRD §7.11).
    public let laws: LawReport
    /// The coverage collector's results, mapped to records; absent when it
    /// didn't run (M5, PRD §7.8).
    public let coverage: CoverageReport?
    /// The SwiftMutator collector's results, mapped to records; absent when
    /// it didn't run or left no results (M6, design §3).
    public let mutation: MutationReport?
    /// The T1 build's type-check timings, mapped to records, and the
    /// counts of what it left out; absent when the `build` collector
    /// didn't run (M7, design §6, §9.2). Its warnings are `swiftc`
    /// findings.
    public internal(set) var build: BuildReport?
    /// The `index` collector's results from the T1 build's index store:
    /// its units, the records' USRs and the reasons some have none, the
    /// USR lists, the records' referrers, the module edges, the types with
    /// their fan-in and cycles, the family references and the files hashed
    /// after the build; absent when the collector didn't run (M7, design
    /// §2–§4, §9.2).
    public internal(set) var index: IndexReport?
    /// The `periphery` collector's results: outskirts' two runs, every
    /// entry with its class and place, the records the unused production
    /// entries cover and each run's dead lines per module; absent when the
    /// collector didn't run (M7, design §5, §9.2).
    public internal(set) var deadCode: DeadCodeReport?
    /// SwiftCodeMetrics' types with their values, the edges and cycles
    /// between them, each target's import pairs and unresolved
    /// extensions, and the cross-check against the index (M7b, design
    /// §2.3–§2.5, §6); present exactly when `metrics.couplingDefinition`
    /// is set.
    public internal(set) var syntaxCoupling: SyntaxCouplingReport?
    /// The local packages in the package's folder that it depends on and
    /// the scan doesn't cover, sorted by path; empty when there are none
    /// (PRD §7.14).
    public internal(set) var leftOutPackages: [LeftOutPackage] = []
    /// What the history collector found; absent when it didn't run (PRD §7.13).
    public internal(set) var history: HistoryReport?
}
