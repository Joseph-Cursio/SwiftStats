//
//  FixDetectionPinTests.swift
//  SwiftStatsCoreTests
//
//  Fix detection on the labelled samples (PRD §7.13, §13; 2026-12-08).
//  Each label window (`<name>.window.json`) is classified
//  by the real `CommitClassifier`, subject and body, under the default
//  options and under the repository's `<name>.swiftstats.yml`. The counts,
//  the label tallies and the recall derived from them are pinned exactly.
//
//  These are in-sample regression pins, not bars. The 2026-12-03 labels
//  were read while the per-repository patterns were written, so they are a
//  spent design set: a pin says what the patterns do on it, not how well
//  they find fixes elsewhere. A pin moves when the regex engine, the
//  classifier, a config file or a fixture changes. No minimum recall or
//  precision is asserted until the owner labels the holdout drawn under the
//  patterns (`<name>.holdout.json`; PRD §7.13, §13). Its commits aren't
//  unseen: the patterns' authors read many of their messages, so only
//  commits after the window would be out of sample.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Fix detection on the labelled samples")
struct FixDetectionPinTests {
    /// One labelled commit, as the pins read it.
    private struct LabelledCommit: Decodable {
        let commit: String
        let matched: Bool
        let label: String?
    }

    /// A repository's labels, as the pins read them.
    private struct Labels: Decodable {
        let windowStart: String
        let unmatchedSampled: String
        let commits: [LabelledCommit]
    }

    /// How the counted commits compare with the 30 labels.
    struct Tally: Equatable, Sendable {
        /// Counted, and labelled `fix`.
        var truePositives = 0
        /// Counted, and labelled `not-fix`.
        var falsePositives = 0
        /// Not counted, and labelled `fix`.
        var falseNegatives = 0
        /// Not counted, and labelled `not-fix`.
        var trueNegatives = 0
    }

    /// What one set of options does on one repository's label window.
    struct Pin: Sendable, CustomTestStringConvertible {
        /// The labelled repository.
        let repo: String
        /// Whether the options are the repository's config file's, rather
        /// than the defaults.
        let configured: Bool
        /// Window commits a fix pattern matches, subject or body.
        let matched: Int
        /// Why the matched commits that don't count don't, by reason
        /// (`CommitFacts.exclusion`).
        let reasons: [String: Int]
        /// Window commits that count as fixes.
        let counted: Int
        /// The counted commits against the labels.
        let tally: Tally
        /// The window's fixes, estimated from the label design.
        let estimatedFixes: Double
        /// The post-stratified recall: the counted commits, times the
        /// share of the labelled counted ones that are fixes, over
        /// `estimatedFixes`. That share is the labels' own, not the
        /// eye-read precision of the unlabelled counted commits, so where
        /// every labelled counted commit is a fix it reads high.
        let recall: Double

        var testDescription: String {
            "\(repo), \(configured ? "its config" : "the defaults")"
        }
    }

    /// How close a derived figure must be to its pin.
    private static let tolerance = 0.001

    /// The pins. The windows don't say which merge brought a commit in, so
    /// the default rows are what the subject and body defaults count: more
    /// than `Docs/m3-results.md`'s fix detection table, made before a body
    /// saying `Fixes #12` counted, by 8 SwiftInferProperties commits. The
    /// config rows are what each
    /// repository's config counts: 33 and 98.
    static let pins = [
        Pin(
            repo: "SwiftInferProperties",
            configured: false,
            matched: 11,
            reasons: ["sweep": 1],
            counted: 10,
            tally: Tally(truePositives: 3, falsePositives: 0, falseNegatives: 13, trueNegatives: 14),
            estimatedFixes: 226.5185,
            recall: 0.0441
        ),
        Pin(
            repo: "SwiftProjectLintRules",
            configured: false,
            matched: 3,
            reasons: ["excluded-subject": 2],
            counted: 1,
            tally: Tally(truePositives: 1, falsePositives: 0, falseNegatives: 14, trueNegatives: 15),
            estimatedFixes: 101.5926,
            recall: 0.0098
        ),
        Pin(
            repo: "SwiftInferProperties",
            configured: true,
            matched: 34,
            reasons: ["sweep": 1],
            counted: 33,
            tally: Tally(truePositives: 8, falsePositives: 0, falseNegatives: 8, trueNegatives: 14),
            estimatedFixes: 226.5185,
            recall: 0.1457
        ),
        Pin(
            repo: "SwiftProjectLintRules",
            configured: true,
            matched: 101,
            reasons: ["excluded-subject": 2, "excluded-body": 1],
            counted: 98,
            tally: Tally(truePositives: 14, falsePositives: 1, falseNegatives: 1, trueNegatives: 14),
            estimatedFixes: 101.5926,
            recall: 0.9003
        )
    ]

