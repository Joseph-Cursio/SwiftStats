//
//  SyntaxDraftExtensionHeads.swift
//  SwiftStatsCoreTests
//
//  The extension heads of a drafted package, read from its rendered files'
//  text, for the module model's self-test: the model's unresolved
//  extensions are none (`SyntaxDraftModel+Modules`' header), which holds
//  when no head is `extension A.B` with `A` a type the head's target
//  declares and `A.B` none of its held slots' paths (design §2.5, Spec
//  §2.2). Read line by line, with no use of the rendering's bookkeeping.
//

/// The extension heads of a draft's text.
enum SyntaxDraftExtensionHeads {
    /// One head: its target's name and the extended type as written.
    struct Head: Hashable {
        /// The target whose file holds it.
        let module: String
        /// The extended type as written, before any `:` or `{`.
        let extendedType: String
    }

    /// The text before a head's extended type.
    private static let keyword = "extension "

    /// Every extension head of `draft`'s files.
    static func heads(of draft: SyntaxModuleDraft) -> [Head] {
        draft.files.flatMap { module, files in
            files.flatMap { file in
                file.source.split(separator: "\n").compactMap { text -> Head? in
                    let line = text.drop { $0 == " " }
                    guard line.hasPrefix(Self.keyword) else {
                        return nil
                    }
                    let written = line.dropFirst(Self.keyword.count).prefix { ": {".contains($0) == false }
                    return Head(module: module, extendedType: String(written))
                }
            }
        }
    }

    /// The heads that could be unresolved extensions: their first part is
    /// a type their target declares, and the whole is none of its held
    /// slots' paths.
    static func unresolvable(_ heads: [Head], of draft: SyntaxModuleDraft) -> [Head] {
        let held = Array(draft.resolved.values)
        return heads.filter { head in
            let slots = held.filter { SyntaxModuleDraft.targetNames[$0.target] == head.module }
            let first = head.extendedType.split(separator: ".").first.map(String.init) ?? head.extendedType
            return slots.contains { $0.path == first } && slots.contains { $0.path == head.extendedType } == false
        }
    }
}
