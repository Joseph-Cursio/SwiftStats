//
//  CoverageCarryBase+Records.swift
//  SwiftStatsCoreTests
//
//  The edits of records, types and coverage the coverage carry model and
//  its planted defects make (design §5.1): a record with some fields
//  changed and the rest kept, ranges moved, a type moved, coverage with
//  other records, and a snapshot given coverage as a scan attaches it.
//

@testable import SwiftStatsCore

extension CoverageCarryBase {
    /// The fields of a record a perturbation changes, over the record they
    /// came from.
    struct RecordFields {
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

    /// `report` with `records` for its records' coverage, the rest kept.
    static func coverage(_ report: CoverageReport, records: [CoverageRecord]) -> CoverageReport {
        CoverageReport(
            records: records,
            attachments: report.attachments,
            unmapped: report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )
    }

    /// `snapshot` with `coverage` attached as a scan attaches it, under the
    /// coverage status its report lists, with no warning added.
    static func withCoverage(_ coverage: CoverageReport, in snapshot: ScannedSnapshot) -> ScannedSnapshot {
        let status = snapshot.report.collectors.first { $0.name == CoverageAdapter.name }
            ?? CollectorStatus(name: CoverageAdapter.name, state: .ran, version: nil, reason: nil, options: [])
        let report = snapshot.report.with(coverage: coverage, status: status, warnings: [])
        return ScannedSnapshot(info: snapshot.info, report: report)
    }

    /// `record` starting on `line`, at the column it started on.
    static func starting(_ record: FunctionRecord, atLine line: Int) -> FunctionRecord {
        var fields = RecordFields(record)
        let start = SourcePosition(line: line, column: record.range.start.column)
        fields.range = SourceSpan(start: start, end: record.range.end)
        return fields.record
    }

    /// `record` ending on `line`, at the column it ended on.
    static func ending(_ record: FunctionRecord, atLine line: Int) -> FunctionRecord {
        var fields = RecordFields(record)
        let end = SourcePosition(line: line, column: record.range.end.column)
        fields.range = SourceSpan(start: record.range.start, end: end)
        return fields.record
    }
}
