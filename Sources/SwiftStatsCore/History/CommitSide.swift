//
//  CommitSide.swift
//  SwiftStatsCore
//
//  One version of a commit's changed files: their function rows and the line
//  hashes of their functions.
//

/// One version of a commit's changed files: their rows and line hashes.
struct CommitSide {
    /// The rows of every changed file on this side.
    var rows: [FunctionRow] = []
    /// Their bodies' line hashes by `file + "\0" + key`.
    var lines: [String: [UInt64]] = [:]
    /// Every line's hash (`HistoryFile.fileLines`) by file.
    var fileLines: [String: [UInt64?]] = [:]
}
