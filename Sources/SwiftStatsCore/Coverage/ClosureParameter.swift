//
//  ClosureParameter.swift
//  SwiftStatsCore
//
//  A parameter as matching a call's arguments needs it (`ClosureArgument`).
//

/// A parameter of an initialiser, to a call that gives it a closure.
struct ClosureParameter {
    /// Its label; nil for none.
    let label: String?
    /// Whether a call may leave it out: it has a default value, or takes
    /// any number of arguments.
    let isOptional: Bool
    /// Whether it takes any number of arguments (`...`).
    let isVariadic: Bool
    /// Its type; nil when it takes no closure, as far as can be seen.
    let closure: ClosureType?
}
