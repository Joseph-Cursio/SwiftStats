//
//  CommitClassifier.swift
//  SwiftStatsCore
//
//  Classifies commits for history (PRD §7.13): sweeps, ignored commits, fixes,
//  reverts and the tests each commit changed.
//
//  A commit is a fix when its subject matches `history.fix_patterns`, its
//  body matches `history.fix_body_patterns` or the merge that brought it in
//  is called a fix, unless its subject matches
//  `history.fix_exclude_patterns` or its body matches
//  `history.fix_body_exclude_patterns`, and it isn't a sweep. A merge is
//  called a fix when the name of the branch it merged matches
//  `history.fix_branch_patterns` or its title, which stands for a subject,
//  matches `history.fix_patterns`, and neither matches
//  `history.fix_exclude_patterns`; a branch or title it doesn't have matches
//  nothing. Each list is matched against its own text only: the subject
//  patterns never read the body. The body is the message after the subject
//  as git gives it (`%b`): trailers such as `Co-Authored-By:` included,
//  usually ending in a line break, and empty when the message is only a
//  subject. An empty body is
//  matched like any text, so a body pattern that matches empty text (`\A`,
//  `.*`) matches every commit, and a body fix pattern like that makes
//  every commit that isn't excluded or a sweep a fix. Body patterns
//  compile with `.anchorsMatchLines`, so `^` and `$` match at the start and
//  end of each of its lines (`\A` and `\z` still anchor the whole body).
//  All patterns are case-insensitive.
//
//  A commit is a revert when its subject starts as `git revert` writes it
//  (`Revert "`), with `Revert ` or with the type `revert:`, or its body says
//  "This reverts commit".
//

import Foundation

/// Classifies commits.
struct CommitClassifier {
    /// The shortest abbreviated commit hash `.git-blame-ignore-revs` may list.
    private static let minimumHashLength = 7

    /// A subject whose type is `revert`: `revert:` or `revert(scope):`,
    /// either with a `!` before the colon.
    private static let revertType = #"^revert(\([^)]*\))?!?:"#

    /// How subject patterns compile.
    private static let subjectOptions: NSRegularExpression.Options = [.caseInsensitive]
    /// How body patterns compile: `^` and `$` match at each line.
    private static let bodyOptions: NSRegularExpression.Options = [.caseInsensitive, .anchorsMatchLines]

    /// Compiled subject fix patterns.
    private let fixPatterns: [NSRegularExpression]
    /// Compiled subject fix-exclusion patterns.
    private let excludePatterns: [NSRegularExpression]
    /// Compiled body fix patterns.
    private let bodyPatterns: [NSRegularExpression]
    /// Compiled body fix-exclusion patterns.
    private let bodyExcludePatterns: [NSRegularExpression]
    /// Compiled branch name fix patterns.
    private let branchPatterns: [NSRegularExpression]
    /// Ignored commits, lowercased, full or abbreviated.
    private let ignored: [String]
    /// The sweep threshold.
    private let bulkFiles: Int
    /// The first second of the window.
    private let windowStart: Int
    /// Where each file belongs.
    private let modules: ModuleMap

    /// A classifier for `options`, with `ignored` commits from
    /// `.git-blame-ignore-revs` added to the configured ones.
    init(options: HistoryOptions, ignored: [String], windowStart: Int, modules: ModuleMap) {
        fixPatterns = Self.compile(options.fixPatterns, Self.subjectOptions)
        excludePatterns = Self.compile(options.fixExcludePatterns, Self.subjectOptions)
        bodyPatterns = Self.compile(options.fixBodyPatterns, Self.bodyOptions)
        bodyExcludePatterns = Self.compile(options.fixBodyExcludePatterns, Self.bodyOptions)
        branchPatterns = Self.compile(options.fixBranchPatterns, Self.subjectOptions)
        self.ignored = (options.ignoreRevs + ignored).map { hash in hash.lowercased() }
        bulkFiles = options.bulkFiles
        self.windowStart = windowStart
        self.modules = modules
    }

