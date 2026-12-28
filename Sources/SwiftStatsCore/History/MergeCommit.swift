//
//  MergeCommit.swift
//  SwiftStatsCore
//
//  The merge that brought a commit in, and what its message says of the
//  commits it brought (PRD §7.13): the name of their branch, and a title.
//

import Foundation

/// A merge commit, as its message describes it.
struct MergeCommit: Hashable, Sendable {
    /// Whose work a merge brings in.
    enum Work: Hashable, Sendable {
        /// That of the branch it names, or of whatever it merged: one piece.
        case branch
        /// More of the line it was made on, which `git pull` merges when
        /// both ends have new commits.
        case sameLine
        /// The main line's, which a branch takes in to keep up, or which one
        /// long-lived branch hands to another: many pieces.
        case mainLine
    }

    /// The names of the branch a package is released from.
    private static let trunks: Set<String> = ["main", "master", "trunk"]
    /// The names of the branch that gathers work for the next release.
    private static let gatherers: Set<String> = ["develop", "development", "dev"]
    /// The subjects git and the hosting sites give a merge, each with the
    /// branch it brought in: GitHub's, whose branch comes after its owner,
    /// git's own for a remote's branch, which comes after the remote, and
    /// git's own for a local one, which GitLab uses too, and GitHub when it
    /// syncs a fork, with the owner and a colon before the branch.
    private static let subjects = [
        #"^Merge pull request #\d+ from [^/\s]+/(\S+)"#,
        #"^Merge remote-tracking branch '[^/']+/([^']+)'"#,
        #"^Merge branch '(?:[^':]+:)?([^']+)'"#
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    /// The merge's hash.
    let hash: String
    /// The branch it brought in, or nil when its subject names none.
    let branch: String?
    /// What it was called: the first line of the body when the subject
    /// names a branch, where GitHub and GitLab put the pull request's
    /// title, else the subject itself. Empty when there is none.
    let title: String
    /// Whose work it brings in. A pull request brings in one piece, also
    /// from a fork's main branch, unless it hands over a gathering branch.
    let work: Work

    /// The merge `hash`, whose message is `subject` and `body`.
    init(hash: String, subject: String, body: String) {
        self.hash = hash
        branch = Self.branch(in: subject)
        if branch == nil {
            title = subject
        } else {
            let first = body.split(whereSeparator: \.isNewline).first
            title = first?.trimmingCharacters(in: .whitespaces) ?? ""
        }
        work = Self.work(of: branch, subject: subject)
    }

    /// Whose work a merge of `branch` brings in, by its `subject`.
    private static func work(of branch: String?, subject: String) -> Work {
        guard let branch else {
            return .branch
        }
        let isLongLived = trunks.contains(branch) || gatherers.contains(branch)
        if subject.hasPrefix("Merge pull request ") {
            // Its target isn't named, and a fork's main branch is common.
            return gatherers.contains(branch) ? .mainLine : .branch
        }
        let target = subject.range(of: " into ", options: .backwards).map { subject[$0.upperBound...] }
        if let target, target == branch {
            return .sameLine
        }
        // GitLab quotes the branch it merged into, and git doesn't: a merge
        // request into a branch of the same name comes from a fork.
        return isLongLived && target != "'\(branch)'" ? .mainLine : .branch
    }

    /// The branch `subject` says was merged, or nil when it names none.
    private static func branch(in subject: String) -> String? {
        let whole = NSRange(subject.startIndex..., in: subject)
        for pattern in subjects {
            if let match = pattern.firstMatch(in: subject, range: whole),
               let range = Range(match.range(at: 1), in: subject) {
                return String(subject[range])
            }
        }
        return nil
    }
}
