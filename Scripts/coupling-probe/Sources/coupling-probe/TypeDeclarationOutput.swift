//
//  TypeDeclarationOutput.swift
//  coupling-probe
//
//  One struct, class, enum, protocol or actor declaration, read with the
//  probe's own SwiftSyntax code for the file-scope rule (design §10.2, T7;
//  PRD §7.5's `typeFile`: a type is file-scoped when it, or a type it is
//  declared in, is `private` or `fileprivate`). The raw facts are kept
//  beside the verdict, so the checker can read the rule differently.
//

/// A type declaration and its file-scope facts.
struct TypeDeclarationOutput: Encodable {
    /// The declaration's kind: `struct`, `class`, `enum`, `protocol` or `actor`.
    let kind: String
    /// The enclosing types and extensions, outermost first, then the type:
    /// a type by its name, an extension by its extended type as written.
    let components: [TypePathComponent]
    /// The components' names joined with `.`.
    let path: String
    /// The line and column of the declaration's first token (its
    /// attributes and modifiers included), in the tree without a byte order mark.
    let line: Int
    /// See `line`.
    let column: Int
    /// The access modifier the declaration writes, or nil.
    let access: String?
    /// Whether an enclosing type or extension writes `private` or `fileprivate`.
    let enclosedByFileScope: Bool
    /// Whether the declaration is inside a function, accessor or closure body.
    let isLocal: Bool
    /// The verdict: not local, and the type or an enclosing type or
    /// extension writes `private` or `fileprivate`.
    let fileScoped: Bool
}
