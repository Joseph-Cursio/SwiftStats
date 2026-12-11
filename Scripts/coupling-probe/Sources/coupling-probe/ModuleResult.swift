//
//  ModuleResult.swift
//  coupling-probe
//
//  What `ModuleProbe` gives back for one target.
//

import SwiftCodeMetrics

/// One target's output, its analysis for the package pass, and its failed self-checks.
struct ModuleResult {
    /// The JSON for the target.
    let output: ModuleOutput
    /// SwiftCodeMetrics' module analysis, for `analyzePackage`.
    let analysis: ModuleAnalysis
    /// Self-checks that failed.
    let checks: [String]
}
