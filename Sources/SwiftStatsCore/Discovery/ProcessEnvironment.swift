//
//  ProcessEnvironment.swift
//  SwiftStatsCore
//
//  How a command's environment differs from this process's: variables
//  removed (git runs without the ones that change how it reads pathspecs,
//  and for the mutation collector's copy without the ones that name a
//  repository, M6) and variables added.
//

import Foundation

/// The changes a command's environment makes to this process's.
struct ProcessEnvironment {
    /// This process's environment, unchanged.
    static let inherited = Self(added: [:], removed: [])

    /// The variables added, each replacing any of its name.
    let added: [String: String]
    /// The names of the variables removed.
    let removed: Set<String>

    /// Whether it changes `base`: it adds a variable, or removes one that
    /// is there. A command whose environment doesn't change is given none,
    /// so it inherits this process's byte for byte; Foundation writes one
    /// it is given with each accent apart from its letter.
    func changes(_ base: [String: String]) -> Bool {
        added.isEmpty == false || removed.contains { base[$0] != nil }
    }

    /// The whole environment: `base` without `removed`, with `added`.
    func applied(to base: [String: String]) -> [String: String] {
        base.filter { removed.contains($0.key) == false }.merging(added) { $1 }
    }
}
