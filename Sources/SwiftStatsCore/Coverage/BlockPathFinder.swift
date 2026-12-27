//
//  BlockPathFinder.swift
//  SwiftStatsCore
//
//  Finds the blocks around a crash marker, with what in the statements
//  before it can leave them early (`BlockPath`).
//

import SwiftSyntax

/// Finds the block paths of one file's markers.
struct BlockPathFinder {
    /// What the blocks around a marker hold, gathered from the inside out.
    private struct Found {
        /// The blocks so far.
        var levels: [BlockPath.Level] = []
        /// Whether the marker is in an `else` or a `?:`'s second side.
        var isOtherSide = false
        /// The `break`s and `continue`s of a `repeat` before the marker.
        var repeating: [SourcePosition] = []
        /// Where the loop or `do` starts that tests the marker's code.
        var testedBy: SourcePosition?
        /// Whether they can be in a result builder.
        let isInBuilder: Bool

        /// The path of these blocks.
        var path: BlockPath {
            BlockPath(
                levels: levels,
                isOtherSide: isOtherSide,
                repeating: repeating,
                testedBy: testedBy,
                isInBuilder: isInBuilder
            )
        }
    }

    /// What can leave a statement early, and end a turn of a `repeat` in it.
    private struct Jumps {
        /// What can leave it.
        let leaving: [BlockPath.Place]
        /// Whether some of that is in a `do` there that catches errors.
        let isCatching: Bool
        /// Where the `break`s and `continue`s of a `repeat` in it are.
        let repeating: [SourcePosition]
    }

    /// Places a node.
    private let position: (Syntax) -> SourcePosition
    /// Places some code.
    private let offset: (AbsolutePosition) -> SourcePosition
    /// The jumps in each statement asked for.
    private var jumps: [SyntaxIdentifier: Jumps] = [:]
    /// Whether each body asked for can be a result builder's.
    private var builders: [SyntaxIdentifier: Bool] = [:]

    /// Creates a finder for a file whose code `offset` places.
    init(offset: @escaping (AbsolutePosition) -> SourcePosition) {
        self.offset = offset
        position = { offset($0.positionAfterSkippingLeadingTrivia) }
    }

    /// Whether the compiler counts the statements in `block`, whose
    /// parent is `owner`, by themselves.
    private static func isCounted(_ block: Syntax, in owner: Syntax) -> Bool {
        if let branch = owner.as(IfExprSyntax.self) {
            return Syntax(branch.body).id == block.id
        }
        return [.forStmt, .whileStmt, .repeatStmt, .catchClause, .guardStmt].contains(owner.kind)
    }

    /// Whether `child` is an `else`, or the second side of a `?:` in the
    /// unfolded sequence `parent`.
    private static func isOtherSide(_ child: Syntax, in parent: Syntax) -> Bool {
        if let branch = parent.as(IfExprSyntax.self) {
            return branch.elseBody.map { Syntax($0).id } == child.id
        }
        return parent.is(ExprListSyntax.self) && parent.children(viewMode: .sourceAccurate)
            .prefix { $0.id != child.id }
            .contains { $0.is(UnresolvedTernaryExprSyntax.self) }
    }

    /// Whether `owner` holds the statements of a function or closure.
    private static func isBody(_ owner: Syntax) -> Bool {
        if owner.is(ClosureExprSyntax.self) || owner.is(AccessorBlockSyntax.self) {
            return true
        }
        guard owner.is(CodeBlockSyntax.self), let kind = owner.parent?.kind else {
            return false
        }
        return [.functionDecl, .accessorDecl, .initializerDecl, .deinitializerDecl].contains(kind)
    }

    /// Whether `node` is in a `defer`, all of whose code the compiler counts
    /// with the code around it.
    static func isDeferred(_ node: Syntax) -> Bool {
        var current = node.parent
        while let ancestor = current, isBody(ancestor) == false {
            if ancestor.is(DeferStmtSyntax.self) {
                return true
            }
            current = ancestor.parent
        }
        return false
    }

