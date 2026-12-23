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
        /// The blocks around it, by which a result builder's wrong counts
        /// show.
        let path: BlockPath
    }

    /// The text of the mark that can crash.
    private static let mark = "!"

    /// The markers found so far, in source order.
    private var markers: [Marker] = []
    /// Finds the blocks around each.
    private var paths = BlockPathFinder()
    /// The file being walked.
    private let context: FileContext

    /// Creates a collector for the file described by `context`.
    private init(context: FileContext) {
        self.context = context
        super.init(viewMode: .sourceAccurate)
    }

    /// The crash markers of `file`, a file of target `module`.
    static func markers(of file: ParsedFile, module: String) -> [Marker] {
        let collector = CrashMarkerPositions(context: SourceDecoding.context(
            of: file,
            module: module,
            isTestTarget: false,
            testCaseClasses: [],
            typeAccess: SourceDecoding.typeAccess(of: [])
        ))
        collector.walk(file.tree)
        return collector.markers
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

    /// Where `node` starts.
    private func position(of node: Syntax) -> SourcePosition {
        context.position(context.converter.location(for: node.positionAfterSkippingLeadingTrivia))
    }

    /// Records `node` as a marker of `rule` when `mark` is a `!`.
    private func add(_ rule: String, node: Syntax, mark: TokenSyntax?) {
        guard let mark, mark.text == Self.mark else {
            return
        }
        markers.append(Marker(
            rule: rule,
            line: position(of: node).line,
            position: position(of: Syntax(mark)),
            basis: MarkerBasis.of(node, position: position(of:)),
            path: paths.path(of: node, position: position(of:))
        ))
    }

    deinit {
        // Nothing to release: the collector holds only value types.
    }
}
