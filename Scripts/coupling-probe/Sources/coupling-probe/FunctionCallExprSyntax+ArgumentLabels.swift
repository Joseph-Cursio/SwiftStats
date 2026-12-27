//
//  FunctionCallExprSyntax+ArgumentLabels.swift
//  coupling-probe
//
//  The labels a call is written with, and the inputs of the closures it is
//  given, each as one text.
//

import SwiftSyntax

extension FunctionCallExprSyntax {
    /// Each argument's label with a `:` after it, in order: `_` for an
    /// argument with none, and nothing for a first trailing closure.
    var argumentLabels: String {
        let given = arguments.map { $0.label?.plainName ?? "_" }
        let first = trailingClosure == nil ? [] : [""]
        return (given + first + additionalTrailingClosures.map(\.label.plainName)).map { $0 + ":" }.joined()
    }

    /// How many inputs each argument is written with, in order, with a `:`
    /// after it: nothing for one that isn't a closure.
    var argumentInputs: String {
        let given = arguments.map { $0.expression.as(ClosureExprSyntax.self) }
        let first = trailingClosure.map { [$0] } ?? []
        return (given + first + additionalTrailingClosures.map(\.closure))
            .map { ($0.map { String(NumberedInputs.count(of: $0)) } ?? "") + ":" }
            .joined()
    }
}
