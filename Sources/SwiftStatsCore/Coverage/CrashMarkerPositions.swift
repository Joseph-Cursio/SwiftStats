//
//  CrashMarkerPositions.swift
//  SwiftStatsCore
//
//  Where a file's crash markers are (PRD §7.8, issue 65): the `!` of each
//  force unwrap, `try!` and `as!`, with the line SwiftProjectLint reports
//  it on and how its coverage region tells whether it ran. SwiftProjectLint
//  gives no column, so coverage finds the region each marker is in by
//  these, and says how many of a line's markers ran.
//

import SwiftSyntax

/// Finds the crash markers of one file.
final class CrashMarkerPositions: SyntaxVisitor {
    /// Code around a marker that has a counter of its own if a region starts
    /// with it (`OwnCounter`).
    struct Own: Hashable, Sendable {
        /// Where it starts.
        let start: SourcePosition
        /// How that region tells whether the marker ran.
        let basis: MarkerBasis
    }

    /// A crash marker of a file.
    struct Marker: Hashable, Sendable {
        /// SwiftProjectLint's rule for it.
        let rule: String
        /// The line SwiftProjectLint reports: where its expression starts.
        let line: Int
        /// Where its `!` is.
        let position: SourcePosition
        /// How the region holding it tells whether it ran.
        let basis: MarkerBasis
        /// The code around it that may have a region of its own, innermost
        /// first.
        let own: [Own]
        /// The blocks around it, by which the compiler's wrong counts show.
        let path: BlockPath
        /// Where the closure, default argument or static property holding it
        /// starts, if one does. A region around that, such as the body of
        /// the function that a local function is in, says nothing of it: the
        /// compiler counts a closure by itself, unless it is in code nothing
        /// reaches, and the others nowhere.
        let value: SourcePosition?
        /// Whether that is a closure.
        let isInClosure: Bool
    }

    /// The text of the mark that can crash.
    private static let mark = "!"
    /// What can have a default argument.
    private static let parameters: Set<SyntaxKind> = [.functionParameter, .enumCaseParameter]
    /// The markers found so far, in source order.
    private var markers: [Marker] = []
    /// Finds the blocks around each.
    private var paths: BlockPathFinder
    /// Finds the errors that may have skipped each.
    private var errors: UncountedErrors
    /// Places a node of the file.
    private let position: (Syntax) -> SourcePosition

    /// Creates a collector for the file described by `context`, of a package
    /// where the getters of the properties `getters` can throw.
    private init(context: FileContext, getters: ThrowingGetters.Names) {
        let place = { (offset: AbsolutePosition) in context.position(context.converter.location(for: offset)) }
        position = { place($0.positionAfterSkippingLeadingTrivia) }
        paths = BlockPathFinder(offset: place)
        errors = UncountedErrors(getters: getters, position: place)
        super.init(viewMode: .sourceAccurate)
    }

    /// The crash markers of `file`, a file of target `module`, in a package
    /// where the getters of the properties `getters` can throw.
    static func markers(of file: ParsedFile, module: String, getters: ThrowingGetters.Names) -> [Marker] {
        let collector = CrashMarkerPositions(
            context: SourceDecoding.context(
                of: file,
                module: module,
                isTestTarget: false,
                testCaseClasses: [],
                typeAccess: SourceDecoding.typeAccess(of: [])
            ),
            getters: getters
        )
        collector.walk(file.tree)
        return collector.markers
    }

    /// The closure, default argument or static property holding `node`, the
    /// innermost; nil when none does, or it is in an accessor there, which
    /// the compiler counts.
    private static func value(holding node: Syntax) -> Syntax? {
        var child = node
        while let parent = child.parent, child.is(AccessorBlockSyntax.self) == false {
            if child.is(ClosureExprSyntax.self)
                || (child.is(InitializerClauseSyntax.self) && parameters.contains(parent.kind)) {
                return child
            }
            let modifiers = child.as(VariableDeclSyntax.self)?.modifiers
            if modifiers?.contains(where: { $0.name.tokenKind == .keyword(.static) }) == true {
                return child
            }
            child = parent
        }
        return nil
    }

    override func visit(_ node: ForceUnwrapExprSyntax) -> SyntaxVisitorContinueKind {
        add("forceUnwrap", node: Syntax(node), mark: node.exclamationMark)
        return .visitChildren
    }

    override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
        add("forceTry", node: Syntax(node), mark: node.questionOrExclamationMark)
        return .visitChildren
    }

    // The parser leaves every cast unresolved, and SwiftProjectLint reports
    // it as parsed: at its `as`.
    override func visit(_ node: UnresolvedAsExprSyntax) -> SyntaxVisitorContinueKind {
        add("forceCast", node: Syntax(node), mark: node.questionOrExclamationMark)
        return .visitChildren
    }

    /// Records `node` as a marker of `rule` when `mark` is a `!`.
    private func add(_ rule: String, node: Syntax, mark: TokenSyntax?) {
        guard let mark, mark.text == Self.mark else {
            return
        }
        let value = Self.value(holding: node)
        markers.append(Marker(
            rule: rule,
            line: position(node).line,
            position: position(Syntax(mark)),
            basis: MarkerBasis.of(node, in: nil, errors: &errors, position: position),
            own: UncountedErrors.ownCounters(around: node).map { own in
                Own(
                    start: errors.position(own.start),
                    basis: MarkerBasis.of(node, in: own, errors: &errors, position: position)
                )
            },
            path: paths.path(of: node),
            value: value.map(position),
            isInClosure: value?.is(ClosureExprSyntax.self) == true
        ))
    }

    deinit {
        // Nothing to release: the collector holds only value types.
    }
}
