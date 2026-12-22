//
//  AbsentAttributes.swift
//  coupling-probe
//
//  Takes out the attributes that aren't in the text. Where a file has one
//  in the wrong place (`let @Foo({ struct Crate {} }) x = 1`), swift-syntax
//  keeps it there as unexpected code and supposes a copy in the right
//  place, whose `@` is missing, so its types would be read twice.
//

import SwiftSyntax

/// Removes each attribute whose `@` is missing.
final class AbsentAttributes: SyntaxRewriter {
    override func visit(_ node: AttributeListSyntax) -> AttributeListSyntax {
        let present = node.filter { element in
            element.as(AttributeSyntax.self)?.atSign.presence != .missing
        }
        return super.visit(present.count == node.count ? node : present)
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
