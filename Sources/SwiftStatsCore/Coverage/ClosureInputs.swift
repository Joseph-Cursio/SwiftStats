//
//  ClosureInputs.swift
//  SwiftStatsCore
//
//  How many inputs a closure or a function type has, by which a closure can
//  or can't be of that type (issue 146): `{ $0.name = "x" }` is no
//  `() -> Void`.
//

import SwiftSyntax

/// The number of inputs of a closure or a function type.
struct ClosureInputs {
    /// How many there are.
    private let count: Int

    /// Those of `closure`: the parameters it names, else up to the last that
    /// it uses as `$0`, `$1` and so on, not in a closure in it but for what
    /// that captures (`[x = $0]`).
    init(of closure: ClosureExprSyntax) {
        switch closure.signature?.parameterClause {
        case .parameterClause(let clause):
            count = clause.parameters.count

        case .simpleInput(let names):
            count = names.count

        case nil:
            count = closure.statements.tokens(viewMode: .sourceAccurate).reduce(0) { most, token in
                guard case .dollarIdentifier(let name) = token.tokenKind, let index = Int(name.dropFirst()),
                      Self.closure(around: token) == closure.id else {
                    return most
                }
                return max(most, index + 1)
            }
        }
    }

    /// Those of `type`.
    init(of type: FunctionTypeSyntax) {
        count = type.parameters.count
    }

    /// The innermost closure whose statements hold `token`: what is in a
    /// closure's capture list is the code's around it.
    private static func closure(around token: TokenSyntax) -> SyntaxIdentifier? {
        var child = Syntax(token)
        while let node = child.parent {
            if node.is(ClosureExprSyntax.self), child.is(ClosureSignatureSyntax.self) == false {
                return node.id
            }
            child = node
        }
        return nil
    }

    /// Whether a closure with these inputs can be of a function type with
    /// those of `type`: one with several can take a tuple apart.
    func fit(_ type: Self) -> Bool {
        count == type.count || (type.count == 1 && count > 1)
    }
}
