//
//  SignalComputation.swift
//  SwiftStatsCore
//
//  A computed signal before ranking: how many candidates its pool held,
//  what it scored, and the rule a report prints.
//

/// A signal's pool and scores.
struct SignalComputation: Hashable, Sendable {
    /// The reason of a signal about what tests do, in a package without any.
    static let noTests = "the scan found no tests in the package"

    /// How membership is decided, as a report states it.
    let rule: String
    /// The size of the signal's pool.
    let candidates: Int
    /// The candidates it lists, in no order.
    let scored: [SignalScore]
    /// Why the list could only be empty; nil when it could hold something,
    /// or when the package has nothing of the kind.
    var unjudged: String?
}
