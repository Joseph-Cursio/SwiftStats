//
//  ScanMeasurements.swift
//  SwiftStatsCore
//
//  What SwiftStats measures from the parsed trees, before the external
//  tools' findings are added.
//

/// SwiftStats' own measurements of a package.
struct ScanMeasurements {
    /// Function records, keys resolved and scores joined; side effects are
    /// joined after measuring.
    var records: [FunctionRecord]
    /// The key history knows a record by, by its key in `records`, where
    /// the two differ (`KeyCollisions.keysInFile`).
    let keysInFile: [String: String]
    /// Type records.
    let types: [TypeRecord]
    /// File records.
    let files: [FileRecord]
    /// Declarations the API surface counts.
    let declarations: [APIDeclaration]
    /// SwiftStats' own markers.
    let markers: [RawFinding]
    /// Each file's top-level statement lines, by path.
    let topLevelLines: [String: Set<Int>]
    /// The ranges of each file's freestanding macros, whose arguments get
    /// no records, by path.
    let macroArguments: [String: [SourceSpan]]
    /// Each file's `private` and `fileprivate` types, as dotted paths, by path.
    let fileScopedTypes: [String: FileScopedPaths]
    /// The test inventory.
    let tests: [TestRecord]
    /// What each test writes, by test key.
    let testReferences: [String: TestReferences]
    /// What each test helper writes, by helper key (`TestInventory`).
    let helperReferences: [String: TestReferences]
    /// Each Swift Testing test's identity, which `--skip` regexes match,
    /// by test key (`SwiftTestingIdentity`).
    let testIdentities: [String: SwiftTestingIdentity]
    /// Where each Swift Testing test's display name and traits are
    /// written, by test key (`TestInventory`).
    let testTraits: [String: [SourceSpan]]
    /// The path's components of each type a test target declares
    /// `@Suite`, by target (`SwiftTestingIdentity`).
    let testSuites: [String: Set<[String]>]
    /// The simple names of the types each typealias of a test target
    /// names, by alias, by target (`TestInventory`).
    let testAliases: [String: [String: Set<String>]]
    /// The properties of each test target, by target (`TestProperty`).
    let testProperties: [String: [TestProperty]]
    /// Each file's member records' selectors (`MemberSelector`), by the
    /// record's start, by path.
    let selectors: [String: [SourcePosition: String]]
    /// Each file's function and initialiser records' parameters
    /// (`CallSignature`), by the record's start, by path.
    let signatures: [String: [SourcePosition: CallSignature]]
    /// The test-target files whose leading comments carry a
    /// SwiftInferProperties suggestion identity, by identity.
    let stubs: [String: Set<String>]
    /// The law each `@CheckProperty` the macro accepts checks, by the
    /// place its marker names.
    let checkProperties: [RawFinding.Place: CheckPropertyKind]
    /// Law checks per production conformance; `kitDependency` is set when
    /// the report is assembled, from the package's dependencies.
    let laws: LawReport
    /// Each parsed file with its module.
    let parsed: [(module: String, file: ParsedFile)]
    /// Sitrep-compatible counts.
    let sitrep: SitrepReport
    /// The complexity definition behind the scores.
    let metrics: MetricsInfo
    /// SwiftCodeMetrics' types, edges, cycles and imports, and each
    /// target's module values, which its module-scope roll-up holds (M7b);
    /// its warnings are among `warnings`.
    let coupling: SyntaxCouplingBuilder.Built
    /// Problems found while measuring.
    let warnings: [ScanWarning]
    /// Whether SwiftEffectInference ran, so `records` carry side effects
    /// and production roll-ups count them.
    var effectsCollected = false
}
