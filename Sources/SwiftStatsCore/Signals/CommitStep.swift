//
//  CommitStep.swift
//  SwiftStatsCore
//
//  What one commit did to the files divergent clones (PRD §8) asks about,
//  as their code on each side of it, by path: private functions of one name
//  in two files are told apart by the file.
//

/// Files before and after a commit that changed them.
struct CommitStep: Hashable, Sendable {
    /// No file.
    static let empty = Self(before: [:], after: [:])

    /// The files before the commit, by the path they had; one that the
    /// commit added, or that can't be read, is left out.
    var before: [String: FileCode]
    /// The files after the commit, by path; one that the commit removed, or
    /// that can't be read, is left out.
    var after: [String: FileCode]
}
