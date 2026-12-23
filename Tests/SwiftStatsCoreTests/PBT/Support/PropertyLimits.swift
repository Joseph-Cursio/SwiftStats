//
//  PropertyLimits.swift
//  SwiftStatsCoreTests
//
//  How much work a property check may do (`WorkClock`), which
//  `PBTBudget.limits` sets for this process.
//

/// How much work a check may do.
struct PropertyLimits {
    /// The work after which no further input is drawn.
    let drawing: Duration
    /// The work after which no smaller input is tried.
    let shrinking: Duration
}
