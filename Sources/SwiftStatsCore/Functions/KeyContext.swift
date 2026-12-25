//
//  KeyContext.swift
//  SwiftStatsCore
//
//  Code that prefixes the keys of what it declares but is no record: a
//  stored property's initial value, an enum case's default value or a
//  declaration's attributes (`RecordScope`). The collector notes where each
//  is, so a type declared in one can be told from a type of the same name
//  in another (`SyntaxTypeJoin.LocalContexts`).
//

import SwiftSyntax

/// A context's key and place.
struct KeyContext: Hashable, Sendable {
    /// Its key, numbered when it repeats, as SwiftCodeMetrics writes it but
    /// for spacing.
    let key: String
    /// Its bytes in the parsed tree.
    let range: Range<Int>

    /// The context `node`, with the key `key`.
    init(key: String, node: Syntax) {
        self.key = key
        let start = node.positionAfterSkippingLeadingTrivia.utf8Offset
        range = start ..< max(start, node.endPositionBeforeTrailingTrivia.utf8Offset)
    }
}
