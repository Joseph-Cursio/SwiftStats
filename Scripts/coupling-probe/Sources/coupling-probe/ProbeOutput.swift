//
//  ProbeOutput.swift
//  coupling-probe
//
//  The probe's JSON document.
//

import SwiftCodeMetrics

/// Everything the probe prints.
struct ProbeOutput: Encodable {
    /// describe's package name.
    let package: String
    /// The package root as given.
    let root: String
    /// The library's own versions.
    let version: MetricsVersion
    /// The options every pass was given.
    let options: MetricsOptions
    /// The platform table's `sdkVersion`.
    let platformTable: String
    /// The file the table was decoded from.
    let platformTableFile: String
    /// Every target with Swift sources, by name in Unicode scalar order.
    let modules: [ModuleOutput]
    /// The package pass over every module.
    let packageAnalysis: PackageAnalysis
    /// Self-checks that failed: an empty list when the probe's own loop
    /// and SwiftCodeMetrics' module pass agree on every record.
    let checks: [String]
}
