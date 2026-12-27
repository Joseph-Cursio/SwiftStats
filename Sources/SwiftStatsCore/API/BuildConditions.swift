//
//  BuildConditions.swift
//  SwiftStatsCore
//
//  The `#if` conditions a declaration is compiled under (PRD §7.5). They
//  aren't evaluated, but two declarations whose conditions contradict each
//  other, as in an `#if` and its `#else`, are never compiled together.
//

import SwiftSyntax

/// The conditions of the `#if`s around a declaration.
struct BuildConditions {
    /// Each condition as written, by whether it has to hold.
    private var needed: [String: Set<Bool>] = [:]

    /// The conditions `node` is compiled under: that of each `#if` branch
    /// around it, and that none before it in the same `#if` holds.
    init(around node: Syntax) {
        var current = node.parent
        while let ancestor = current {
            if let clause = ancestor.as(IfConfigClauseSyntax.self) {
                need(clause.condition, toHold: true)
                let branches = clause.parent?.as(IfConfigClauseListSyntax.self)
                for earlier in branches?.prefix(while: { $0.id != clause.id }) ?? [] {
                    need(earlier.condition, toHold: false)
                }
            }
            current = ancestor.parent
        }
    }

    /// Whether nothing under these conditions is compiled together with
    /// what is under `other`: one has to hold here and not to hold there.
    func contradict(_ other: Self) -> Bool {
        needed.contains { condition, isHeld in
            other.needed[condition].map { $0.isDisjoint(with: isHeld) } ?? false
        }
    }

    /// Adds `condition`, what a `!` before it negates being the condition.
    private mutating func need(_ condition: ExprSyntax?, toHold isHeld: Bool) {
        guard let condition else {
            return
        }
        if let negated = condition.as(PrefixOperatorExprSyntax.self), negated.operator.text == "!" {
            need(negated.expression, toHold: isHeld == false)
        } else if let tuple = condition.as(TupleExprSyntax.self), tuple.elements.count == 1 {
            need(tuple.elements.first?.expression, toHold: isHeld)
        } else {
            needed[CanonicalText.render(condition), default: []].insert(isHeld)
        }
    }
}
