//
//  ExpressionSpans.swift
//  coupling-probe
//
//  The spans of expressions: the force marks, the sides of `?:`, what a
//  `?.` skips, what a `try` or `await` covers, and what is called or read
//  there. The parser leaves operators unfolded, in a flat sequence, so the
//  reach of `?:`, `=`, `try` and `await` to its end is worked out here.
//

import SwiftSyntax

/// Lists the spans one node of an expression makes.
struct ExpressionSpans {
    /// The operators that end in `=` and assign nothing.
    private static let comparisons: Set<String> = ["==", "!=", "<=", ">=", "===", "!==", "~="]

    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .forceUnwrapExpr(let unwrap):
            [mark("forceUnwrap", unwrap.exclamationMark, of: node)]

        case .asExpr(let cast):
            mark("forceCast", cast.questionOrExclamationMark, of: node)

        case .unresolvedAsExpr(let cast):
            mark("forceCast", cast.questionOrExclamationMark, of: node)

        case .tryExpr(let attempt):
            mark("forceTry", attempt.questionOrExclamationMark, of: node)
                + [covered(.attempt, by: node).named(attempt.questionOrExclamationMark?.text ?? "")]

        case .sequenceExpr(let sequence):
            ternaries(in: sequence)

        case .optionalChainingExpr:
            skipped(after: node)

        case .functionCallExpr, .subscriptCallExpr, .macroExpansionExpr:
            [places.span(.call, node)]

        case .memberAccessExpr(let access):
            access.base == nil ? [] : [read(node, name: access.declName, isMember: true)]

        case .declReferenceExpr(let reference):
            node.keyPathInParent == \MemberAccessExprSyntax.declName
                ? [] : [read(node, name: reference, isMember: false)]

        default:
            node.is(AwaitExprSyntax.self) ? [covered(.awaited, by: node)] : operation(node)
        }
    }

    /// The span of `node` when it is an operator, or one with its operand.
    private func operation(_ node: Syntax) -> [Span] {
        let token = node.as(BinaryOperatorExprSyntax.self)?.operator
            ?? node.as(PrefixOperatorExprSyntax.self)?.operator ?? node.as(PostfixOperatorExprSyntax.self)?.operator
        return token.map { [places.span(.operation, node).named($0.text)] } ?? []
    }

    /// The span of a force mark of the expression `node`.
    private func mark(_ rule: String, _ token: TokenSyntax, of node: Syntax) -> Span {
        places.span(.mark, token).named(rule).with(places.start(of: node))
    }

    /// The same when `token` is a `!`; it can be a `?` or missing.
    private func mark(_ rule: String, _ token: TokenSyntax?, of node: Syntax) -> [Span] {
        guard let token, token.tokenKind == .exclamationMark else {
            return []
        }
        return [mark(rule, token, of: node)]
    }

    /// What a `try` or `await` covers: when it is in a sequence, everything
    /// to its right.
    private func covered(_ kind: SpanKind, by node: Syntax) -> Span {
        let whole = withEffects(node)
        let last = sequence(holding: whole).map { Syntax($0) } ?? whole
        return places.span(
            kind,
            from: node.positionAfterSkippingLeadingTrivia,
            to: last.endPositionBeforeTrailingTrivia
        )
    }

    /// `node` with each `try` and `await` right before it.
    private func withEffects(_ node: Syntax) -> Syntax {
        var whole = node
        while let parent = whole.parent, parent.is(TryExprSyntax.self) || parent.is(AwaitExprSyntax.self) {
            whole = parent
        }
        return whole
    }

    /// The sequence `node` is an element of.
    private func sequence(holding node: Syntax) -> SequenceExprSyntax? {
        node.parent?.as(ExprListSyntax.self)?.parent?.as(SequenceExprSyntax.self)
    }

    /// The two sides of each `?:` of a sequence; the second reaches its end.
    private func ternaries(in sequence: SequenceExprSyntax) -> [Span] {
        let elements = Array(sequence.elements)
        return zip(elements, elements.dropFirst()).flatMap { element, next -> [Span] in
            guard let ternary = element.as(UnresolvedTernaryExprSyntax.self) else {
                return []
            }
            let first = ternary.thenExpression
            let second = places.span(
                .ternaryElse,
                from: next.positionAfterSkippingLeadingTrivia,
                to: sequence.endPositionBeforeTrailingTrivia
            )
            return [places.span(.ternaryThen, first), second.with(places.start(of: first))]
        }
    }

    /// What the `?` of `node` skips on nil: the rest of its chain, and the
    /// value when the chain is assigned to.
    private func skipped(after node: Syntax) -> [Span] {
        var chain = node
        while let parent = chain.parent, isChainStep(chain) {
            chain = parent
        }
        var found: [Span] = []
        let start = node.endPositionBeforeTrailingTrivia
        if start < chain.endPositionBeforeTrailingTrivia {
            found.append(places.span(.skipped, from: start, to: chain.endPositionBeforeTrailingTrivia))
        }
        chain = withEffects(chain)
        guard let sequence = sequence(holding: chain) else {
            return found
        }
        let elements = Array(sequence.elements)
        guard let index = elements.firstIndex(where: { $0.id == chain.id }),
              let assignment = elements.dropFirst(index + 1).first, isAssignment(assignment) else {
            return found
        }
        let value = places.span(
            .skipped,
            from: assignment.endPositionBeforeTrailingTrivia,
            to: sequence.endPositionBeforeTrailingTrivia
        )
        return found + [value]
    }

    /// Whether `node` is what its parent goes on from (`a` in `a.b`, `a()`,
    /// `a[0]`, `a!` and `a?`).
    private func isChainStep(_ node: Syntax) -> Bool {
        let steps: [AnyKeyPath] = [
            \MemberAccessExprSyntax.base,
            \FunctionCallExprSyntax.calledExpression,
            \SubscriptCallExprSyntax.calledExpression,
            \ForceUnwrapExprSyntax.expression,
            \OptionalChainingExprSyntax.expression,
            \PostfixOperatorExprSyntax.expression,
            \GenericSpecializationExprSyntax.expression,
            \PostfixIfConfigExprSyntax.base
        ]
        return node.keyPathInParent.map(steps.contains) ?? false
    }

    /// A name or member, read or, when it is the function of a call, called.
    private func read(_ node: Syntax, name: DeclReferenceExprSyntax, isMember: Bool) -> Span {
        let word = name.baseName.plainName
        guard let call = call(of: node) else {
            return places.span(isMember ? .member : .name, node).named(word)
        }
        let base = node.as(MemberAccessExprSyntax.self)?.base?.as(DeclReferenceExprSyntax.self)
        return places
            .span(.called, node)
            .named(word)
            .labelled(base?.baseName.plainName)
            .flagged(isMember)
            .given(call.argumentLabels)
            .with(places.span(.call, call).end)
    }

    /// The call whose function `node` is.
    private func call(of node: Syntax) -> FunctionCallExprSyntax? {
        var called = node
        while let parent = called.parent, called.keyPathInParent == \GenericSpecializationExprSyntax.expression {
            called = parent
        }
        return called.keyPathInParent == \FunctionCallExprSyntax.calledExpression
            ? called.parent?.as(FunctionCallExprSyntax.self) : nil
    }

    /// Whether `element` is `=` or an operator such as `+=`.
    private func isAssignment(_ element: ExprSyntax) -> Bool {
        if element.is(AssignmentExprSyntax.self) {
            return true
        }
        guard let name = element.as(BinaryOperatorExprSyntax.self)?.operator.text else {
            return false
        }
        return name.hasSuffix("=") && Self.comparisons.contains(name) == false
    }
}
