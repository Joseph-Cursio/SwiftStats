//
//  SyntaxModuleEdit.swift
//  SwiftStatsCoreTests
//
//  One edit of a drafted package (round 2's source metamorphics,
//  design-v2 §4.2, `SyntaxModuleEditGen`): the draft as drawn and the
//  names table it is rendered with before the edit (today's, but for a
//  name a rename re-spells in NFD, which is spelled in NFC before it), the
//  draft after the edit and the table it is rendered with then, and the
//  classes the edit's own branches produced. A refusal (a drawn edit that
//  would not keep the package's meaning, so isn't made) is a class of its
//  own.
//

import Testing

/// A drafted package and the same package after one edit.
struct SyntaxModuleEdit: Sendable, CustomTestStringConvertible {
    /// The draft as drawn.
    let draft: SyntaxModuleDraft
    /// The names `draft` is rendered with before the edit:
    /// `SyntaxModuleNames.standard`, but for a slot whose name a rename
    /// re-spells in NFD, which is spelled in NFC here.
    let before: SyntaxModuleNames
    /// The draft after the edit: a rename's is `draft` itself, a move's
    /// is `draft` with one top-level slot's file changed, an addition's is
    /// `draft` with fresh types, an import or a reference added, and a
    /// refused edit's is `draft`.
    let edited: SyntaxModuleDraft
    /// The names `edited` is rendered with: a rename's table, else (a
    /// move's, an addition's) `SyntaxModuleNames.standard`.
    let names: SyntaxModuleNames
    /// The classes the edit's own branches produced, refusals included,
    /// each once, sorted.
    let labels: [String]

    /// Both packages' files, readable, and the edit's classes.
    var testDescription: String {
        "edit: \(labels.joined(separator: "; "))\nbefore:\n\(draft.listing(names: before))\nafter:\n"
            + edited.listing(names: names)
    }
}
