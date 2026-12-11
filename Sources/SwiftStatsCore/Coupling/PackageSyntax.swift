//
//  PackageSyntax.swift
//  SwiftStatsCore
//
//  The syntax walk's result (M7b, design §1.3): each target's module
//  analysis, in walk order, the package pass over all of them, and the
//  walk's warnings.
//

import SwiftCodeMetrics

/// Every target's SwiftCodeMetrics analysis, and the package pass.
struct PackageSyntax: Sendable {
    /// One per target, by target name in code point order.
    let modules: [ModuleSyntax]
    /// SwiftCodeMetrics' package pass over every target's imports.
    let package: PackageAnalysis
    /// A warning for each target whose module pass reordered its records.
    let warnings: [ScanWarning]
}
