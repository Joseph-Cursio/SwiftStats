//
//  UncountedErrors.swift
//  SwiftStatsCore
//
//  Errors the compiler's coverage doesn't see (PRD §7.8, issue 65). It
//  starts a new region after a call that can throw, but not after a getter
//  that can, an `async let` or a `for try await` loop: the code after one of
//  those has the count of the code before it, though the error skipped it.
//  A body with a counter of its own (an `if`'s, a loop's, a `case`'s) is
//  counted right again, and so is part of an expression that has one
//  (`OwnCounter`). An error a `do` catches is counted twice after it, once
//  by the `do` and once by the `catch`, so what is left when something else
//  is taken off, as for an `else` or by a `return`, is too much
//  (`UncountedErrors+Finder`). A `try` whose calls no region follows is
//  there for something it reads, unless one ends what a `return` or a `try?`
//  covers: no code is left there for a region. In a `defer` the compiler
//  starts no region at all, so there any call or operator may be what
//  threw.
//

import SwiftSyntax

/// Finds the errors that may have skipped a node its region counts.
struct UncountedErrors {
    /// Something that may throw uncounted.
    indirect enum Cause: Hashable, Sendable {
        /// Something thrown that a `do` caught, which matters only if
        /// something was taken off the count after `after`, the end of the
        /// `do` or the start of a `try` around the marker: the marker's
        /// region then starts after that.
        case caught(Self, after: SourcePosition)
        /// Something that nothing can stand for: a member's getter that can
        /// throw, or a loop.
        case certain
        /// The getter of a property read by its bare name, or one whose
        /// value is called at once, unless a region starts at one of the
        /// `ends`. The compiler starts one where the name ends if the
        /// property is a global or local one, but not if it is the type's
        /// own. One where the call ends shows that the call can throw: the
        /// name is a function's then, but for a call that fits a closure
        /// the property gives that can throw too, whose end isn't given
        /// unless the name is surely no such property's (`KnownFunction`).
        case getter(ends: [SourcePosition])
        /// Something read under the `try` that starts at `start`. A region
        /// that starts after one of the `calls` there, or where the code
        /// under the `try` ends, after an operator, shows that that can
        /// throw instead.
        case read(start: SourcePosition, calls: [SourcePosition], end: SourcePosition)
        /// Something that got here by way of one of the `places`, where a
        /// `catch` that caught it or the `case` it was thrown in starts:
        /// nothing was thrown if none of them ran.
        case through(Self, places: [SourcePosition])
    }

    /// What in a statement, or another node before a marker, may throw
    /// uncounted.
    struct Thrown {
        /// What leaves the node, skipping the code after it, and what a `do`
        /// in it catches before something else leaves the node.
        var leaving: [Cause] = []
        /// What a `do` in it catches, which has the code after it counted
        /// twice, and where that `do` ends.
        var caught: [(error: Cause, end: SourcePosition)] = []
        /// Whether anything can leave the node early.
        var canLeave = false
    }

    /// How a read under a `try` may throw.
    private enum Danger: Hashable {
        /// Uncounted.
        case certain
        /// By a getter, unless a region starts at one of the `ends`.
        case getter(ends: [AbsolutePosition])
        /// If nothing else under the `try` does.
        case possible
    }

    /// The name of the getter that waits for a task, and throws its error.
    private static let taskValue = "value"
    /// What an error can't leave, or that has a counter of its own.
    private static let bounds: [SyntaxKind] = [
        .closureExpr, .functionDecl, .initializerDecl, .deinitializerDecl, .accessorDecl, .accessorBlock,
        .memberBlockItem, .catchClause, .switchCase
    ]

    /// The package's properties whose getter can throw.
    let getters: ThrowingGetters.Names
    /// Places some code.
    let position: (AbsolutePosition) -> SourcePosition
    /// What each node asked for throws, by whether it is in code that has
    /// no region after a call.
    private var known: [Bool: [SyntaxIdentifier: Thrown]] = [:]

    /// Creates a finder for a file whose code `position` places, of a
    /// package where the getters of the properties `getters` can throw.
    init(getters: ThrowingGetters.Names, position: @escaping (AbsolutePosition) -> SourcePosition) {
        self.getters = getters
        self.position = position
    }

