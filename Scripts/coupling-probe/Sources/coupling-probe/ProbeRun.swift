//
//  ProbeRun.swift
//  coupling-probe
//
//  Describes the package, reads the table, analyses each target with
//  `ModuleProbe`, then runs the package pass over every module analysis.
//

import Foundation
import SwiftCodeMetrics

/// One run of the probe.
struct ProbeRun {
    /// The command line.
    let options: ProbeOptions

    /// The probe's output.
    func output() throws -> ProbeOutput {
        let root = URL(fileURLWithPath: options.root)
        let described = try PackageDescriber.describe(root: root)
        let (table, tableFile) = try PlatformTableReader.read(path: options.tablePath)
        var metricsOptions = MetricsOptions()
        metricsOptions.complexity.swiftLintIgnoresCaseStatements = options.ignoresCaseStatements
        let targets = described.targets
            .compactMap(ProbeTarget.init)
            .sorted { NFCOrder.scalarsPrecede($0.name, $1.name) }
        var modules: [ModuleOutput] = []
        var analyses: [ModuleAnalysis] = []
        var checks: [String] = []
        for target in targets {
            let probe = ModuleProbe(target: target, root: root, options: metricsOptions, table: table)
            let result = probe.run()
            modules.append(result.output)
            analyses.append(result.analysis)
            checks += result.checks
        }
        return ProbeOutput(
            package: described.name,
            root: options.root,
            version: SwiftCodeMetrics.version,
            options: metricsOptions,
            platformTable: table.sdkVersion,
            platformTableFile: tableFile,
            modules: modules,
            packageAnalysis: SwiftCodeMetrics.analyzePackage(analyses),
            checks: checks
        )
    }
}