    /// Whether `exit` is in the body of a `do` in `code` that has a `catch`.
    private static func isCaught(_ exit: Syntax, in code: Syntax) -> Bool {
        var child = exit
        while child.id != code.id, let parent = child.parent {
            if let statement = parent.as(DoStmtSyntax.self), Syntax(statement.body).id == child.id,
               statement.catchClauses.isEmpty == false {
                return true
            }
            child = parent
        }
        return false
    }

    /// Those of `exits`, in source order, that count what leaves once: none
    /// that is in another, as a `return` in a `guard`'s body, that errors of
    /// another `try` or an `async let` cover, or that comes after a `return`,
    /// `throw` or the like in its own block, where nothing runs.
    private static func counted(_ exits: [Syntax]) -> [Syntax] {
        var last: Syntax?
        // The blocks that one of them ended.
        var ended: Set<SyntaxIdentifier> = []
        return exits.filter { exit in
            let block = exit.parent?.as(CodeBlockItemSyntax.self)?.parent
            if block.map({ ended.contains($0.id) }) == true || isCovered(exit)
                || last.map({ exit.position < $0.endPosition }) == true {
                return false
            }
            if let block, exit.is(TryExprSyntax.self) == false {
                ended.insert(block.id)
            }
            last = exit
            return true
        }
    }

    /// Whether `exit` is a `try` whose errors another `try` or an `async
    /// let` around it covers.
    private static func isCovered(_ exit: Syntax) -> Bool {
        var child = exit
        while exit.is(TryExprSyntax.self), let parent = child.parent, child.is(CodeBlockItemSyntax.self) == false {
            if ErrorCover.over(child, in: parent).isEmpty == false {
                return true
            }
            child = parent
        }
        return false
    }

    /// The body of the loop whose condition `child` is, which the compiler
    /// counts by how often `parent`'s body ended; nil for anything else.
    private static func body(ofLoopWith child: Syntax, in parent: Syntax) -> Syntax? {
        let body = parent.as(WhileStmtSyntax.self)?.body ?? parent.as(RepeatStmtSyntax.self)?.body
        return body.map { Syntax($0) }.flatMap { $0.id == child.id ? nil : $0 }
    }

    /// The statement that tests `child` of `parent` before each turn, for a
    /// `while`'s conditions or a `for`'s pattern or `where` clause, or once
    /// something was thrown, for what a `catch` tests; nil for anything else.
    private static func tester(of child: Syntax, in parent: Syntax) -> Syntax? {
        switch parent.kind {
        case .whileStmt:
            child.is(ConditionElementListSyntax.self) ? parent : nil

        case .forStmt:
            child.is(WhereClauseSyntax.self) || child.isProtocol(PatternSyntaxProtocol.self) ? parent : nil

        case .catchClause:
            // do < clauses < clause
            child.is(CatchItemListSyntax.self) ? parent.parent?.parent : nil

        default:
            nil
        }
    }

    /// The `case` that `exit` is the first statement of: a result builder's
    /// has a second region from there on, whose count is 0.
    private static func entered(by exit: Syntax) -> Syntax? {
        let item = exit.parent?.as(CodeBlockItemSyntax.self)
        let entered = item?.parent?.parent?.as(SwitchCaseSyntax.self)
        return entered.flatMap { $0.statements.first?.id == item?.id ? Syntax($0) : nil }
    }

