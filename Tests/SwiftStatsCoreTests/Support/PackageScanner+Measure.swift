//
//  PackageScanner+Measure.swift
//  SwiftStatsCoreTests
//
//  `PackageScanner.measure` as the tests that measure targets directly
//  call it, from before it took the package's module names and a platform
//  table source (M7b, design §1.1): the module names are those of the
//  targets measured, each with the C99 name SwiftPM's rule gives it, and
//  the table is found as a scan finds it by default. A scan takes each
//  C99 name from the package description instead; the two agree because
//  SwiftPM describes the name its rule gives, and step 1 uses the names
//  only for their clash warnings. Once SwiftCodeMetrics is given the names
//  (M7b step 2b), a call here measuring a target described with another
//  C99 name would differ from a scan, so such a test measures through the
//  described package, as `IndexFixtureScan` does.
//

import Foundation
@testable import SwiftStatsCore

extension PackageScanner {
    /// SwiftStats' own measurements of `targets`' files, with their module
    /// names and the located platform table.
    static func measure(
        _ targets: [TargetSummary],
        root: URL,
        configuration: SwiftStatsConfiguration
    ) -> ScanMeasurements {
        let described = targets.map { target in
            DescribedTarget(name: target.name, type: target.type, moduleType: "", path: target.path, sources: [])
        }
        return measure(
            targets,
            root: root,
            configuration: configuration,
            moduleNames: ModuleNames(targets: described),
            platformTable: .located
        )
    }
}
