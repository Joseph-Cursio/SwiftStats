import SwiftSyntax

/// Finds the bodies of the functions with one name in a file.
final class FunctionFinder: SyntaxVisitor {
    /// A function's body.
    struct Body {
        /// Where what follows its opening brace starts, in bytes.
        let offset: Int
        /// How many spaces the function's line starts with.
        let indent: Int
    }

    /// The name.
    private let name: String
    /// The bodies found, in the order of the file.
    private(set) var bodies: [Body] = []

    /// A finder of the functions called `name`.
    init(_ name: String) {
        self.name = name
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.name.text == name, let body = node.body {
            let indent = node.leadingTrivia.pieces.last.map { piece in
                if case .spaces(let count) = piece {
                    return count
                }
                return 0
            }
            bodies.append(Body(offset: body.leftBrace.endPositionBeforeTrailingTrivia.utf8Offset, indent: indent ?? 0))
        }
        return .visitChildren
    }

    deinit {
        // Nothing to release.
    }
}
