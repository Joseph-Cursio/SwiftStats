//
//  MarkdownTypeName.swift
//  SwiftStatsCore
//
//  How the Markdown reports name a type (M7, design §10.1; M7b, design
//  §8.5): M7's form, its target and path as one code span,
//  `module::typePath`, then its file when it is file-scoped. A syntax
//  type or a cross-check endpoint also says when it is an extension group
//  or local to a record, and an endpoint how many syntax types or USRs
//  share its key. The Build and index section's index types, the Coupling
//  (T0) section, the cross-check subsection and the diff's Types table all
//  name types here.
//

/// Names types in the Markdown reports.
enum MarkdownTypeName {
    /// A type by its target, path and file: `module::typePath` as one code
    /// span, then ` (file)` when it is file-scoped (`typeFile` neither nil
    /// nor empty).
    static func name(module: String, typePath: String, typeFile: String?) -> String {
        let file = typeFile.flatMap { $0.isEmpty ? nil : " (\($0))" } ?? ""
        return MarkdownCode.span("\(module)::\(typePath)") + file
    }

    /// An index type row's name.
    static func name(_ type: IndexTypeRow) -> String {
        name(module: type.module, typePath: type.typePath, typeFile: type.typeFile)
    }

    /// A syntax type's name, then whether it is an extension group or
    /// local to a record.
    static func name(_ identity: SyntaxTypeIdentity) -> String {
        name(module: identity.module, typePath: identity.typePath, typeFile: identity.typeFile)
            + group(identity.kindClass)
            + local(identity.localTo)
    }

    /// A cross-check endpoint's name, then whether it is an extension
    /// group, local to a record, or a key several types share.
    static func name(_ endpoint: CrossCheckEndpoint) -> String {
        let shared = endpoint.sharedBy.map { " (shared by \($0))" } ?? ""
        return name(module: endpoint.module, typePath: endpoint.typePath, typeFile: endpoint.typeFile)
            + group(endpoint.kindClass)
            + local(endpoint.localTo ?? "")
            + shared
    }

    /// ` (extension group)` for a group; nothing for a nominal type.
    private static func group(_ kindClass: SyntaxTypeIdentity.KindClass) -> String {
        kindClass == .group ? " (extension group)" : ""
    }

    /// ` (local to <key>)` for a local type's record key; nothing when
    /// empty.
    private static func local(_ key: String) -> String {
        key.isEmpty ? "" : " (local to \(MarkdownCode.span(key)))"
    }
}