    /// The facts of every commit of `window` under `options`, from a
    /// window starting at `windowStart`. Each commit changes as many Swift
    /// files under `Sources/Package/` as the fixture's `swiftFiles`, and
    /// the classifier places every one in a module, so a commit with more
    /// than `bulk_files` is a sweep: the fixture's count stands in for the
    /// scan's count of files a target compiles.
    static func facts(
        of window: LabelFixtureTests.LabelWindow,
        options: HistoryOptions,
        windowStart: Int
    ) -> [String: CommitFacts] {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: options, ignored: [], windowStart: windowStart, modules: modules)
        let pairs = window.commits.map { listed in
            let changes = (0..<listed.swiftFiles).map { index in
                let path = "Sources/Package/File\(index).swift"
                return FileChange(status: "M", oldPath: path, newPath: path, oldBlob: "a", newBlob: "b")
            }
            let commit = HistoryCommit(
                hash: listed.commit,
                time: listed.time,
                subject: listed.subject,
                body: listed.body,
                changes: changes
            )
            return (listed.commit, classifier.facts(of: commit))
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }

    /// The window's fixes, estimated as the label sample was drawn: every
    /// commit the default patterns matched was labelled (a census), and
    /// the unmatched ones every n-th, so the sample's fixes are scaled by
    /// all unmatched commits over those sampled.
    private static func estimatedFixes(_ labels: Labels) throws -> Double {
        let matchedFixes = labels.commits.filter { $0.matched && $0.label == "fix" }.count
        let sampled = labels.commits.filter { $0.matched == false }
        let sampledFixes = sampled.filter { $0.label == "fix" }.count
        // label-sample.py records the sample as "every <step> of <unmatched>".
        let unmatched = try #require(labels.unmatchedSampled.split(separator: " ").last.flatMap { Int($0) })
        return Double(matchedFixes) + Double(sampledFixes) * Double(unmatched) / Double(sampled.count)
    }

    @Test(
        "each option set's window count, label tally and post-stratified recall are pinned (in-sample, not bars)",
        arguments: pins
    )
    func pinned(_ pin: Pin) throws {
        let labels: Labels = try LabelFixtureTests.load("FixLabels", pin.repo)
        let window = try LabelFixtureTests.window(pin.repo)
        let options = pin.configured ? try FixPatternConfigTests.configuration(pin.repo).history : .standard
        let start = try #require(ISO8601DateFormatter().date(from: labels.windowStart))
        let facts = Self.facts(of: window, options: options, windowStart: Int(start.timeIntervalSince1970))
        let matched = facts.values.filter(\.matchesFix)
        let outside = facts.values.filter { $0.inWindow == false }
        let reasons = Dictionary(grouping: matched.compactMap(\.exclusion)) { $0 }.mapValues(\.count)
        let counted = facts.values.filter(\.isFix)

        #expect(facts.count == window.commits.count)
        #expect(outside.isEmpty)
        #expect(matched.count == pin.matched)
        #expect(reasons == pin.reasons)
        #expect(counted.count == pin.counted)

        var tally = Tally()
        for labelled in labels.commits {
            let found = try #require(facts[labelled.commit], "\(labelled.commit)")
            let fix = try #require(labelled.label, "\(labelled.commit) is unlabelled") == "fix"
            switch (found.isFix, fix) {
            case (true, true):
                tally.truePositives += 1
            case (true, false):
                tally.falsePositives += 1
            case (false, true):
                tally.falseNegatives += 1
            case (false, false):
                tally.trueNegatives += 1
            }
        }
        #expect(tally == pin.tally)

        // Post-stratified recall: the counted commits, times the share of
        // the labelled counted ones that are fixes, over the estimated fixes.
        let estimated = try Self.estimatedFixes(labels)
        let labelledCounted = tally.truePositives + tally.falsePositives
        try #require(labelledCounted > 0)
        let precision = Double(tally.truePositives) / Double(labelledCounted)
        #expect(abs(estimated - pin.estimatedFixes) < Self.tolerance)
        #expect(abs(Double(counted.count) * precision / estimated - pin.recall) < Self.tolerance)
    }

    @Test("a window commit over bulk_files Swift files is a sweep, as SwiftInferProperties' one matched sweep is")
    func sweep() throws {
        let window = try LabelFixtureTests.window("SwiftInferProperties")
        let facts = Self.facts(of: window, options: .standard, windowStart: 0)
        let sweeps = window.commits.filter { facts[$0.commit]?.isSweep == true }
        let overBulk = window.commits.filter { $0.swiftFiles > HistoryOptions.standard.bulkFiles }
        let listed = try #require(window.commits.first { $0.commit.hasPrefix("3477f68c38") })
        let found = try #require(facts[listed.commit])

        #expect(sweeps.map(\.commit) == overBulk.map(\.commit))
        #expect(sweeps.count == 13)
        #expect(listed.swiftFiles == 81)
        #expect(found.files == 81)
        #expect(found.isSweep && found.excludedSubject && found.matchesFix && !found.isFix)
        #expect(found.exclusion == "sweep")
    }
}
