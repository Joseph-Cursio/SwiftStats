//
//  IfConfigBlocks.swift
//  coupling-probe
//
//  Where a file's `#if` blocks are (design erratum E15), read from its
//  tokens: a block starts at an `#if` that no other block holds and ends
//  with the `#endif` that closes it. A block that is never closed ends with
//  the file.
//

import SwiftSyntax

/// Finds a file's `#if` blocks.
enum IfConfigBlocks {
    /// The outermost blocks of `tree`, in source order, each as its first
    /// UTF-8 offset and the one after its last.
    static func ranges(in tree: SourceFileSyntax) -> [[Int]] {
        var found: [[Int]] = []
        var start = 0
        var depth = 0
        for token in tree.tokens(viewMode: .sourceAccurate) {
            if token.tokenKind == .poundIf {
                if depth == 0 {
                    start = token.positionAfterSkippingLeadingTrivia.utf8Offset
                }
                depth += 1
            } else if token.tokenKind == .poundEndif, depth > 0 {
                depth -= 1
                if depth == 0 {
                    found.append([start, token.endPositionBeforeTrailingTrivia.utf8Offset])
                }
            }
        }
        if depth > 0 {
            found.append([start, tree.endPosition.utf8Offset])
        }
        return found
    }
}
