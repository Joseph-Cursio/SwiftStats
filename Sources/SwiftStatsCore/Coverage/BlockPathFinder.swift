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

        /// The path of these blocks.
        var path: BlockPath {
            BlockPath(levels: levels, isOtherSide: isOtherSide, repeating: repeating)
        }
    }

    /// What can leave a statement early, and end a turn of a `repeat` in it.
    private struct Jumps {
        /// Where what can leave it is.
        let leaving: [SourcePosition]
        /// Whether some of that is in a `do` there that catches errors.
        let isCatching: Bool
        /// Where the `break`s and `continue`s of a `repeat` in it are.
        let repeating: [SourcePosition]
    }

    /// Places a node.
    private let position: (Syntax) -> SourcePosition
    /// The jumps in each statement asked for.
    private var jumps: [SyntaxIdentifier: Jumps] = [:]

    /// Creates a finder for a file whose nodes `position` places.
    init(position: @escaping (Syntax) -> SourcePosition) {
        self.position = position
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

    /// The body of the loop whose condition `child` is, which the compiler
    /// counts by how often `parent`'s body ended; nil for anything else.
    private static func body(ofLoopWith child: Syntax, in parent: Syntax) -> Syntax? {
        let body = parent.as(WhileStmtSyntax.self)?.body ?? parent.as(RepeatStmtSyntax.self)?.body
        return body.map { Syntax($0) }.flatMap { $0.id == child.id ? nil : $0 }
    }

    /// The block path of the marker `node`.
    mutating func path(of node: Syntax) -> BlockPath {
        var found = Found()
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
            if let list = parent.as(CodeBlockItemListSyntax.self), let owner = parent.parent {
                add(list, holding: child, to: &found)
                let isCounted = owner.is(SwitchCaseSyntax.self)
                    || owner.parent.map { Self.isCounted(owner, in: $0) } == true
                if Self.isBody(owner) || (isCounted && Self.isDeferred(owner) == false) {
                    return found.path
                }
            }
            child = parent
        }
        return .unknown
    }

    /// Adds to `found` the block of the statements `list`, of which
    /// `statement` holds the marker.
    private mutating func add(_ list: CodeBlockItemListSyntax, holding statement: Syntax, to found: inout Found) {
        let owner = list.parent.flatMap { $0.is(SwitchCaseSyntax.self) ? list.first.map { Syntax($0) } : $0 }
        var exits: [BlockPath.Exit] = []
        var left = Jumps(leaving: [], isCatching: false, repeating: [])
        for item in list.map({ Syntax($0) }) {
            if left.leaving.isEmpty == false {
                exits.append(BlockPath.Exit(places: left.leaving, isCatching: left.isCatching, next: position(item)))
            }
            guard item.id != statement.id else {
                break
            }
            let earlier = jumps(in: item)
            left = earlier
            found.repeating += earlier.repeating
        }
        found.levels.append(BlockPath.Level(
            block: position(owner ?? Syntax(list)),
            exits: exits,
            statement: position(statement)
        ))
    }

    /// The jumps in `code`.
    private mutating func jumps(in code: Syntax) -> Jumps {
        if let known = jumps[code.id] {
            return known
        }
        let exits = EarlyExits(leaving: code)
        exits.walk(code)
        let found = Jumps(
            leaving: exits.leaving.map(position),
            isCatching: exits.leaving.contains { Self.isCaught($0, in: code) },
            repeating: exits.repeating.map(position)
        )
        jumps[code.id] = found
        return found
    }
}
