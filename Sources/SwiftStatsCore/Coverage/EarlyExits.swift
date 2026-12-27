//
//  EarlyExits.swift
//  SwiftStatsCore
//
//  What can leave some code early (PRD §7.8, issue 65), leaving out the
//  functions and closures in it: a `return`, a `throw`, the body of a
//  `guard`, a `try` whose errors nothing around it holds (`ErrorCover`),
//  and a `break`, `continue` or `fallthrough` of something around the code.
//  A `break` or `continue` of a `repeat` inside it is kept apart: it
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

    /// What `jump`, a `break` or `continue`, ends or goes on with; nil when
    /// the function around it doesn't show it.
    static func target(of jump: Syntax) -> Syntax? {
        let label = jump.as(BreakStmtSyntax.self)?.label ?? jump.as(ContinueStmtSyntax.self)?.label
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
            // One that can go on in the code leaves by what in it does.
            if let body = node.as(GuardStmtSyntax.self)?.body, goesOn(from: Syntax(body)) == false {
                leaving.append(Syntax(body))
            }

        case .tryExpr:
            let isPlain = node.as(TryExprSyntax.self)?.questionOrExclamationMark == nil
            leaving += isPlain && ErrorCover.isHeld(node, in: code) == false ? [node] : []

        case .breakStmt, .continueStmt:
            add(node)

        case .fallThroughStmt:
            leaving += isEarly(node) ? [node] : []

        default:
            break
        }
        return Self.bodies.contains(node.kind) ? .skipChildren : .visitChildren
    }

    /// Whether the code holds `node`.
    private func holds(_ node: Syntax) -> Bool {
        code.position <= node.position && node.endPosition <= code.endPosition
    }

    /// Records `jump`, a `break` or `continue`, when it leaves the code or is
    /// of a `repeat` in it.
    private func add(_ jump: Syntax) {
        guard let target = Self.target(of: jump), holds(target) else {
            leaving.append(jump)
            return
        }
        if target.is(RepeatStmtSyntax.self) {
            repeating.append(jump)
        }
    }

    /// Whether a `break` or `continue` in `body`, a `guard`'s in the code,
    /// stays in the code, or a `fallthrough` does.
    private func goesOn(from body: Syntax) -> Bool {
        let jumps = EarlyExits(leaving: body)
        jumps.walk(body)
        return jumps.leaving.contains { jump in
            switch jump.kind {
            case .breakStmt, .continueStmt:
                Self.target(of: jump).map(holds) == true

            case .fallThroughStmt:
                isEarly(jump) == false

            default:
                false
            }
        }
    }

    /// Whether `jump`, a `fallthrough`, leaves the code early: its `switch`
    /// is around that, and it doesn't end the code, a whole `case`.
    private func isEarly(_ jump: Syntax) -> Bool {
        var current = jump
        while let parent = current.parent, parent.is(SwitchCaseSyntax.self) == false {
            current = parent
        }
        guard let entered = current.parent, let list = entered.parent else {
            return true
        }
        let isEnd = jump.parent?.parent?.id == current.id
        return holds(list) == false && (entered.id != code.id || isEnd == false)
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
