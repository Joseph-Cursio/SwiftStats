//
//  EndingRun.swift
//  SwiftStatsCoreTests
//
//  One hunk of P4.8's diff as decisions (design §4.2): how many unchanged
//  lines lie between it and the hunk before it (or the file's start),
//  how many of the file's lines it removes, and how many it adds.
//  `EndingCase` places it on a real file's lines.
//

/// One hunk of P4.8's diff as decisions.
struct EndingRun: Hashable, Sendable {
    /// The unchanged lines before the hunk, after the previous hunk's
    /// lines or from the file's start.
    let gap: Int
    /// How many of the file's lines the hunk removes.
    let removed: Int
    /// How many lines the hunk adds.
    let added: Int
}
