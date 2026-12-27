//
//  ClosureUse.swift
//  SwiftStatsCore
//
//  What an initialiser can do with a closure passed for a parameter (PRD
//  §7.8, issue 65).
//

/// What can become of a closure given for a parameter.
enum ClosureUse {
    /// It can only be called: the parameter's type is a function's, and not
    /// `@escaping`.
    case called
    /// It can be kept.
    case kept
}
