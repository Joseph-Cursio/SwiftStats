//
//  ClosureArgument.swift
//  SwiftStatsCore
//
//  A closure passed in a call, and which parameter Swift gives it (PRD
//  §7.8, issue 146). Arguments go to the parameters in order, each to the
//  next with its label, past those that may be left out. The first trailing
//  closure shows no label: it goes to the next parameter taking a closure,
//  but for one that may be left out before one that may not (SE-0286). The
//  Swift 5 language mode also looks from the last parameter back when no
//  other trailing closure follows, and takes that when both ways fit; which
//  mode a file has isn't looked at, so either may be meant.
//

import SwiftSyntax

/// A closure among the arguments of a call.
struct ClosureArgument {
    /// The labels of the arguments, nil for none, the first trailing
    /// closure's and those of any after it too.
    private let labels: [String?]
    /// Which of them is the first trailing closure; nil for none.
    private let trailing: Int?
    /// Which of them is the closure.
    private let index: Int
    /// The inputs of each that is a closure where it is written.
    private let inputs: [ClosureInputs?]

    /// The closure that the argument `argument` of `call` is: an element of
    /// its parentheses, its first trailing closure or a later one.
    init?(_ argument: Syntax, of call: FunctionCallExprSyntax) {
        let plain = Array(call.arguments)
        let later = Array(call.additionalTrailingClosures)
        let first = call.trailingClosure
        let arguments = plain.map(Syntax.init) + (first.map { [Syntax($0)] } ?? []) + later.map(Syntax.init)
        guard let found = arguments.firstIndex(where: { $0.id == argument.id }) else {
            return nil
        }
        index = found
        let closures = plain.map { $0.expression.as(ClosureExprSyntax.self) } + (first.map { [$0] } ?? [])
            + later.map(\.closure)
        inputs = closures.map { $0.map(ClosureInputs.init(of:)) }
        trailing = first == nil ? nil : plain.count
        labels = plain.map { Self.label($0.label) } + (first == nil ? [] : [nil]) + later.map { Self.label($0.label) }
    }

    /// The label `token` gives a parameter or an argument; nil for none.
    static func label(_ token: TokenSyntax?) -> String? {
        token.flatMap { $0.tokenKind == .wildcard ? nil : CallSignature.name(of: $0) }
    }

    /// What an initialiser with `parameters` can do with the closure, for
    /// each it can go to that is surely a function's; none when there is no
    /// such one, or the call can't be of that initialiser.
    func uses(for parameters: [ClosureParameter]) -> Set<ClosureUse> {
        let fromLast = parameters.indices.reversed().lazy
            .compactMap { trailing == labels.count - 1 ? place(among: parameters, trailingAt: $0) : nil }
            .first
        let places = [place(among: parameters, trailingAt: nil), fromLast]
        return Set(places.compactMap { $0.flatMap { parameters[$0].closure } }.filter(\.isFunction).map(\.use))
    }

    /// Which of `parameters`, by index, the closure goes to, when the first
    /// trailing closure goes to the one at `last`, or for nil to the next
    /// that can take it; nil when the call's arguments don't fit.
    private func place(among parameters: [ClosureParameter], trailingAt last: Int?) -> Int? {
        var place: Int?
        var next = 0
        for (position, parameter) in parameters.enumerated() {
            let takes = next < labels.count ? parameter.closure?.takes(inputs[next]) : nil
            var isTaken = if next == trailing {
                takes == true && last.map { $0 == position } ?? takesTrailing(at: position, of: parameters)
            } else {
                next < labels.count && labels[next] == parameter.label
            }
            guard isTaken ? takes != false : parameter.isOptional else {
                return nil
            }
            guard isTaken else {
                continue
            }
            repeat {
                place = next == index ? position : place
                next += 1
                // After its own arguments it takes the first trailing closure.
                isTaken = next != trailing || (last.map { $0 == position } != false && parameter.closure != nil)
            } while parameter.isVariadic && isTaken && next < labels.count && labels[next] == nil
        }
        return next == labels.count ? place : nil
    }

    /// Whether the first trailing closure goes to that of `parameters` at
    /// `position` when it can: not when that may be left out and one after
    /// it, up to the one for the next trailing closure, may not. Nor when one
    /// of those is surely a function's and this one isn't: most types of
    /// which nothing is known are no function's.
    private func takesTrailing(at position: Int, of parameters: [ClosureParameter]) -> Bool {
        let later = labels.dropFirst((trailing ?? 0) + 1)
        let isFunction = parameters[position].closure?.isFunction == true
        let isLeftOut = parameters[(position + 1)...]
            .prefix { later.isEmpty || $0.label != later.first }
            .contains { $0.isOptional == false || (isFunction == false && $0.closure?.isFunction == true) }
        return parameters[position].isOptional == false || isLeftOut == false
    }
}
