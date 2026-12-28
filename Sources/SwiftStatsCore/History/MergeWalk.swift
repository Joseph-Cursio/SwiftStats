//
//  MergeWalk.swift
//  SwiftStatsCore
//
//  Which merge brought each commit in (PRD §7.13). The history walk leaves
//  merges out, since their changes are in the merged commits, but a merge
//  names the branch those came from. A commit belongs to the innermost
//  merge that brought it in: the pull request it was written for, also
//  when that went into another branch first. Merges that only keep a branch
//  up with its other copy or with the main line name no work of their own.
//

import Foundation

/// Finds the merge that brought each commit in.
enum MergeWalk {
    /// What is left to do, last first.
    private enum Step {
        /// Note the commit as brought in by the merge.
        case commit(String, merge: String?)
        /// Follow the first parents of the commit, brought in by the merge.
        case line(String, merge: String?)
    }

    /// The fields git prints for each merge: its hash, subject and body.
    private static let fieldCount = 3

    /// The merge that brought in each commit reachable from `commit`, by the
    /// commit's hash; the ones made on the main line itself have none.
    static func merges(top: URL, commit: String) throws -> [String: MergeCommit] {
        let messages = try messages(top: top, commit: commit)
        guard messages.isEmpty == false else {
            return [:]
        }
        let output = try GitReader.run(["--no-optional-locks", "rev-list", "--parents", commit, "--"], in: top)
        var parents: [String: [String]] = [:]
        var tip: String?
        for line in output.split(separator: UInt8(ascii: "\n")) {
            let hashes = GitReader.anyText(of: line).split(separator: " ").map(String.init)
            parents[hashes[0]] = Array(hashes.dropFirst())
            tip = tip ?? hashes[0]
        }
        guard let tip else {
            return [:]
        }
        let works = messages.mapValues(\.work)
        return origins(tip: tip, parents: parents, works: works).compactMapValues { messages[$0] }
    }

    /// The hash of the merge that brought in each commit reachable from
    /// `tip`, by the commit's hash. `parents` holds each commit's parents,
    /// the branch merged into first; one it doesn't hold, as in a shallow
    /// clone, ends its line. `works` holds whose work each merge brings in,
    /// a branch's when it holds none: more of the same line belongs to whatever
    /// brought that line in, and the main line's to no merge.
    ///
    /// Each line of first parents is taken oldest commit first, so what a
    /// merge's other parents reach that is still unseen is what it brought.
    static func origins(
        tip: String,
        parents: [String: [String]],
        works: [String: MergeCommit.Work]
    ) -> [String: String] {
        var origins: [String: String] = [:]
        var seen: Set<String> = []
        var steps = [Step.line(tip, merge: nil)]
        while let step = steps.popLast() {
            switch step {
            case let .commit(hash, merge):
                seen.insert(hash)
                origins[hash] = merge

            case let .line(start, merge):
                var next: String? = start
                while let hash = next, seen.contains(hash) == false, let own = parents[hash] {
                    steps.append(.commit(hash, merge: merge))
                    let origin: String? = switch works[hash] ?? .branch {
                    case .branch:
                        hash

                    case .sameLine:
                        merge

                    case .mainLine:
                        nil
                    }
                    steps += own.dropFirst().reversed().map { .line($0, merge: origin) }
                    next = own.first
                }
            }
        }
        return origins
    }

    /// Every merge reachable from `commit`, by its hash.
    private static func messages(top: URL, commit: String) throws -> [String: MergeCommit] {
        let arguments = [
            "--no-optional-locks", "log", commit, "--merges", "--no-patch", "-z", "--no-show-signature", "--no-color",
            "--no-mailmap", GitReader.utf8Messages, "--format=tformat:%H%x00%s%x00%b", "--"
        ]
        // Git ends each field with a NUL, which no message can hold.
        let fields = try GitReader.run(arguments, in: top)
            .split(separator: 0, omittingEmptySubsequences: false)
            .dropLast()
            .map(GitReader.anyText(of:))
        guard fields.count.isMultiple(of: fieldCount) else {
            throw ScanError.commandFailed("git log --merges", -1, "unexpected output: \(fields.count) fields")
        }
        let merges = stride(from: 0, to: fields.count, by: fieldCount).map { start in
            MergeCommit(hash: fields[start], subject: fields[start + 1], body: fields[start + fieldCount - 1])
        }
        return Dictionary(merges.map { ($0.hash, $0) }) { first, _ in first }
    }
}
