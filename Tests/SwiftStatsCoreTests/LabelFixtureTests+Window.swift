//
//  LabelFixtureTests+Window.swift
//  SwiftStatsCoreTests
//
//  The fix labels' windows (decision D8, 2026-12-08): every commit in each
//  labelled repository's label window, with its time, subject, body and
//  Swift file count, as `Scripts/fix-window.py` lists it, so fix patterns
//  can be measured on the whole window without git.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension LabelFixtureTests {
    /// One commit of a label window.
    struct WindowCommit: Decodable {
        let commit: String
        let time: Int
        let subject: String
        let body: String
        let swiftFiles: Int
    }

    /// A repository's label window.
    struct LabelWindow: Decodable {
        let commit: String
        let windowStart: String
        let packagePath: String
        let commits: [WindowCommit]
    }

    /// One labelled commit, as the window tests read it.
    private struct SampledCommit: Decodable {
        let commit: String
        let subject: String
        let matched: Bool
    }

    /// A repository's labels, as the window tests read them.
    private struct SampledLabels: Decodable {
        let repo: String
        let commit: String
        let windowStart: String
        let packagePath: String
        let windowCommitsTouchingSwift: Int
        let unmatchedSampled: String
        let commits: [SampledCommit]
    }

    /// The repositories whose windows are fixtures.
    private static let windowRepositories = ["SwiftInferProperties", "SwiftProjectLintRules"]
    /// How many commits `Scripts/label-sample.py` labels per repository.
    private static let sampleSize = 30

    /// The label window of repository `name`.
    static func window(_ name: String) throws -> LabelWindow {
        try load("FixLabels", "\(name).window")
    }

    /// The owner's checkout of the labelled repository `repo`.
    static func repository(of repo: String) -> URL {
        let folder = repo == "SwiftProjectLintRules" ? "SwiftProjectLint" : repo
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("xcode_projects").appendingPathComponent(folder)
    }

    @Test(
        "each repository's window lists the label window's commits, the labelled ones among them",
        arguments: windowRepositories
    )
    func labelWindow(_ name: String) throws {
        let labels: SampledLabels = try Self.load("FixLabels", name)
        let window = try Self.window(name)
        let start = try #require(ISO8601DateFormatter().date(from: labels.windowStart))

        #expect(window.commit == labels.commit)
        #expect(window.windowStart == labels.windowStart)
        #expect(window.packagePath == labels.packagePath)
        #expect(window.commits.count == labels.windowCommitsTouchingSwift)
        #expect(Set(window.commits.map(\.commit)).count == window.commits.count)
        #expect(window.commits.allSatisfy { $0.time >= Int(start.timeIntervalSince1970) })
        #expect(window.commits.allSatisfy { $0.swiftFiles >= 1 })
        let subjects = Dictionary(uniqueKeysWithValues: window.commits.map { ($0.commit, $0.subject) })
        for labelled in labels.commits {
            #expect(subjects[labelled.commit] == labelled.subject, "\(labelled.commit)")
        }
    }

    @Test(
        "each label sample's unmatched commits are every n-th unmatched window commit, in the window's order",
        arguments: windowRepositories
    )
    func labelSample(_ name: String) throws {
        let labels: SampledLabels = try Self.load("FixLabels", name)
        let window = try Self.window(name)
        let matched = Set(labels.commits.filter(\.matched).map(\.commit))
        let unmatched = window.commits.map(\.commit).filter { matched.contains($0) == false }
        // label-sample.py records the sample as "every <step> of <unmatched>".
        let words = labels.unmatchedSampled.split(separator: " ")
        let step = try #require(words.count == 4 ? Int(words[1]) : nil)

        #expect(words.last.flatMap { Int($0) } == unmatched.count)
        let room = Self.sampleSize - matched.count
        let sample = stride(from: 0, to: unmatched.count, by: step).prefix(room).map { unmatched[$0] }
        #expect(sample == labels.commits.filter { $0.matched == false }.map(\.commit))
    }

    @Test("window bodies are git's: trailers kept, and a final line break when the message has one")
    func windowBodies() throws {
        let lint = try Self.window("SwiftProjectLintRules").commits
        let infer = try Self.window("SwiftInferProperties").commits
        let report = try #require(lint.first { $0.commit.hasPrefix("d8a77bff86") })
        // A GitHub squash merge's message ends without a line break.
        let squash = try #require(infer.first { $0.commit.hasPrefix("f26e6aa468") })

        #expect(report.subject == "Add schemaVersion, tool, ruleIdentifier and kind to the JSON report")
        #expect(report.body.hasPrefix("The report now carries schemaVersion 1"))
        #expect(report.body.hasSuffix(".\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n"))
        #expect(squash.body.hasSuffix("\n\nCo-authored-by: Claude Opus 5 (1M context) <noreply@anthropic.com>"))
        #expect(lint.allSatisfy { $0.body.hasSuffix("\n") })
        #expect(infer.filter { $0.body.hasSuffix("\n") == false }.count == 2)
    }

    @Test(
        "each window commit's time, subject, body and Swift files match history's walk (SWIFTSTATS_LABEL_REPOS=1)",
        .enabled(if: ProcessInfo.processInfo.environment["SWIFTSTATS_LABEL_REPOS"] == "1"),
        arguments: windowRepositories
    )
    func walkAgrees(_ name: String) throws {
        let labels: SampledLabels = try Self.load("FixLabels", name)
        let window = try Self.window(name)
        let repository = Self.repository(of: labels.repo)
        guard GitReader.output(["cat-file", "-e", labels.commit], in: repository) != nil else {
            return
        }
        let walked = try GitHistoryWalk.commits(top: repository, commit: labels.commit, packagePath: labels.packagePath)
        let byHash = Dictionary(uniqueKeysWithValues: walked.map { ($0.hash, $0) })

        for listed in window.commits {
            let commit = try #require(byHash[listed.commit], "\(listed.commit)")
            #expect(commit.time == listed.time, "\(listed.commit)")
            #expect(commit.subject == listed.subject, "\(listed.commit)")
            #expect(commit.body == listed.body, "\(listed.commit)")
            let swift = commit.changes.filter { ($0.newPath ?? $0.oldPath)?.hasSuffix(".swift") == true }
            #expect(swift.count == listed.swiftFiles, "\(listed.commit)")
        }
    }
}