    /// The code around `node` that may have a counter of its own.
    static func ownCounters(around node: Syntax) -> [OwnCounter] {
        OwnCounter.all(around: node) { bounds.contains($0.kind) || $0.is(CodeBlockItemSyntax.self) }
    }

    /// Whether `child` is a body the compiler gives a counter of its own.
    static func isCounted(_ child: Syntax, in parent: Syntax) -> Bool {
        guard child.is(CodeBlockSyntax.self) else {
            return false
        }
        if let branch = parent.as(IfExprSyntax.self) {
            return Syntax(branch.body).id == child.id
        }
        return [.forStmt, .whileStmt, .repeatStmt, .guardStmt].contains(parent.kind)
    }

    /// Whether an error in `node` can skip `marker`, which any can when that
    /// is nil: the mark comes after it, and it isn't in the first side of a
    /// `?:` that has the marker in its second, as only one of them can run.
    private static func canSkip(_ node: Syntax, _ marker: Syntax?) -> Bool {
        guard let marker else {
            return true
        }
        var current: Syntax? = node
        while let ancestor = current, ancestor.range.contains(marker.position) == false {
            if ancestor.is(UnresolvedTernaryExprSyntax.self), ancestor.parent?.range.contains(marker.position) == true {
                return false
            }
            current = ancestor.parent
        }
        // The mark comes after the expression it unwraps.
        return node.endPositionBeforeTrailingTrivia < marker.endPositionBeforeTrailingTrivia
    }

