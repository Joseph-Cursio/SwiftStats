//
//  CoverageProfiles.swift
//  SwiftStatsCore
//
//  What a coverage run that ran leaves for the mapping (M5): the export of
//  every test bundle over all the run's profiles, the bundles, how the
//  tests went and which of them failed, which functions each test target's
//  own processes ran, and which the programs they started did.
//

import Foundation

/// A finished coverage run's data, before it is mapped to records.
struct CoverageProfiles: Sendable {
    /// What `llvm-profdata` writes between a source path and a name.
    static let pathSeparators = [":", ";"]

    /// `llvm-cov export` of every bundle over the merged profiles, as JSON:
    /// `<build>/swiftstats-export.json`.
    let export: URL
    /// The test bundles, each a test target, sorted.
    let bundles: [String]
    /// `swift test`'s exit status: 0 when the tests passed.
    let testStatus: Int32
    /// The tests that failed, as far as they are known by name.
    var failedTests: FailedTests = .unknown
    /// Whether some bundle's framework wrote more than one profile (an exit
    /// test's child), so a crash after it may have gone unseen.
    let hasExtraProfiles: Bool
    /// By test target, the entry count of each function its own processes
    /// ran, by the name `ProfileShow` gives it; a function missing ran 0
    /// times.
    let counts: [String: [String: Int64]]
    /// Whether a program the tests started, or a dynamic library they
    /// loaded, wrote profiles of its own, which aren't counted.
    var hasProgramProfiles = false
    /// The entry count of each function those ran, by the name
    /// `ProfileShow` gives it; the largest when several did.
    var programCounts: [String: Int64] = [:]
    /// The index the build wrote, or why it wasn't read.
    var index: CoverageIndex = .unread("the run read none")

    /// How often `function` was entered by `counted`, entry counts by the
    /// names `ProfileShow` gives. A name that isn't a Swift mangled one,
    /// such as a program's `async_Main`, can be in several files, and the
    /// profile then gives it with its source path in front: that count is
    /// `function`'s when there is one, else the plain name's is.
    static func count(of function: CoverageExportFunction, in counted: [String: Int64]) -> Int64 {
        let located = function.filenames.first.flatMap { path in
            pathSeparators.compactMap { counted[path + $0 + function.name] }.max()
        }
        return located ?? counted[function.name] ?? 0
    }

    /// How often `bundle`'s own processes entered `function`.
    func count(of function: CoverageExportFunction, in bundle: String) -> Int64 {
        Self.count(of: function, in: counts[bundle] ?? [:])
    }
}
