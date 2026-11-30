//
//  PlacementDraft.swift
//  SwiftStatsCoreTests
//
//  The decisions behind one placement case (`PlacementCase`): `RecordGen`'s
//  root drafts, which roots are test code, the twins added beside records,
//  the types declared, and the top-level code: its file, if any, and which
//  of that file's free lines are its statement lines.
//

/// A placement case, as decisions.
struct PlacementDraft: Sendable, Hashable {
    /// The roots, with their children.
    let drafts: [RecordDraft]
    /// Which roots, with everything nested in them, are test code: bit `i`
    /// is root `i`'s (a test at an even index, a test helper at an odd one).
    let testRoots: Int
    /// The twins added beside records.
    let twins: [TwinDraft]
    /// The types declared.
    let types: [TypeDraft]
    /// The file of the top-level code, plus one: 0 for none, else an index
    /// into `RecordGen.files`, plus one.
    let topLevelFile: Int
    /// Which of that file's free lines hold a top-level statement: bit `j`
    /// is the `j`th free line's.
    let statements: Int
}
