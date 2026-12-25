//
//  UncountedErrors+AsyncLets.swift
//  SwiftStatsCore
//
//  The `async let`s whose errors the compiler's coverage doesn't see where
//  they are awaited (PRD §7.8).
//

import SwiftSyntax

extension UncountedErrors {
    /// The names that the `async let`s before `node` bind, in the blocks
    /// around it: awaiting one throws its error.
    static func asyncLets(before node: Syntax) -> Set<String> {
        var names: Set<String> = []
        var current = node
        while let parent = current.parent {
            if parent.is(CodeBlockItemListSyntax.self) {
                parent.children(viewMode: .sourceAccurate)
                    .prefix { $0.id != current.id }
                    .compactMap { $0.as(CodeBlockItemSyntax.self)?.item.as(VariableDeclSyntax.self) }
                    .filter { declared in declared.modifiers.contains { $0.name.tokenKind == .keyword(.async) } }
                    .flatMap(\.bindings)
                    .flatMap { $0.pattern.tokens(viewMode: .sourceAccurate) }
                    .forEach { token in
                        if case .identifier = token.tokenKind {
                            names.insert(CallSignature.name(of: token))
                        }
                    }
            }
            current = parent
        }
        return names
    }
}
