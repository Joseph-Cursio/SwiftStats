//
//  ThrowingGetters.swift
//  SwiftStatsCore
//
//  The names of a package's properties whose getter can throw, a protocol's
//  among them (PRD §7.8, issue 65). The compiler's coverage doesn't see the
//  error of one, so a crash marker after a read of one under a `try` may
//  not have run (`UncountedErrors`).
//

import SwiftSyntax

/// Finds the properties whose getter can throw.
final class ThrowingGetters: SyntaxVisitor {
    /// Their names, without backticks.
    private var names: Set<String> = []

    /// The names of those that `files` declare.
    static func names(in files: [ParsedFile]) -> Set<String> {
        let finder = ThrowingGetters(viewMode: .sourceAccurate)
        for file in files {
            finder.walk(file.tree)
        }
        return finder.names
    }

    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        // accessor < list < block < binding
        if node.effectSpecifiers?.throwsClause != nil,
           let binding = node.parent?.parent?.parent?.as(PatternBindingSyntax.self),
           let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier {
            names.insert(CallSignature.name(of: name))
        }
        return .visitChildren
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
