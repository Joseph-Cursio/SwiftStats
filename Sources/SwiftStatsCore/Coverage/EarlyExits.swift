//
//  EarlyExits.swift
//  SwiftStatsCore
//
//  What can leave some code early (PRD §7.8, issue 65), leaving out the
//  functions and closures in it: a `return`, a `throw`, the body of a
//  `guard`, a `try`, and a `break` or `continue` of something around the
//  code. A `break` or `continue` of a `repeat` inside it is kept apart: it
//  doesn't leave the code, but the compiler counts what follows the
//  `repeat` as if it did.
//

import SwiftSyntax

/// Finds what can leave some code early.
final class EarlyExits: SyntaxAnyVisitor {
    /// What has a body of its own.
    private static let bodies: Set<SyntaxKind> = [.closureExpr, .functionDecl, .accessorBlock, .memberBlock]
    /// What a `continue` goes on with.
    private static let loops: Set<SyntaxKind> = [.forStmt, .whileStmt, .repeatStmt]

    /// What can leave the code early, in source order.
    private(set) var leaving: [Syntax] = []
    /// The `break`s and `continue`s of a `repeat` in the code, in source
    /// order.
    private(set) var repeating: [Syntax] = []
    /// The code that is left.
    private let code: Syntax

    /// Creates a finder of what leaves `code`; it is given `code`, or a part
    /// of it, to walk.
    init(leaving code: Syntax) {
        self.code = code
        super.init(viewMode: .sourceAccurate)
    }

    /// What `jump`, a `break` or `continue` with `label`, ends or goes on
    /// with; nil when the function around it doesn't show it.
    private static func target(of jump: Syntax, label: TokenSyntax?) -> Syntax? {
        var current = jump.parent
        while let node = current, bodies.contains(node.kind) == false {
            if let label {
                if let labeled = node.as(LabeledStmtSyntax.self), labeled.label.text == label.text {
                    return Syntax(labeled.statement)
                }
            } else if loops.contains(node.kind) || (jump.is(BreakStmtSyntax.self) && node.is(SwitchExprSyntax.self)) {
                return node
            }
            current = node.parent
        }
        return nil
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        switch node.kind {
        case .returnStmt, .throwStmt:
            leaving.append(node)

        case .guardStmt:
            leaving += node.as(GuardStmtSyntax.self).map { [Syntax($0.body)] } ?? []

        case .tryExpr:
            leaving += node.as(TryExprSyntax.self)?.questionOrExclamationMark == nil ? [node] : []

        case .breakStmt:
            add(node, label: node.as(BreakStmtSyntax.self)?.label)

        case .continueStmt:
            add(node, label: node.as(ContinueStmtSyntax.self)?.label)

        default:
            break
        }
        return Self.bodies.contains(node.kind) ? .skipChildren : .visitChildren
    }

    /// Records `jump`, a `break` or `continue` with `label`, when it leaves
    /// the code or is of a `repeat` in it.
    private func add(_ jump: Syntax, label: TokenSyntax?) {
        guard let target = Self.target(of: jump, label: label),
              code.position <= target.position, target.endPosition <= code.endPosition else {
            leaving.append(jump)
            return
        }
        if target.is(RepeatStmtSyntax.self) {
            repeating.append(jump)
        }
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
