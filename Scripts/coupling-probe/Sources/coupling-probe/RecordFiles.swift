//
//  RecordFiles.swift
//  coupling-probe
//
//  The probe's own per-file loop: `functionMetrics(of: SourceFileInput)`
//  gives each file's records, so the module pass's records, which it emits
//  file by file in input order, are given their files by counting. Every
//  module record is checked against its per-file twin: same key, kind,
//  name, span and scores (coupling aside, which only the module pass fills).
//

import SwiftCodeMetrics

/// Each module record's file, and the self-checks that failed.
struct RecordFiles {
    /// The file of each module record, by index; "" past the per-file count.
    let files: [String]
    /// The number of records the loop counted per file.
    let counts: [String: Int]
    /// Self-checks that failed.
    let checks: [String]

    /// Counts `inputs`' records and checks them against `analysis.functions`.
    init(target: String, module: String, inputs: [SourceFileInput], analysis: ModuleAnalysis, options: MetricsOptions) {
        var fileOfRecord: [String] = []
        var twins: [FunctionRecord] = []
        var perFile: [String: Int] = [:]
        for input in inputs {
            let records = SwiftCodeMetrics.functionMetrics(of: input, module: module, options: options).functions
            perFile[input.path] = records.count
            twins += records
            fileOfRecord += Array(repeating: input.path, count: records.count)
        }
        var failures: [String] = []
        if twins.count != analysis.functions.count {
            failures.append("\(target): the per-file loop counts \(twins.count) records, "
                + "the module pass \(analysis.functions.count)")
        }
        for (record, twin) in zip(analysis.functions, twins) where Self.isTwin(record, twin) == false {
            failures.append("\(target): module record \(record.id) (\(record.key)) differs from "
                + "its per-file twin (\(twin.key))")
        }
        files = analysis.functions.indices.map { $0 < fileOfRecord.count ? fileOfRecord[$0] : "" }
        counts = perFile
        checks = failures
    }

    /// Whether `record` and `twin` are the same record.
    private static func isTwin(_ record: FunctionRecord, _ twin: FunctionRecord) -> Bool {
        record.key == twin.key && record.kind == twin.kind && record.name == twin.name
            && record.range == twin.range && record.lines == twin.lines && record.complexity == twin.complexity
    }
}
