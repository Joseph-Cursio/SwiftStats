//
//  MissingAttributes.swift
//  SwiftStatsCore
//
//  Takes out the attributes swift-syntax adds where a file doesn't parse
//  (issue 70). Given `let @Foo({ struct Crate {} }) x = 1`, whose attribute
//  belongs before the `let`, the parser keeps the attribute where it is, as
//  unexpected code, and puts a copy of it where it belongs, every token
//  marked missing. The copy's `Crate` is in no text, so walking it would
//  record the type twice. The copy has no width, so no position changes
//  without it.
//

import SwiftSyntax

/// Removes attribute lists that are in no source text.
final class MissingAttributes: SyntaxRewriter {
    /// `tree` without the attribute lists whose every token is missing.
    static func removed(from tree: SourceFileSyntax) -> SourceFileSyntax {
        // Only a file that doesn't parse has a missing token.
        guard tree.hasError else {
            return tree
        }
        return Self().rewrite(tree).as(SourceFileSyntax.self) ?? tree
    }

    override func visit(_ node: AttributeListSyntax) -> AttributeListSyntax {
        guard node.isEmpty || node.firstToken(viewMode: .sourceAccurate) != nil else {
            return []
        }
        return super.visit(node)
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
