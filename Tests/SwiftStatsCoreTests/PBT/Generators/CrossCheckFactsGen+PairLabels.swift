//
//  CrossCheckFactsGen+PairLabels.swift
//  SwiftStatsCoreTests
//
//  The labels of the syntax pairs `CrossCheckFactsGen` draws that the
//  comparison leaves out (M7b, design §6.2.1): a target importing itself,
//  and an import of each module SwiftCodeMetrics' `ceAll` leaves out. The
//  block counts the two apart, in `excluded`, so each implicit module has a
//  label of its own. A label counts only a stored syntax pair.
//
//  The index's pair to such a module is compared, and is drawn, since its
//  module edges share `pairTargets` with the syntax pairs. It is synthetic,
//  as is every index edge here to a module of the toolchain (`Foundation`,
//  `Darwin`, `Glibc` and `SwiftShims` too). A scan has module edges only to
//  the package's targets and its dependencies: it lists the system modules
//  apart (design §5.4), and an import of `_Concurrency` or
//  `_StringProcessing` in neither list. So an index-only pair, a pair both
//  sides hold, or a module value that rests on such an edge is one no scan
//  gives.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of a pair left out, of either kind.
    static let excludedPair = "an excluded pair"
    /// The label of a pair whose two ends are one target.
    static let selfPair = "an excluded self pair"

    /// The label of a pair to `module`, an implicit one.
    static func implicitPair(_ module: String) -> String {
        "an excluded pair to `\(module)`"
    }

    /// The labels of the pairs of `facts` that aren't compared.
    static func excludedLabels(of facts: CrossCheckReference.Facts) -> Set<String> {
        let found = Set(facts.syntaxPairs.compactMap { pair in
            if pair.sourceModule == pair.targetModule {
                return selfPair
            }
            let isImplicit = CrossCheckReferenceRun.implicitModules.contains(pair.targetModule)
            return isImplicit ? implicitPair(pair.targetModule) : nil
        })
        return found.isEmpty ? [] : found.union([excludedPair])
    }
}
