//
//  MarkerBasis.swift
//  SwiftStatsCore
//
//  What a crash marker's coverage region says of the marker (PRD §7.8,
//  issue 65). Most code ran as often as the region holding it. The compiler
//  gives some code no region of its own: a condition after the first of an
//  `if`, `guard` or `while`, a `for`'s or `catch`'s `where` clause and a
//  `catch`'s pattern, what `?.` skips on nil, and every branch in a `defer`.
//  A `case`'s region counts its body, not its pattern. And code after an
//  error that no call threw is counted as if it ran (`UncountedErrors`).
//

import SwiftSyntax

/// How a crash marker's region tells whether the marker ran.
enum MarkerBasis: Hashable, Sendable {
    /// It is in the label of a `case` of the `switch` at this position: it
    /// can only have run if that did, and which labels it tried isn't
    /// known.
    case label(SourcePosition)
    /// It may not have run though its region did.
    case part
    /// It ran if its region did.
    case region

    /// The nodes a marker's own region can't start outside of: a function's
    /// body, a closure and a type's member each have their own.
    private static let bounds: [SyntaxKind] = [
        .closureExpr, .functionDecl, .initializerDecl, .deinitializerDecl, .accessorDecl, .accessorBlock,
        .memberBlockItem
    ]
    /// The standard library's operators that end in `=` and assign nothing.
    private static let comparisons: Set<String> = [
        "==", "!=", "<=", ">=", "===", "!==", "~=", ".==", ".!=", ".<=", ".>="
    ]

    /// The basis of the marker `node`; `position` places a node.
    static func of(_ node: Syntax, position: (Syntax) -> SourcePosition) -> Self {
        if isSkippable(node.as(ForceUnwrapExprSyntax.self)?.expression) {
            return .part
        }
        // How many blocks and `?:`s hold it, for a `defer` around them.
        var branches = 0
        var child = node
        while let parent = child.parent, bounds.contains(child.kind) == false {
            if parent.is(SwitchCaseItemSyntax.self) {
                return enclosingSwitch(of: parent).map { .label(position($0)) } ?? .part
            }
            if isUncounted(child, in: parent) {
                return .part
            }
            if parent.is(CodeBlockItemListSyntax.self) || isTernaryBranch(child, in: parent) {
                branches += 1
            }
            if parent.is(DeferStmtSyntax.self) {
                return branches > 1 ? .part : .region
            }
            child = parent
        }
        return UncountedErrors.maySkip(node) ? .part : .region
    }

    /// Whether the compiler counts `child`, which may not run, with the
    /// code around its `parent`.
    private static func isUncounted(_ child: Syntax, in parent: Syntax) -> Bool {
        switch parent.kind {
        case .conditionElementList:
            parent.children(viewMode: .sourceAccurate).first?.id != child.id

        case .forStmt:
            child.is(WhereClauseSyntax.self)

        case .catchItem:
            true

        case .functionCallExpr:
            child.is(LabeledExprListSyntax.self)
                && isSkippable(parent.as(FunctionCallExprSyntax.self)?.calledExpression)

        case .subscriptCallExpr:
            child.is(LabeledExprListSyntax.self)
                && isSkippable(parent.as(SubscriptCallExprSyntax.self)?.calledExpression)

        case .exprList:
            isAssignedToSkippable(child, in: parent)

        default:
            false
        }
    }

    /// Whether `child` is assigned, in the unfolded sequence `elements`, to
    /// what a `?.` may skip: `a?.b = c!` and `a?.b += c!` leave `c!` alone
    /// when `a` is nil.
    private static func isAssignedToSkippable(_ child: Syntax, in elements: Syntax) -> Bool {
        guard elements.parent?.is(SequenceExprSyntax.self) == true else {
            return false
        }
        let before = elements.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }
        return before.contains(where: isAssignment) && isSkippable(before.first?.as(ExprSyntax.self))
    }

    /// Whether `node`, of an unfolded sequence, is `=` or an operator that
    /// assigns, which ends in `=` and compares nothing.
    private static func isAssignment(_ node: Syntax) -> Bool {
        guard let text = node.as(BinaryOperatorExprSyntax.self)?.operator.text else {
            return node.is(AssignmentExprSyntax.self)
        }
        return text.hasSuffix("=") && comparisons.contains(text) == false
    }

    /// Whether `child` is a side of a `?:` in the unfolded sequence
    /// `parent`, or in the part between its `?` and `:`.
    private static func isTernaryBranch(_ child: Syntax, in parent: Syntax) -> Bool {
        if parent.is(UnresolvedTernaryExprSyntax.self) {
            return true
        }
        return parent.is(ExprListSyntax.self) && parent.children(viewMode: .sourceAccurate)
            .prefix { $0.id != child.id }
            .contains { $0.is(UnresolvedTernaryExprSyntax.self) }
    }

    /// Whether a `?.` before the end of `expression` may skip what follows.
    private static func isSkippable(_ expression: ExprSyntax?) -> Bool {
        var current = expression
        while let link = current {
            if link.is(OptionalChainingExprSyntax.self) {
                return true
            }
            current = link.as(MemberAccessExprSyntax.self)?.base
                ?? link.as(FunctionCallExprSyntax.self)?.calledExpression
                ?? link.as(SubscriptCallExprSyntax.self)?.calledExpression
                ?? link.as(ForceUnwrapExprSyntax.self)?.expression
        }
        return false
    }

    /// The `switch` whose case label holds `node`.
    private static func enclosingSwitch(of node: Syntax) -> Syntax? {
        var current = node.parent
        while let ancestor = current, ancestor.is(SwitchExprSyntax.self) == false {
            current = ancestor.parent
        }
        return current
    }
}
