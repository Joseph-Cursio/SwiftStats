//
//  FileOutput.swift
//  coupling-probe
//
//  One file of a target, in the probe's order: whether it read, whether it
//  starts with a byte order mark, how many records SwiftCodeMetrics gave
//  it, and its type declarations with their file-scope facts.
//

/// A file's facts.
struct FileOutput: Encodable {
    /// The path relative to the package root, in NFC.
    let path: String
    /// Whether the file read and decoded as UTF-8.
    let decoded: Bool
    /// Whether it starts with a byte order mark.
    let byteOrderMark: Bool
    /// The number of function records the per-file loop counted.
    let records: Int
    /// Every type declaration in the file, in source order.
    let typeDeclarations: [TypeDeclarationOutput]
}
