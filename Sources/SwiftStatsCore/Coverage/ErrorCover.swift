//
//  ErrorCover.swift
//  SwiftStatsCore
//
//  Code whose errors go one way (PRD §7.8, issue 65): what a `try` covers,
//  or the value of an `async let`, which may leave its `try` and `await`
//  out. That value throws where it is awaited, so an error in it skips only
//  the rest of it.
//

import SwiftSyntax

/// Code that an error thrown in it leaves by one way.
struct ErrorCover {
    /// What starts with the `try`, or the value of an `async let`.
    let node: Syntax
    /// The code.
    let code: [Syntax]
    /// Whether the code after it runs whatever is thrown there: it is a
    /// `try?`'s, or all of an `async let`'s value.
    let isEnd: Bool
    /// Whether it is in the value of an `async let`, which needn't say what
    /// it awaits.
    let isAsync: Bool

    /// Whether a `try` says that something in it can throw. An `async let`'s
    /// value needn't, and most throw nothing.
    var isAttempt: Bool {
        node.is(TryExprSyntax.self)
    }

    /// Where the code ends.
    var end: AbsolutePosition {
        (code.last ?? node).endPositionBeforeTrailingTrivia
    }

    /// What `attempt` covers: in an unfolded sequence, all that follows it.
    init(_ attempt: TryExprSyntax) {
        let list = attempt.parent.flatMap { $0.parent?.is(SequenceExprSyntax.self) == true ? $0 : nil }
        let following = list?.children(viewMode: .sourceAccurate).drop { $0.id != attempt.id }.dropFirst()
        let whole = list?.parent ?? Syntax(attempt)
        node = Syntax(attempt)
        code = [Syntax(attempt.expression)] + (following.map(Array.init) ?? [])
        isEnd = attempt.questionOrExclamationMark != nil || Self.isAsyncValue(whole)
        isAsync = Self.isInAsyncValue(node)
    }

    /// The value of an `async let`.
    private init(value: Syntax) {
        node = value
        code = [value]
        isEnd = true
        isAsync = true
    }

    /// Those that `child` of `parent` is under, but for a `try!`, after
    /// which an error would end the program.
    static func over(_ child: Syntax, in parent: Syntax) -> [Self] {
        if isAsyncValue(child) {
            return [Self(value: child)]
        }
        var over = [parent]
        if parent.is(ExprListSyntax.self), parent.parent?.is(SequenceExprSyntax.self) == true {
            over = Array(parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id })
        }
        return over
            .compactMap { $0.as(TryExprSyntax.self) }
            .filter { $0.questionOrExclamationMark?.tokenKind != .exclamationMark }
            .map(Self.init)
    }

    /// Whether the errors of `attempt`, a `try` in `code`, go no further
    /// than something in there: a `try?` or `try!` covers it, or it is in an
    /// `async let`'s value.
    static func isHeld(_ attempt: Syntax, in code: Syntax) -> Bool {
        var child = attempt
        while child.id != code.id, let parent = child.parent, child.is(CodeBlockItemSyntax.self) == false {
            let earlier = parent.is(ExprListSyntax.self)
                ? parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id } : []
            let marks = ([parent] + earlier).compactMap { $0.as(TryExprSyntax.self)?.questionOrExclamationMark }
            if marks.isEmpty == false || isAsyncValue(child) {
                return true
            }
            child = parent
        }
        return false
    }

    /// Whether `node` is the whole value of an `async let`.
    static func isAsyncValue(_ node: Syntax) -> Bool {
        guard let clause = node.parent?.as(InitializerClauseSyntax.self),
              let variable = clause.parent?.parent?.parent?.as(VariableDeclSyntax.self) else {
            return false
        }
        return variable.modifiers.contains { $0.name.tokenKind == .keyword(.async) }
    }

    /// Whether `node` is in the value of an `async let`, and in no closure
    /// there.
    private static func isInAsyncValue(_ node: Syntax) -> Bool {
        var current: Syntax? = node
        while let ancestor = current, ancestor.is(CodeBlockItemSyntax.self) == false {
            if isAsyncValue(ancestor) {
                return true
            }
            current = ancestor.parent
        }
        return false
    }

    /// Whether `call` ends the code, or a `return` or `throw` around it:
    /// there is no code left for a region after it.
    func isLast(_ call: AbsolutePosition) -> Bool {
        if isEnd, call == end {
            return true
        }
        var current = node.parent
        while let ancestor = current, ancestor.is(CodeBlockItemSyntax.self) == false {
            if ancestor.is(ReturnStmtSyntax.self) || ancestor.is(ThrowStmtSyntax.self) {
                return ancestor.endPositionBeforeTrailingTrivia == call
            }
            current = ancestor.parent
        }
        return false
    }
}
