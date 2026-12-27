//
//  CrossCheckFacts.swift
//  SwiftStatsCore
//
//  What the cross-check reads (M7b, design §6.1, §6.8), every fact a
//  stored one: the scan's schema, its `index` collector run and targets;
//  the syntax types (identity, test target, where to look), edges (kinds,
//  target class, alias flag, credited references, first reference),
//  cycles and import pairs, and each target's module values from its
//  module-scope roll-up; M7's `typeIndex` rows and module edges with
//  M7b's `typeEdge` rows (masks parsed) and system modules; and the scan's
//  own type records (where they are, whether under an `#if`) and each
//  function record's enclosing type, by key; and the local types both sides
//  name the function of. `init(report:)` takes them from a scan report,
//  whose blocks a fresh scan builds from the rows it writes; tests build
//  them by hand.
//

/// The stored facts of both sides the cross-check compares.
struct CrossCheckFacts: Sendable {
    /// The scan's schema.
    var schemaVersion = ScanReport.currentSchemaVersion
    /// The `index` collector's run; nil when the report has none.
    var indexRun: CollectorStatus?
    /// The package's targets.
    var targets: [Target] = []
    /// Every syntax type.
    var syntaxTypes: [SyntaxType] = []
    /// Every stored syntax edge.
    var syntaxEdges: [SyntaxEdge] = []
    /// The syntax cycles, each by its members.
    var syntaxCycles: [[SyntaxTypeIdentity]] = []
    /// The syntax side's import pairs.
    var syntaxPairs: [SyntaxModuleEdge] = []
    /// Each target's module values, by target.
    var moduleValues: [String: SyntaxModuleValues] = [:]
    /// M7's production types.
    var indexTypes: [IndexTypeRow] = []
    /// Every non-test referrer of a production type.
    var typeEdges: [TypeEdge] = []
    /// Each target's system modules.
    var systemModules: [IndexSystemModule] = []
    /// M7's module edges.
    var moduleEdges: [IndexModuleEdge] = []
    /// The scan's type records.
    var typeRecords: [TypeRecord] = []
    /// Each function record's enclosing type, by record key.
    var functionTypes: [String: FunctionType] = [:]
    /// The local type each USR is, when both sides name its function.
    var localTypes = LocalTypes()
}
