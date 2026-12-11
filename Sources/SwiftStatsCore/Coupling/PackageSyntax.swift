//
//  PackageSyntax.swift
//  SwiftStatsCore
//
//  The syntax walk's result (M7b, design §1.3): each target's module
//  analysis, in walk order, the package pass over all of them, and the
//  walk's warnings. A target's reduction reads its target alone, as a
//  one-target walk with an empty package pass.
//

import SwiftCodeMetrics

/// Every target's SwiftCodeMetrics analysis, and the package pass.
struct PackageSyntax: Sendable {
    /// The package pass over no module.
    private static let noPackagePass = SwiftCodeMetrics.analyzePackage([])

    /// One per target, by target name in code point order.
    let modules: [ModuleSyntax]
    /// SwiftCodeMetrics' package pass over every target's imports.
    let package: PackageAnalysis
    /// A warning for each target whose module pass reordered its records.
    let warnings: [ScanWarning]

    /// The walk of `module` alone, with the package pass over no module
    /// and no warnings.
    static func single(_ module: ModuleSyntax) -> Self {
        Self(modules: [module], package: noPackagePass, warnings: [])
    }
}