    /// What the compiler doesn't see that may have skipped `node`, a crash
    /// marker, though its region counts it. When the region is that of `own`,
    /// what comes before that can't have.
    mutating func causes(skipping node: Syntax, in own: OwnCounter?) -> [Cause] {
        // Whether no region starts after a call here, as in a `defer`. An
        // autoclosure there has regions like any other.
        var isUncounted = own == nil && BlockPathFinder.isDeferred(node)
        var found: [Cause] = []
        // Whether the marker's count is what something else leaves of the
        // count before it.
        var isRest = false
        // Where the outermost `try` over it starts so far. Its count is also
        // what the calls that threw there leave.
        var outermost: SourcePosition?
        // Whether the walk has left `own`: only the `try`s over it are left.
        var isOutside = false
        var child = node
        while let parent = child.parent, Self.bounds.contains(child.kind) == false,
              Self.isCounted(child, in: parent) == false {
            let covers = ErrorCover.over(child, in: parent)
            found += covers.flatMap { causes(under: $0, skipping: node, since: own?.start, isUncounted: isUncounted) }
            guard isOutside == false else {
                child = parent
                continue
            }
            isOutside = parent.id == own?.holder.id
            // The other branch of an `if` ran only if this one didn't.
            let other = parent.as(IfExprSyntax.self).flatMap { branch in
                branch.elseBody.map { Syntax($0).id } == child.id ? Syntax(branch.body).id : nil
            }
            let earlier = parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }.filter { sibling in
                own.map { isOutside && sibling.positionAfterSkippingLeadingTrivia < $0.start } != true
            }
            isRest = isRest || other != nil || earlier.contains { $0.is(UnresolvedTernaryExprSyntax.self) }
            outermost = covers.first.map { position($0.node.positionAfterSkippingLeadingTrivia) } ?? outermost
            // The first side of a `?:` ran only if the second, which holds the
            // marker, didn't.
            for sibling in earlier.reversed()
            where sibling.id != other && sibling.is(UnresolvedTernaryExprSyntax.self) == false {
                // A `try` covers the marker too, but one in it does not.
                if let attempt = sibling.as(TryExprSyntax.self) {
                    found += thrown(in: Syntax(attempt.expression), isUncounted: isUncounted).leaving
                    continue
                }
                let errors = thrown(in: sibling, isUncounted: isUncounted)
                found += errors.leaving
                found += errors.caught.compactMap { error, end in
                    (isRest ? end : outermost).map { .caught(error, after: $0) }
                }
                isRest = isRest || errors.canLeave
            }
            if isUncounted, parent.is(DeferStmtSyntax.self) {
                isUncounted = BlockPathFinder.isDeferred(parent)
            }
            child = parent
        }
        if own == nil, let entered = child.as(SwitchCaseSyntax.self) {
            let start = position(entered.positionAfterSkippingLeadingTrivia)
            found += causes(fallingInto: entered, takenOffAfter: isRest ? start : outermost)
        }
        return found
    }

    /// What was thrown in the `case`s that go on into `entered`, the one
    /// that holds a marker; `start` is where something may have been taken
    /// off its count after, if anything may.
    private mutating func causes(
        fallingInto entered: SwitchCaseSyntax,
        takenOffAfter start: SourcePosition?
    ) -> [Cause] {
        var found: [Cause] = []
        var start = start
        for earlier in FallingCases.into(entered) {
            let place = position(earlier.positionAfterSkippingLeadingTrivia)
            let errors = thrown(in: Syntax(earlier), isUncounted: false)
            let twice = errors.caught.compactMap { caught in start.map { Cause.caught(caught.error, after: $0) } }
            found += (errors.leaving + twice).map { .through($0, places: [place]) }
            if errors.canLeave {
                start = place
            }
        }
        return found
    }

    /// What `node` throws, in code that has no region after a call when it
    /// `isUncounted`.
    private mutating func thrown(in node: Syntax, isUncounted: Bool) -> Thrown {
        if let thrown = known[isUncounted]?[node.id] {
            return thrown
        }
        let finder = Finder(in: node, errors: self, isUncounted: isUncounted)
        finder.walk(node)
        known[isUncounted, default: [:]][node.id] = finder.thrown
        return finder.thrown
    }

    /// What in `cover`, from `first` on when given, may throw uncounted and
    /// skip `marker`, or without it anything. A getter of the package that
    /// can throw may, and so may an awaited `value`, a task's, or an awaited
    /// `async let`; and any call or operator but the standard library's when
    /// the code `isUncounted`, having no region after one. Anything else read
    /// but a local variable may when no call threw: under a `try` something
    /// does. When a call ends the code under a `try?`, or a `return`, no
    /// region would show it threw.
    func causes(
        under cover: ErrorCover,
        skipping marker: Syntax?,
        since first: AbsolutePosition?,
        isUncounted: Bool
    ) -> [Cause] {
        let reads = Reads(in: cover.code)
        let isBefore = { (node: Syntax) in
            Self.canSkip(node, marker) && first.map { $0 <= node.positionAfterSkippingLeadingTrivia } != false
        }
        let dangers = reads.reads
            .filter { isBefore(Syntax($0.node)) }
            .compactMap { danger(of: $0, isAwaited: reads.hasAwait || cover.isAsync) }
        let called = reads.calls + reads.macros + reads.operators
        if dangers.contains(.certain) || (isUncounted && called.contains(where: isBefore)) {
            return [.certain]
        }
        let named = dangers.compactMap { danger in
            if case .getter(let ends) = danger { Cause.getter(ends: ends.map(position)) } else { nil }
        }
        guard named.isEmpty else {
            return named
        }
        let calls = reads.calls.map(\.endPositionBeforeTrailingTrivia)
        guard cover.isAttempt, dangers.isEmpty == false, reads.macros.isEmpty,
              calls.contains(where: cover.isLast) == false else {
            return []
        }
        let start = position(cover.node.positionAfterSkippingLeadingTrivia)
        return [.read(start: start, calls: calls.map(position), end: position(cover.end))]
    }

    /// How `read`, under an `await` or not, may throw; nil when it can't,
    /// as the name of a function that is called.
    private func danger(of read: Read, isAwaited: Bool) -> Danger? {
        let name = CallSignature.name(of: read.node.baseName)
        let other = read.call == nil ? Danger.possible : nil
        let getter = getters[name].map { closures in
            let call = read.call.flatMap { call -> Syntax? in
                let isFunction = closures.contains { $0.fit(call) } == false
                    || KnownFunction.isCalled(name, at: read.node, isMember: read.isMember, by: call)
                return isFunction ? Syntax(call) : nil
            }
            return Danger.getter(ends: [Syntax(read.node), call].compactMap { $0?.endPositionBeforeTrailingTrivia })
        }
        if read.isMember {
            guard read.call == nil else {
                return getter
            }
            return getter != nil || (isAwaited && name == Self.taskValue) ? .certain : .possible
        }
        switch LocalName.of(name, at: Syntax(read.node)) {
        case .asyncLet:
            return isAwaited ? .certain : other

        case .value:
            return nil

        case .getter, nil:
            return getter ?? other
        }
    }
}
