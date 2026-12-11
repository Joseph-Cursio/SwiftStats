//
//  ModuleOutput.swift
//  coupling-probe
//
//  One target's results: its files as describe lists them and in the
//  probe's order, and SwiftCodeMetrics' module analysis, with each function
//  record given its file.
//

import SwiftCodeMetrics

/// A target and its module analysis.
struct ModuleOutput: Encodable {
    /// The target's name.
    let target: String
    /// The module name SwiftCodeMetrics was given.
    let module: String
    /// Whether `module` came from the probe's fallback, not describe.
    let computedModuleName: Bool
    /// describe's `type`.
    let targetType: String
    /// Whether the target is a test target.
    let isTest: Bool
    /// describe's `sources`, as listed.
    let describedSources: [String]
    /// The Swift files, in the order they were analysed.
    let files: [FileOutput]
    /// The module pass's records, each with its file.
    let functions: [FunctionOutput]
    /// The types, as SwiftCodeMetrics returns them.
    let types: [TypeResult]
    /// The type edges.
    let typeEdges: [TypeCoupling]
    /// The type cycles.
    let typeCycles: [[TypeKey]]
    /// The unresolved extensions.
    let unresolvedExtensions: [ExtensionFact]
    /// The imports.
    let imports: [ImportFact]
    /// The library and definition versions the module pass recorded.
    let version: MetricsVersion
}
