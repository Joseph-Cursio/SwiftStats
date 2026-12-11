//
//  CarryRecords.swift
//  SwiftStatsCoreTests
//
//  The edits of a rescan's records, types and report the carry models
//  share (design §5.1): a record with some fields changed and the rest
//  kept, ranges moved, a record's first or last line moved, a type moved,
//  and a report with its records, types and files replaced and everything
//  else kept. Each carry's base applies its catalogue's perturbations with
//  them, in its own `+Apply` file (`CoverageCarryBase+Apply.swift` for the
//  coverage carry).
//

@testable import SwiftStatsCore

/// The record, type and report edits of the carry models.
enum CarryRecords {
    /// The fields of a record a perturbation changes, over the record they
    /// came from.
    struct Fields {
        /// The record the other fields come from.
        let original: FunctionRecord
        /// Its key.
        var key: String
        /// Its name.
        var name: String
        /// Its file.
        var file: String
        /// Its range.
        var range: SourceSpan
        /// Its role.
        var role: CodeRole
        /// Its body hash.
        var bodyHash: String
        /// Its body lines.
        var bodyLines: Int
        /// Its stripped lines.
        var strippedLines: Int

        /// The record with these fields, the rest as in `original`.
        var record: FunctionRecord {
            var rebuilt = FunctionRecord(
                key: key,
                module: original.module,
                kind: original.kind,
                name: name,
                accessorKind: original.accessorKind,
                file: file,
                range: range,
                strippedLines: strippedLines,
                bodyLines: bodyLines,
                parameterCount: original.parameterCount,
                isDocumented: original.isDocumented,
                isAsync: original.isAsync,
                bodyHash: bodyHash,
                parentKey: original.parentKey,
                ifConfig: original.ifConfig,
                role: role,
                access: original.access
            )
            rebuilt.complexity = original.complexity
            rebuilt.coupling = original.coupling
            rebuilt.typePath = original.typePath
            rebuilt.typeFile = original.typeFile
            rebuilt.effect = original.effect
            return rebuilt
        }

        /// The fields of `record`.
        init(_ record: FunctionRecord) {
            original = record
            key = record.key
            name = record.name
            file = record.file
            range = record.range
            role = record.role
            bodyHash = record.bodyHash
            bodyLines = record.bodyLines
            strippedLines = record.strippedLines
        }
    }

    /// `range` moved `lines` down and `columns` right.
    static func shifted(_ range: SourceSpan, lines: Int, columns: Int) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: range.start.line + lines, column: range.start.column + columns),
            end: SourcePosition(line: range.end.line + lines, column: range.end.column + columns)
        )
    }

    /// `type` moved a line down.
    static func moved(_ type: TypeRecord) -> TypeRecord {
        TypeRecord(
            module: type.module,
            kind: type.kind,
            name: type.name,
            file: type.file,
            range: shifted(type.range, lines: 1, columns: 0),
            strippedLines: type.strippedLines,
            memberCount: type.memberCount,
            isLocal: type.isLocal,
            ifConfig: type.ifConfig,
            conformances: type.conformances
        )
    }

    /// `record` starting on `line`, at the column it started on.
    static func starting(_ record: FunctionRecord, atLine line: Int) -> FunctionRecord {
        var fields = Fields(record)
        let start = SourcePosition(line: line, column: record.range.start.column)
        fields.range = SourceSpan(start: start, end: record.range.end)
        return fields.record
    }

    /// `record` ending on `line`, at the column it ended on.
    static func ending(_ record: FunctionRecord, atLine line: Int) -> FunctionRecord {
        var fields = Fields(record)
        let end = SourcePosition(line: line, column: record.range.end.column)
        fields.range = SourceSpan(start: record.range.start, end: end)
        return fields.record
    }

    /// `old` with `records`, `types` and `files` for its own, everything
    /// else kept.
    static func report(
        _ old: ScanReport,
        records: [FunctionRecord],
        types: [TypeRecord],
        files: [FileRecord]
    ) -> ScanReport {
        var report = ScanReport(
            schemaVersion: old.schemaVersion,
            tool: old.tool,
            metrics: old.metrics,
            package: old.package,
            configuration: old.configuration,
            targets: old.targets,
            records: records,
            types: types,
            files: files,
            rollups: old.rollups,
            sitrep: old.sitrep,
            collectors: old.collectors,
            findings: old.findings,
            tests: old.tests,
            dependencies: old.dependencies,
            warnings: old.warnings,
            effects: old.effects,
            properties: old.properties,
            clones: old.clones,
            laws: old.laws,
            coverage: old.coverage,
            mutation: old.mutation
        )
        report.build = old.build
        report.index = old.index
        report.deadCode = old.deadCode
        report.history = old.history
        report.syntaxCoupling = old.syntaxCoupling
        return report
    }
}