    /// The block path of the marker `node`.
    mutating func path(of node: Syntax) -> BlockPath {
        var found = Found(isInBuilder: isInBuilder(node))
        var child = node
        while let parent = child.parent {
            // A type's member, a `?:`'s first side and each statement of
            // top-level code are counted by themselves.
            if parent.is(MemberBlockItemSyntax.self) || parent.parent?.is(SourceFileSyntax.self) == true
                || (parent.is(UnresolvedTernaryExprSyntax.self) && Self.isDeferred(parent) == false) {
                return found.path
            }
            found.isOtherSide = found.isOtherSide || Self.isOtherSide(child, in: parent)
            if let body = Self.body(ofLoopWith: child, in: parent) {
                found.repeating += jumps(in: body).repeating
            }
            found.testedBy = found.testedBy ?? Self.tester(of: child, in: parent).map(position)
            if let list = parent.as(CodeBlockItemListSyntax.self), let owner = parent.parent {
                add(list, holding: child, to: &found)
                let isCounted = owner.is(SwitchCaseSyntax.self)
                    || owner.parent.map { Self.isCounted(owner, in: $0) } == true
                if Self.isBody(owner) || (isCounted && Self.isDeferred(owner) == false) {
                    let entered = owner.as(SwitchCaseSyntax.self)
                    for earlier in entered.map(FallingCases.into) ?? [] {
                        found.repeating += jumps(in: Syntax(earlier)).repeating
                    }
                    return found.path
                }
            }
            child = parent
        }
        return .unknown
    }

    /// Whether the function or closure around `node` can be a result
    /// builder's; top-level code can't.
    private mutating func isInBuilder(_ node: Syntax) -> Bool {
        var current = node.parent
        while let ancestor = current, Self.isBody(ancestor) == false {
            current = ancestor.parent
        }
        guard let body = current else {
            return false
        }
        let isAllowed = builders[body.id] ?? BuilderBar.allows(body)
        builders[body.id] = isAllowed
        return isAllowed
    }

    /// Adds to `found` the block of the statements `list`, of which
    /// `statement` holds the marker.
    private mutating func add(_ list: CodeBlockItemListSyntax, holding statement: Syntax, to found: inout Found) {
        var exits: [BlockPath.Exit] = []
        var left = Jumps(leaving: [], isCatching: false, repeating: [])
        for item in list.map({ Syntax($0) }) {
            if left.leaving.isEmpty == false {
                exits.append(BlockPath.Exit(places: left.leaving, isCatching: left.isCatching, next: start(of: item)))
            }
            guard item.id != statement.id else {
                break
            }
            let earlier = jumps(in: item)
            left = earlier
            found.repeating += earlier.repeating
        }
        found.levels.append(BlockPath.Level(
            block: position(list.parent ?? Syntax(list)),
            exits: exits,
            statement: start(of: statement)
        ))
    }

    /// Where the compiler counts the statement `item` from: a variable's
    /// first value, where a result builder's region after an early exit
    /// starts, unless that is a closure or an `async let`'s, which has a
    /// counter of its own.
    private func start(of item: Syntax) -> SourcePosition {
        let variable = item.as(CodeBlockItemSyntax.self)?.item.as(VariableDeclSyntax.self)
        guard let value = variable?.bindings.lazy.compactMap(\.initializer).first?.value,
              value.firstToken(viewMode: .sourceAccurate)?.tokenKind != .leftBrace,
              ErrorCover.isAsyncValue(Syntax(value)) == false else {
            return position(item)
        }
        return position(Syntax(value))
    }

    /// Where `exit`, which can leave some code, is, and when it does.
    private func place(of exit: Syntax) -> BlockPath.Place {
        guard let cover = exit.as(TryExprSyntax.self).map(ErrorCover.init) else {
            return .always(start: position(Self.entered(by: exit) ?? exit))
        }
        let isShown = UncountedErrors.Reads(in: cover.code).macros.isEmpty
        return .onError(start: position(exit), end: isShown ? offset(cover.end) : nil)
    }

    /// The jumps in `code`.
    private mutating func jumps(in code: Syntax) -> Jumps {
        if let known = jumps[code.id] {
            return known
        }
        let exits = EarlyExits(leaving: code)
        exits.walk(code)
        let found = Jumps(
            leaving: Self.counted(exits.leaving).map(place),
            isCatching: exits.leaving.contains { Self.isCaught($0, in: code) },
            repeating: exits.repeating.map(position)
        )
        jumps[code.id] = found
        return found
    }
}
