//
//  ModuleSyntax.swift
//  SwiftStatsCore
//
//  What the syntax walk gives of one target (M7b, design §1.3): its names,
//  its files in walk order with the records each file's pass gave, and
//  SwiftCodeMetrics' module analysis, whole when the walk hands it to the
//  scan's reduction (`SyntaxReduction`) and in the tests' walk, slimmed to
//  what the package pass reads once a scan's walk has reduced it. The
//  file passes themselves, with their raw references, are released
//  before the next target is walked. The module pass emits its
//  records file by file in input order (`ModulePass.swift:22-46`), so its
//  records are given their files by counting; when that order doesn't
//  hold, the module's records are the file passes' own, which carry
//  complexity and no coupling.
//

import SwiftCodeMetrics

/// One target's SwiftCodeMetrics analysis, as the walk keeps it.
struct ModuleSyntax: Sendable {
    /// One of the target's files, in walk order, with the positions of its
    /// records in `analysis.functions`.
    struct File: Hashable, Sendable {
        /// The file's path, relative to the package root.
        let path: String
        /// The positions of the file's records in `analysis.functions`.
        let records: Range<Int>
    }

    /// The target's name.
    let module: String
    /// The target's C99 module name, which SwiftCodeMetrics was given.
    let c99: String
    /// Whether the target holds tests.
    let isTest: Bool
    /// The target's files, in walk order.
    let files: [File]
    /// Whether the module pass gave the records in the file passes' order,
    /// so its records, and their coupling, can be given their files; when
    /// not, `analysis.functions` holds the file passes' records.
    let hasCoupling: Bool
    /// SwiftCodeMetrics' module analysis of the target, names as
    /// SwiftCodeMetrics returns them (C99 names for package modules):
    /// whole, or, once a scan's walk has reduced it, with no functions,
    /// types, edges, cycles or unresolved extensions, so `files` then
    /// counts records it no longer holds.
    let analysis: ModuleAnalysis

    /// This target with `analysis` in place of its own.
    func with(analysis: ModuleAnalysis) -> Self {
        Self(module: module, c99: c99, isTest: isTest, files: files, hasCoupling: hasCoupling, analysis: analysis)
    }
}
