//
//  SyntaxModuleOrder.swift
//  SwiftStatsCoreTests
//
//  A drafted package and an order to hand its targets and files to the
//  scan in (M7b, design §9.4, `walkIsOrderFree`): the keys come from one
//  drawn seed through SplitMix64's mixing step
//  (`CrossCheckFactsGen.keys(seed:)`), and `CouplingPackage.reordered(by:)`
//  sorts the targets, then each target's files, by them.
//

import Testing

/// A drafted package and a seed for the order its targets and files are
/// measured in.
struct SyntaxModuleOrder: Sendable, CustomTestStringConvertible {
    /// The package.
    let draft: SyntaxModuleDraft
    /// The seed of the order's keys.
    let seed: Int

    /// The order's keys.
    var keys: [Int] {
        CrossCheckFactsGen.keys(seed: seed)
    }

    /// The seed and the package's files, readable.
    var testDescription: String {
        "order seed \(seed)\n\(draft.testDescription)"
    }
}
