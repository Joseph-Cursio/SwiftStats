//
//  LabelFixtureTests+Holdout.swift
//  SwiftStatsCoreTests
//
//  The fix patterns' holdout sheets (PRD §7.13, §13; 2026-12-08):
//  `Tests/Fixtures/FixLabels/<name>.holdout.json`, written by
//  `Scripts/fix-holdout.py` with empty labels for the owner to fill. The
//  per-repository patterns were written while reading the 30 labels, so a
//  sheet draws the window commits the owner hasn't labelled: every one the
//  config counts, and every one it doesn't, or a systematic sample of
//  them, shuffled so nothing shows which stratum a commit is in. (The
//  patterns' authors read many of their messages by eye; the owner's
//  labels replace those reads.) The first 20 are listed again in
//  `<name>.holdout-second.json` for a second labeller, with no first labels
//  in it and no second ones in the first sheet.
//
//  The checks hold whether or not the sheet is labelled. Each sheet is tied
//  to its config file by the file's SHA-256, so changing the patterns
//  without drawing a fresh holdout fails here. The strata are rederived
//  with the product's `CommitClassifier`, not read from the script, so a
//  sheet the script drew with Python's `re` passes only if ICU classifies
//  every window commit the same way.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension LabelFixtureTests {
    /// One commit of a holdout sheet.
    struct HoldoutCommit: Decodable {
        let commit: String
        let subject: String
        let label: String?
        let note: String
        let secondLabeller: Bool
    }

    /// One commit of a second-labeller sheet.
    struct SecondCommit: Decodable {
        let commit: String
        let subject: String
        let label: String?
        let note: String
    }

    /// A repository's second-labeller sheet.
    struct SecondHoldout: Decodable {
        let repo: String
        let packagePath: String
        let commit: String
        let config: String
        let configSHA256: String
        let seed: String
        let fixDefinition: String
        let firstSheet: String
        let instructions: String
        let commits: [SecondCommit]
    }

    /// How one stratum of a holdout was drawn.
    struct HoldoutStratum: Decodable {
        let name: String
        let rule: String
        /// The stratum's commits in the window.
        let size: Int
        /// The ones the sheet lists.
        let listed: Int
        /// The sheet lists every `step`-th of them, in window order...
        let step: Int
        /// ...from the one at this index.
        let offset: Int
    }

    /// A repository's holdout sheet.
    struct Holdout: Decodable {
        let repo: String
        let packagePath: String
        let commit: String
        let windowStart: String
        let windowCommits: Int
        let labelledBefore: Int
        let config: String
        let configSHA256: String
        let seed: String
        let fixDefinition: String
        let secondSheet: String
        let instructions: String
        let strata: [HoldoutStratum]
        let commits: [HoldoutCommit]
    }

    /// A labelled commit, as the holdout tests read it.
    private struct EarlierLabel: Decodable {
        let commit: String
    }

    /// A repository's earlier labels, as the holdout tests read them.
    private struct EarlierLabels: Decodable {
        let repo: String
        let commits: [EarlierLabel]
    }

    /// The step SwiftInferProperties' uncounted stratum is sampled at:
    /// its 381 commits over a target of about 80, rounded.
    private static let inferPropertiesStep = 5
    /// The repositories with a holdout sheet, and the step each one's
    /// uncounted stratum is sampled at (1: listed whole).
    private static let holdoutSteps = ["SwiftInferProperties": inferPropertiesStep, "SwiftProjectLintRules": 1]
    /// The radix of a hex digest.
    private static let hexadecimal = 16
    /// The commits per sheet flagged for a second labeller.
    private static let secondLabellerCount = 20
    /// The owner's fix definition (2026-12-08), which the labels follow: their
    /// words, with a capital starting them.
    private static let fixDefinition = "A fix corrects wrong behaviour, output, build or findings. "
        + "BOTH of these count as fixes: (a) a commit correcting tool output text that was false "
        + "(\"Stop claiming the kit verifies\u{2026}\"); (b) a commit mixing a refactor with a fix. "
        + "Excluded: new rules/features, refactors, performance work, measurement, docs-only text, lint cleanups."

    /// Repository `name`'s holdout sheet.
    static func holdout(_ name: String) throws -> Holdout {
        try load("FixLabels", "\(name).holdout")
    }

    /// Repository `name`'s second-labeller sheet.
    static func secondHoldout(_ name: String) throws -> SecondHoldout {
        try load("FixLabels", "\(name).holdout-second")
    }

    /// The lowercase hex SHA-256 of `text`'s UTF-8.
    private static func digest(_ text: String) -> String {
        ContentHash.sha256(Data(text.utf8))
    }

    /// The hex number `hex`, modulo `divisor`.
    private static func remainder(of hex: String, dividedBy divisor: Int) -> Int {
        hex.reduce(0) { value, digit in (value * hexadecimal + (digit.hexDigitValue ?? 0)) % divisor }
    }

    @Test(
        "each holdout sheet lists unlabelled window commits once, tied to the current config file by its hash",
        arguments: holdoutSteps.keys.sorted()
    )
    func holdoutSheet(_ name: String) throws {
        let holdout = try Self.holdout(name)
        let labels: EarlierLabels = try Self.load("FixLabels", name)
        let window = try Self.window(name)
        let config = Self.fixtures.appendingPathComponent("FixLabels").appendingPathComponent("\(name).swiftstats.yml")
        let subjects = Dictionary(uniqueKeysWithValues: window.commits.map { ($0.commit, $0.subject) })
        let labelled = Set(labels.commits.map(\.commit))
        let flagged = min(Self.secondLabellerCount, holdout.commits.count)

        #expect(holdout.repo == labels.repo)
        #expect(holdout.commit == window.commit)
        #expect(holdout.windowStart == window.windowStart)
        #expect(holdout.packagePath == window.packagePath)
        #expect(holdout.windowCommits == window.commits.count)
        #expect(holdout.labelledBefore == labelled.count)
        #expect(holdout.config == "\(name).swiftstats.yml")
        #expect(
            holdout.configSHA256 == ContentHash.sha256(ofFileAt: config),
            "the config changed after the holdout was drawn: draw a fresh one"
        )
        #expect(holdout.fixDefinition == Self.fixDefinition)
        #expect(holdout.commits.isEmpty == false)
        #expect(Set(holdout.commits.map(\.commit)).count == holdout.commits.count)
        #expect(holdout.strata.map(\.listed).reduce(0, +) == holdout.commits.count)
        for listed in holdout.commits {
            #expect(subjects[listed.commit] == listed.subject, "\(listed.commit) is not in the window as listed")
            #expect(labelled.contains(listed.commit) == false, "\(listed.commit) was labelled before")
            #expect([nil, "fix", "not-fix"].contains(listed.label), "\(listed.commit)")
        }
        let leadingFlagged = holdout.commits.prefix(flagged).allSatisfy(\.secondLabeller)
        #expect(leadingFlagged)
        #expect(holdout.commits.dropFirst(flagged).allSatisfy { $0.secondLabeller == false })
    }

    @Test(
        "each second-labeller sheet lists the holdout's flagged commits in its order, under the same config",
        arguments: holdoutSteps.keys.sorted()
    )
    func holdoutSecondSheet(_ name: String) throws {
        let holdout = try Self.holdout(name)
        let second = try Self.secondHoldout(name)
        let flagged = holdout.commits.filter(\.secondLabeller)

        #expect(holdout.secondSheet == "\(name).holdout-second.json")
        #expect(second.firstSheet == "\(name).holdout.json")
        let header = [second.repo, second.packagePath, second.commit, second.config, second.configSHA256]
        #expect(header == [holdout.repo, holdout.packagePath, holdout.commit, holdout.config, holdout.configSHA256])
        #expect(second.seed == holdout.seed)
        #expect(second.fixDefinition == Self.fixDefinition)
        #expect(second.commits.map(\.commit) == flagged.map(\.commit))
        #expect(second.commits.map(\.subject) == flagged.map(\.subject))
        for listed in second.commits {
            #expect([nil, "fix", "not-fix"].contains(listed.label), "\(listed.commit)")
        }
    }

    @Test(
        "each holdout's strata are what the classifier draws from the window under the config, shuffled by the seed",
        arguments: holdoutSteps.keys.sorted()
    )
    func holdoutStrata(_ name: String) throws {
        let holdout = try Self.holdout(name)
        let labels: EarlierLabels = try Self.load("FixLabels", name)
        let window = try Self.window(name)
        let options = try FixPatternConfigTests.configuration(name).history
        let start = try #require(ISO8601DateFormatter().date(from: window.windowStart))
        let facts = FixDetectionPinTests.facts(
            of: window,
            options: options,
            windowStart: Int(start.timeIntervalSince1970)
        )
        let labelled = Set(labels.commits.map(\.commit))
        let pool = window.commits.map(\.commit).filter { labelled.contains($0) == false }
        let counted = pool.filter { facts[$0]?.isFix == true }
        let uncounted = pool.filter { facts[$0]?.isFix == false }
        try #require(holdout.strata.map(\.name) == ["counted", "uncounted"])
        let (whole, sampled) = (holdout.strata[0], holdout.strata[1])
        let step = try #require(Self.holdoutSteps[name])
        // Never 0, where label-sample.py's every-n-th sample started.
        let seeded = Self.digest("\(holdout.seed)\noffset")
        let offset = step > 1 ? 1 + Self.remainder(of: seeded, dividedBy: step - 1) : 0
        let sample = stride(from: offset, to: uncounted.count, by: step).map { uncounted[$0] }

        #expect(counted.count + uncounted.count == pool.count)
        let census: [Int] = [counted.count, counted.count, 1, 0]
        let systematic: [Int] = [uncounted.count, sample.count, step, offset]
        #expect([whole.size, whole.listed, whole.step, whole.offset] == census)
        #expect([sampled.size, sampled.listed, sampled.step, sampled.offset] == systematic)
        let drawn = counted + sample
        let key = Dictionary(uniqueKeysWithValues: drawn.map { ($0, Self.digest("\(holdout.seed)\n\($0)")) })
        let shuffled = drawn.sorted { (key[$0] ?? "") < (key[$1] ?? "") }
        #expect(holdout.commits.map(\.commit) == shuffled)
    }

    @Test("the holdouts list 25 + 76 of SwiftInferProperties' 25 + 381 commits, all 83 + 84 of SwiftProjectLintRules'")
    func holdoutSizes() throws {
        let infer = try Self.holdout("SwiftInferProperties")
        let lint = try Self.holdout("SwiftProjectLintRules")

        #expect(infer.strata.map(\.size) == [25, 381])
        #expect(infer.strata.map(\.listed) == [25, 76])
        #expect(lint.strata.map(\.size) == [83, 84])
        #expect(lint.strata.map(\.listed) == [83, 84])
        #expect(infer.commits.count + lint.commits.count == 268)
    }
}
