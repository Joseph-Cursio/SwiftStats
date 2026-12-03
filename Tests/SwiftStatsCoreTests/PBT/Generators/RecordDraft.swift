//
//  RecordDraft.swift
//  SwiftStatsCoreTests
//
//  One record of `RecordGen` as decisions: which declaration it is, its
//  body hash, its body lines (drawn apart from the hash since decision U7),
//  whether it goes on the line of the sibling before it, and its children,
//  each a draft too; a root also picks its file and whether it is
//  file-scoped. `RecordCase` lays the drafts out and builds the records, so
//  every shrunk draft still gives structurally valid records. A draft made
//  without body lines takes its hash's index for them, the pairing
//  `RecordGen` drew before U7, so the examples keep their layouts.
//

/// A record and its children, as decisions.
struct RecordDraft: Sendable, Hashable {
    /// The index of the record's file among `RecordGen.files` (a root's;
    /// a child takes its parent's file).
    let file: Int
    /// The index of the record's declaration among its depth's pool in
    /// `RecordGen.declarations`.
    let declaration: Int
    /// Whether a root is `private`, so its key carries ` @ <file>` (a
    /// child's is ignored: it takes its parent's key as its prefix).
    let isFileScoped: Bool
    /// The index of the record's body hash among `RecordGen.bodyHashes`.
    let hash: Int
    /// The index of the record's body lines among
    /// `RecordGen.bodyLineCounts`.
    let lines: Int
    /// Whether the record goes on the line of the sibling before it, when
    /// both fit on one line.
    let sharesLine: Bool
    /// The records nested in this one.
    let children: [Self]

    /// A draft of a nested record, which has no file or scope of its own,
    /// its body lines its hash's index.
    init(declaration: Int, hash: Int, sharesLine: Bool, children: [Self]) {
        self.init(declaration: declaration, hash: hash, lines: hash, sharesLine: sharesLine, children: children)
    }

    /// A draft of a nested record, which has no file or scope of its own.
    init(declaration: Int, hash: Int, lines: Int, sharesLine: Bool, children: [Self]) {
        self.init(
            file: 0,
            declaration: declaration,
            isFileScoped: false,
            hash: hash,
            lines: lines,
            sharesLine: sharesLine,
            children: children
        )
    }

    /// A draft with every decision given but its body lines, which are its
    /// hash's index.
    init(file: Int, declaration: Int, isFileScoped: Bool, hash: Int, sharesLine: Bool, children: [Self]) {
        self.init(
            file: file,
            declaration: declaration,
            isFileScoped: isFileScoped,
            hash: hash,
            lines: hash,
            sharesLine: sharesLine,
            children: children
        )
    }

    /// A draft with every decision given.
    init(
        file: Int,
        declaration: Int,
        isFileScoped: Bool,
        hash: Int,
        lines: Int,
        sharesLine: Bool,
        children: [Self]
    ) {
        self.file = file
        self.declaration = declaration
        self.isFileScoped = isFileScoped
        self.hash = hash
        self.lines = lines
        self.sharesLine = sharesLine
        self.children = children
    }
}
