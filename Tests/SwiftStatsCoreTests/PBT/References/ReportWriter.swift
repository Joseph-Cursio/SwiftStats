//
//  ReportWriter.swift
//  SwiftStatsCoreTests
//
//  A scan report holding given cross-check facts (M7b PBT round 2, design
//  §4.1), to read back or to give a checker. Written from the M7b design
//  (`Docs/m7b-design-v2.md`): §6.1's inputs, §6.8's list of where each is
//  stored, and §5.4's index block; and from the model types' doc comments.
//  It was written before its author read `CrossCheckFacts+Reading`, which
//  reads a report, but for one condition: that a run with no `edges:` rule
//  leaves `typeEdges` and `systemModules` out was put in after that, and after
//  the first run against the reader, by §5.4's "Presence".
//
//  Where each fact goes:
//  - the scan's own: the schema; the `index` run among `collectors`; each
//    target, a plugin by its `type`; each type record, `#if` or not by
//    whether it has a condition; and each function record's module, type
//    path, type file and `parentKey`, under its key;
//  - the syntax side: `syntaxCoupling`'s types, type edges, type cycles
//    and import pairs, and a target's module values in the module-scope
//    roll-up of its name (§8.3);
//  - the index side, when the run ran: `index.types`, `index.moduleEdges`,
//    and, exactly when the run's options hold an `edges:` rule,
//    `index.typeEdges` and `index.systemModules` (§5.4 "Presence").
//
//  The facts say which local type each USR is, and not the functions' USRs
//  that show it (§3.5), so whoever writes facts gives those beside them. A
//  record with none given has a made-up USR that no type's begins with.
//
//  What no fact gives is filled in: figures with 1 and texts with a fixed
//  name. The figures are not a scan's, and the cross-check is the one a scan
//  has before it computes its own.
//
//  Each list keeps the facts' order, where a scan sorts it; only the
//  records, from a dictionary, are sorted, by key. Facts a report has no
//  place for are lost: index rows beside a run that didn't run, and type
//  edges and system modules beside one with no `edges:` rule.
//

@testable import SwiftStatsCore

/// Writes cross-check facts into a scan report.
enum ReportWriter {
    /// A text of the facts the report has no value for.
    struct UnknownText: Error {
        /// The text.
        let text: String
    }

    /// What every figure no fact gives is.
    static let filler = 1
    /// Where a record no fact places is.
    static let anywhere = SourceSpan(
        start: SourcePosition(line: filler, column: filler),
        end: SourcePosition(line: filler, column: filler)
    )
    /// The condition of a type record under an `#if`.
    static let condition = "DEBUG"
    /// The file of a function record no fact places.
    static let recordFile = "Functions.swift"

    /// The report holding `facts`, its function records with the USRs that
    /// `usrs` give them; it throws when an edge's kind or target class isn't
    /// one of SwiftCodeMetrics' raw values.
    static func report(of facts: CrossCheckFacts, usrs: [IndexRecordUSR]) throws -> ScanReport {
        let records = facts.functionTypes.sorted { CodePointOrder.precedes([$0.key], [$1.key]) }.map(record)
        var report = ScanReport(
            schemaVersion: facts.schemaVersion,
            tool: ToolInfo(name: "swiftstats", version: "fixture"),
            metrics: metrics,
            package: "Written",
            configuration: ScanConfigurationSummary(excluded: [], excludedFiles: [], generated: []),
            targets: facts.targets.map(target),
            records: records,
            types: facts.typeRecords.map(typeRecord),
            files: [],
            rollups: rollups(of: facts),
            sitrep: sitrep,
            collectors: collectors(index: facts.indexRun),
            findings: [],
            tests: [],
            dependencies: DependencyReport(direct: [], lockfile: nil, resolved: nil),
            warnings: [],
            effects: nil,
            properties: nil,
            clones: nil,
            laws: laws,
            coverage: nil,
            mutation: nil
        )
        report.syntaxCoupling = try syntaxCoupling(of: facts)
        report.index = facts.indexRun?.state == .ran ? index(of: facts, records: records, usrs: usrs) : nil
        return report
    }

    /// The summary of `target`, a library when it is neither a test target
    /// nor a plugin.
    private static func target(_ target: CrossCheckFacts.Target) -> TargetSummary {
        let production = target.isPlugin ? "plugin" : "library"
        return TargetSummary(
            name: target.name,
            type: target.isTest ? "test" : production,
            isTest: target.isTest,
            path: "Sources/\(target.name)",
            files: []
        )
    }

    /// The type record `record` is, a struct when it isn't an extension.
    private static func typeRecord(_ record: CrossCheckFacts.TypeRecord) -> TypeRecord {
        TypeRecord(
            module: record.module,
            kind: record.isExtension ? .extensionDeclaration : .structType,
            name: record.name,
            file: record.file,
            range: record.range,
            strippedLines: filler,
            memberCount: filler,
            isLocal: record.isLocal,
            ifConfig: record.hasIfConfig ? condition : nil,
            conformances: []
        )
    }

    /// The function record of `key` in the type `type`.
    private static func record(key: String, type: CrossCheckFacts.FunctionType) -> FunctionRecord {
        var record = FunctionRecord(
            key: key,
            module: type.module,
            kind: .function,
            name: key,
            accessorKind: nil,
            file: type.typeFile ?? recordFile,
            range: anywhere,
            strippedLines: filler,
            bodyLines: filler,
            parameterCount: nil,
            isDocumented: false,
            isAsync: false,
            bodyHash: key,
            parentKey: type.parentKey,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
        record.typePath = type.typePath
        record.typeFile = type.typeFile
        return record
    }

    /// The collectors' runs, by name: `run`, the `index` collector's, when
    /// there is one, between its two T1 neighbours', which didn't run.
    private static func collectors(index run: CollectorStatus?) -> [CollectorStatus] {
        [skipped("build"), run, skipped("periphery")].compactMap(\.self)
    }

    /// The run of the collector `name`, skipped.
    private static func skipped(_ name: String) -> CollectorStatus {
        CollectorStatus(name: name, state: .skipped, version: nil, reason: "not requested", options: [])
    }

    /// The roll-ups: a module-scope one for each target, and for any other
    /// module with values, holding the module's values; then the project's
    /// parts, whose module values are always null (§8.3).
    private static func rollups(of facts: CrossCheckFacts) -> [Rollup] {
        let names = facts.targets.map(\.name)
        let others = facts.moduleValues.keys.filter { names.contains($0) == false }
        let modules = (names + others.sorted { CodePointOrder.precedes([$0], [$1]) }).map { name in
            rollup(.module, name, coupling: facts.moduleValues[name].map(CouplingRollup.init(module:)))
        }
        return modules + ["production", "tests"].map { rollup(.project, $0, coupling: CouplingRollup(module: nil)) }
    }
}