    /// The hashes listed in `file`, the bytes of a `.git-blame-ignore-revs`.
    /// Only what comes before a line's comment is decoded, so a comment in
    /// another encoding spoils nothing.
    static func ignoreRevs(in file: Data) -> [String] {
        let lineBreaks = [UInt8(ascii: "\n"), UInt8(ascii: "\r")]
        return file.split(whereSeparator: lineBreaks.contains).compactMap { line in
            let content = String(bytes: line.prefix { $0 != UInt8(ascii: "#") }, encoding: .utf8) ?? ""
            let hash = content.trimmingCharacters(in: .whitespaces).lowercased()
            return hash.count >= minimumHashLength && hash.allSatisfy(\.isHexDigit) ? hash : nil
        }
    }

    /// The regular expressions among `patterns`, compiled with `options`;
    /// one that doesn't compile is left out.
    private static func compile(
        _ patterns: [String],
        _ options: NSRegularExpression.Options
    ) -> [NSRegularExpression] {
        patterns.compactMap { pattern in
            try? NSRegularExpression(pattern: pattern, options: options)
        }
    }

    /// Whether any of `patterns` matches `text`.
    private static func matches(_ patterns: [NSRegularExpression], _ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return patterns.contains { pattern in pattern.firstMatch(in: text, range: range) != nil }
    }

    /// Whether `commit` undoes another. Only the type `revert:` is read in
    /// any letter case: a sentence starting "revert" is often about
    /// something else.
    private static func isRevert(_ commit: HistoryCommit) -> Bool {
        commit.subject.hasPrefix("Revert ") || commit.subject.hasPrefix("Revert\"")
            || commit.subject.range(of: revertType, options: [.regularExpression, .caseInsensitive]) != nil
            || commit.body.contains("This reverts commit")
    }

    /// Whether `merge` is called a fix.
    private func isFix(_ merge: MergeCommit) -> Bool {
        let title = merge.title.isEmpty ? nil : merge.title
        let isNamedFix = merge.branch.map { Self.matches(branchPatterns, $0) } ?? false
        let isTitledFix = title.map { Self.matches(fixPatterns, $0) } ?? false
        return (isNamedFix || isTitledFix)
            && [merge.branch, title].compactMap(\.self).contains { Self.matches(excludePatterns, $0) } == false
    }

    /// The facts of `commit`.
    func facts(of commit: HistoryCommit) -> CommitFacts {
        var files = 0
        var testNames: Set<String> = []
        for change in commit.changes {
            let places = [change.oldPath, change.newPath].compactMap(\.self).compactMap { path in
                modules.place(path).map { (path, $0.isTest) }
            }
            if places.isEmpty == false {
                files += 1
            }
            for (path, isTest) in places where isTest {
                testNames.insert(TestNameMatcher.testName(of: path))
            }
        }
        let hash = commit.hash.lowercased()
        // Being named says more of a commit than its size does.
        var sweepReason: String?
        if ignored.contains(where: { hash.hasPrefix($0) }) {
            sweepReason = "ignored"
        } else if files > bulkFiles {
            sweepReason = "sweep"
        }
        return CommitFacts(
            time: commit.timeOrEpoch,
            inWindow: commit.timeOrEpoch >= windowStart,
            files: files,
            sweepReason: sweepReason,
            subjectMatchesFix: Self.matches(fixPatterns, commit.subject),
            bodyMatchesFix: Self.matches(bodyPatterns, commit.body),
            mergeMatchesFix: commit.merge.map(isFix) ?? false,
            merge: commit.merge?.hash,
            excludedSubject: Self.matches(excludePatterns, commit.subject),
            excludedBody: Self.matches(bodyExcludePatterns, commit.body),
            isRevertCommit: Self.isRevert(commit),
            testNames: testNames
        )
    }
}
