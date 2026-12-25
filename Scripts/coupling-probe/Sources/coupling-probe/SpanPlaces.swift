//
//  SpanPlaces.swift
//  coupling-probe
//
//  Makes spans from a tree's nodes and offsets. The compiler counts a byte
//  order mark's 3 bytes in line 1's columns, so they are added there.
//

import SwiftSyntax

/// Turns places in one tree into `Span`s.
struct SpanPlaces {
    /// The tree's lines.
    private let lines: LineTable
    /// What line 1's columns are short of.
    private let shift: Int

    /// The places of `tree`, whose file starts with a byte order mark when
    /// `byteOrderMark` is true.
    init(tree: SourceFileSyntax, byteOrderMark: Bool) {
        lines = LineTable(bytes: tree.syntaxTextBytes)
        shift = byteOrderMark ? SourceFile.byteOrderMark.count : 0
    }

    /// The line and column of `position`.
    private func place(_ position: AbsolutePosition) -> SitePosition {
        let found = lines.position(ofOffset: position.utf8Offset)
        return found.line == 1 ? SitePosition(line: 1, column: found.column + shift) : found
    }

    /// Where the first token of `node` starts.
    func start(of node: some SyntaxProtocol) -> SitePosition {
        place(node.positionAfterSkippingLeadingTrivia)
    }

    /// A span from the first token of `node` to its last.
    func span(_ kind: SpanKind, _ node: some SyntaxProtocol) -> Span {
        Span(kind: kind, start: start(of: node), end: place(node.endPositionBeforeTrailingTrivia))
    }

    /// A span between two offsets.
    func span(_ kind: SpanKind, from start: AbsolutePosition, to end: AbsolutePosition) -> Span {
        Span(kind: kind, start: place(start), end: place(end))
    }
}
