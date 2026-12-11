//
//  FanOutOutput.swift
//  coupling-probe
//
//  A record's `FanOut` without its call keys (34 MB on SwiftInferProperties,
//  and no stored value reads them). `byReceiver` keeps SwiftCodeMetrics'
//  raw receiver names as keys and omits zero counts, as the library does.
//

import SwiftCodeMetrics

/// The fan-out counts of one record.
struct FanOutOutput: Encodable {
    /// Distinct headline call keys.
    let fanOut: Int
    /// Distinct implicit-member call keys.
    let fanOutImplicitMember: Int
    /// Distinct chained call keys.
    let fanOutChained: Int
    /// Distinct callee base names among the headline keys.
    let distinctBaseNames: Int
    /// Freestanding macro expansions.
    let macroExpansionCount: Int
    /// Call keys by receiver kind, keyed by the kind's raw value.
    let byReceiver: [String: Int]

    /// The counts of `fanOut`.
    init(_ fanOut: FanOut) {
        self.fanOut = fanOut.fanOut
        fanOutImplicitMember = fanOut.fanOutImplicitMember
        fanOutChained = fanOut.fanOutChained
        distinctBaseNames = fanOut.distinctBaseNames
        macroExpansionCount = fanOut.macroExpansionCount
        var counts: [String: Int] = [:]
        for (receiver, count) in fanOut.byReceiver {
            counts[receiver.rawValue] = count
        }
        byReceiver = counts
    }
}
