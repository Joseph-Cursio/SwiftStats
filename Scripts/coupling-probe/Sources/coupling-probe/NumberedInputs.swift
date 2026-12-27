//
//  NumberedInputs.swift
//  coupling-probe
//
//  How many inputs a closure is written with, by which it can or can't be
//  of a function type.
//

import SwiftSyntax

/// Finds the inputs that a closure uses by number, not in a closure in it but
/// for what that captures.
final class NumberedInputs: SyntaxVisitor {
    /// How many there must be.
    private var count = 0

    /// How many inputs `closure` names, or else uses by number (`$0`).
    static func count(of closure: ClosureExprSyntax) -> Int {
        switch closure.signature?.parameterClause {
        case .parameterClause(let clause):
            return clause.parameters.count

        case .simpleInput(let names):
            return names.count

        case nil:
            let numbers = NumberedInputs(viewMode: .sourceAccurate)
            numbers.walk(closure.statements)
            return numbers.count
        }
    }

    override func visit(_ closure: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        if let captured = closure.signature?.capture {
            walk(captured)
        }
        return .skipChildren
    }

    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if case .dollarIdentifier(let text) = token.tokenKind, let index = Int(text.dropFirst()) {
            count = max(count, index + 1)
        }
        return .skipChildren
    }

    deinit {
        // Nothing to release: the finder holds only a number.
    }
}
