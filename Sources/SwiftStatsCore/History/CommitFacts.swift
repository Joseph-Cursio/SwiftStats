//
//  CommitFacts.swift
//  SwiftStatsCore
//
//  What history needs to know about each commit besides its events: when
//  it was made, whether it is in the window, whether it is a sweep, a fix
//  (its subject, its body and its merge matched apart, against their own
//  patterns) or a revert, and which tests it changed.
//

/// One commit's classification.
struct CommitFacts: Sendable {
    /// Committer time, in seconds since 1970.
    let time: Int
    /// Whether it falls in the window.
    let inWindow: Bool
    /// The package's Swift files it changed.
    let files: Int
    /// Why it is a sweep (`sweep` or `ignored`); nil when it isn't.
    let sweepReason: String?
    /// Whether its subject matches one of `history.fix_patterns`.
    let subjectMatchesFix: Bool
    /// Whether its body matches one of `history.fix_body_patterns`.
    let bodyMatchesFix: Bool
    /// Whether the merge that brought it in is called a fix: its branch's
    /// name matches one of `history.fix_branch_patterns` or its title one of
    /// `history.fix_patterns`, and neither one of
    /// `history.fix_exclude_patterns`.
    let mergeMatchesFix: Bool
    /// The hash of the merge that brought it in; nil when none did.
    let merge: String?
    /// Whether its subject matches one of `history.fix_exclude_patterns`.
    let excludedSubject: Bool
    /// Whether its body matches one of `history.fix_body_exclude_patterns`.
    let excludedBody: Bool
    /// Whether it is a revert.
    let isRevertCommit: Bool
    /// The test names of the test files it changed.
    let testNames: Set<String>

    /// Whether it changed a test file.
    var changesTests: Bool {
        testNames.isEmpty == false
    }

    /// Whether it counts as a sweep.
    var isSweep: Bool {
        sweepReason != nil
    }

    /// Whether its own message says it is a fix: its subject matches one of
    /// the subject patterns, or its body one of the body patterns.
    var saysFix: Bool {
        subjectMatchesFix || bodyMatchesFix
    }

    /// Whether a fix pattern matches it, or the merge that brought it in.
    /// The report lists such commits in the window, with why each doesn't
    /// count when it doesn't.
    var matchesFix: Bool {
        saysFix || mergeMatchesFix
    }

    /// Whether an exclusion pattern matches it: its subject one of the
    /// subject exclusions, or its body one of the body exclusions.
    var isExcluded: Bool {
        excludedSubject || excludedBody
    }

    /// Whether it counts as a fix: a fix pattern matches it, no exclusion
    /// pattern does, and it isn't a sweep.
    var isFix: Bool {
        matchesFix && isExcluded == false && isSweep == false
    }

    /// Whether it counts as a revert.
    var isRevert: Bool {
        isRevertCommit && isSweep == false
    }

    /// Why a commit a fix pattern matches doesn't count as a fix, for the
    /// report's fix list: its sweep reason first, then `excluded-subject`,
    /// then `excluded-body`. Revert and sweep notes give `sweepReason`
    /// instead, since fix exclusions never stop a revert counting.
    var exclusion: String? {
        if let sweepReason {
            return sweepReason
        }
        if excludedSubject {
            return "excluded-subject"
        }
        return excludedBody ? "excluded-body" : nil
    }
}
