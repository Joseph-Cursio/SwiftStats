//
//  FixPatternConfigTests.swift
//  SwiftStatsCoreTests
//
//  The per-repository fix patterns (the owner's decisions of 2026-12-08,
//  PRD §7.13 and v0.2.19):
//  `Tests/Fixtures/FixLabels/<name>.swiftstats.yml`, passed to a scan with
//  `--config`. Each file is loaded as a scan loads it, and its lists are
//  compared with the exact patterns, so a YAML quoting slip that still
//  compiles to a different regular expression fails here. The files are
//  provisional: their numbers are in-sample until a holdout is labelled.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Per-repository fix patterns")
struct FixPatternConfigTests {
    /// The `history:` lists one config file sets.
    struct Lists {
        let fix: [String]
        let exclude: [String]
        let body: [String]
        let bodyExclude: [String]
    }

    /// SwiftInferProperties: its config's subject patterns (the defaults
    /// and three more) with the default exclusions, and a `Fixes #N` body
    /// line.
    static let inferProperties = Lists(
        fix: [
            #"^(fix|fixes|fixed)\b"#,
            #"\bbug\b"#,
            #"\bregression\b"#,
            #"^hotfix\b"#,
            #"^(stop|never|do not|don't)\b"#,
            #"\b(stops|stopped|again|wrong|broke|broken|crash\w*|uncompilable)\b"#,
            #"\b(cannot|can't|could not|couldn't) compile\b|\bnever (compiled|got|carried)\b"#
        ],
        exclude: HistoryOptions.defaultFixExcludePatterns,
        body: [#"^fixes #\d+"#],
        bodyExclude: []
    )

    /// SwiftProjectLintRules: its config's subject patterns and
    /// exclusions, its body patterns, and one body exclusion.
    static let projectLintRules = Lists(
        fix: [
            #"^(fix|fixes|fixed)\b"#,
            #"\bbug\b"#,
            #"\bregression\b"#,
            #"^hotfix\b"#,
            #"^stop (reporting|asking|claiming|calling|judging|telling|"#
                + #"reading|flagging|treating|seeding|withholding)\b"#,
            #"\b(is|are) not (an?|the)\b"#,
            #"\bonly (when|where|if)\b"#,
            #"\b(at all|either spelling)\b"#,
            #"^(exempt|skip|decline)\b|: (exempt|skip|stop)\b|\bexempt\b"#,
            #"^(report|check|read|count) only\b|: (report|check|read|count) only\b"#,
            #"\b(actually|already)\b"#,
            #", not (an?|the)\b"#,
            #"(?-i:^(?!Add\b)[A-Z][\w'-]*(?: [A-Z#@][\w'-]*)*(?: \d+)?: )"#,
            #"\bthrough a typealias\b"#,
            #"^read\b.*\b(through|as)\b"#
        ],
        exclude: [#"\b(swiftlint|lint|violations?)\b"#, #"\bwarnings\b"#, #"^(style|chore)(\(.*\))?:"#],
        body: [
            #"^(fixes|closes) #\d+"#,
            #"\bhash[- ]seed\b|\bhash order\b"#,
            #"\b(was|were) (reported|flagged) (as|because)\b"#,
            #"\b(was|were) (a |all )?false positives?\b"#,
            #"\breported the wrong\b|\bwrong findings?\b"#,
            #"\bstayed silent\b|\bnever reported\b|\bwent unreported\b|\breported by nothing\b"#
        ],
        bodyExclude: [#"^no behaviou?r changes?\b"#]
    )

    /// The labelled repositories, with the lists each one's file sets.
    static let configs: [(String, Lists)] = [
        ("SwiftInferProperties", inferProperties),
        ("SwiftProjectLintRules", projectLintRules)
    ]

    /// The fix labels' fixtures directory.
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
        .appendingPathComponent("FixLabels")

    /// Repository `name`'s config file, loaded as `scan --config` loads it.
    static func configuration(_ name: String) throws -> SwiftStatsConfiguration {
        let file = folder.appendingPathComponent("\(name).swiftstats.yml")
        return try SwiftStatsConfiguration.load(file, root: folder)
    }

    /// The facts of window commit `prefix` of repository `name` under
    /// `options`, as the classifier sees it with no compiled target (so
    /// it is never a sweep).
    private static func facts(_ name: String, _ prefix: String, options: HistoryOptions) throws -> CommitFacts {
        let window = try LabelFixtureTests.window(name)
        let commit = try #require(window.commits.first { $0.commit.hasPrefix(prefix) })
        return facts(subject: commit.subject, body: commit.body, options: options)
    }

    /// The facts of a commit with `subject` and `body` under `options`.
    private static func facts(subject: String, body: String, options: HistoryOptions) -> CommitFacts {
        let modules = ModuleMap(targets: [], anchorTree: [], excluded: [])
        let classifier = CommitClassifier(options: options, ignored: [], windowStart: 0, modules: modules)
        return classifier.facts(of: HistoryCommit(hash: "1111111", time: 1, subject: subject, body: body, changes: []))
    }

    /// `options` with no body patterns or body exclusions.
    private static func subjectOnly(_ options: HistoryOptions) -> HistoryOptions {
        HistoryOptions(
            windowDays: options.windowDays,
            fixPatterns: options.fixPatterns,
            fixExcludePatterns: options.fixExcludePatterns,
            fixBodyPatterns: [],
            fixBodyExcludePatterns: [],
            fixBranchPatterns: options.fixBranchPatterns,
            repeatWindowDays: options.repeatWindowDays,
            halfLifeDays: options.halfLifeDays,
            bulkFiles: options.bulkFiles,
            ignoreRevs: options.ignoreRevs,
            couplingMinSupport: options.couplingMinSupport
        )
    }

    @Test("each file sets exactly its fix lists, and every other option is the default", arguments: configs.map(\.0))
    func lists(_ name: String) throws {
        let lists = try #require(Self.configs.first { $0.0 == name }?.1)
        let configuration = try Self.configuration(name)
        let history = configuration.history
        let standard = HistoryOptions.standard

        #expect(history.fixPatterns == lists.fix)
        #expect(history.fixExcludePatterns == lists.exclude)
        #expect(history.fixBodyPatterns == lists.body)
        #expect(history.fixBodyExcludePatterns == lists.bodyExclude)
        // The defaults when the files were written, before issue 179.
        #expect(Array(history.fixPatterns.prefix(4))
            == [#"^(fix|fixes|fixed)\b"#, #"\bbug\b"#, #"\bregression\b"#, #"^hotfix\b"#])
        #expect(history.fixBranchPatterns == standard.fixBranchPatterns)
        #expect(history.windowDays == standard.windowDays)
        #expect(history.repeatWindowDays == standard.repeatWindowDays)
        #expect(history.halfLifeDays == standard.halfLifeDays)
        #expect(history.bulkFiles == standard.bulkFiles)
        #expect(history.ignoreRevs == standard.ignoreRevs)
        #expect(history.couplingMinSupport == standard.couplingMinSupport)
        let expected = SwiftStatsConfiguration(
            excluded: [],
            generated: GeneratedCode.defaultGlobs,
            collectors: [:],
            store: nil,
            history: HistoryOptions(
                windowDays: standard.windowDays,
                fixPatterns: lists.fix,
                fixExcludePatterns: lists.exclude,
                fixBodyPatterns: lists.body,
                fixBodyExcludePatterns: lists.bodyExclude,
                fixBranchPatterns: standard.fixBranchPatterns,
                repeatWindowDays: standard.repeatWindowDays,
                halfLifeDays: standard.halfLifeDays,
                bulkFiles: standard.bulkFiles,
                ignoreRevs: standard.ignoreRevs,
                couplingMinSupport: standard.couplingMinSupport
            ),
            signals: SignalThresholds(),
            unusedKeys: [],
            source: "\(name).swiftstats.yml"
        )
        #expect(configuration == expected)
    }

    @Test("SwiftInferProperties' file counts a `Fixes #N` body, which its subject lists miss")
    func inferPropertiesBody() throws {
        let options = try Self.configuration("SwiftInferProperties").history
        let name = "SwiftInferProperties"

        // "Write determinism stubs as qualified calls with a drawn receiver", whose body ends "Fixes #465".
        let fixed = try Self.facts(name, "71dc998f06", options: options)
        #expect(fixed.isFix)
        #expect(fixed.bodyMatchesFix && !fixed.subjectMatchesFix)
        #expect(try !Self.facts(name, "71dc998f06", options: Self.subjectOnly(options)).isFix)
        // "Bump to 1.159.0": a body of one Co-Authored-By trailer.
        #expect(try !Self.facts(name, "35d5639548", options: options).matchesFix)
        // "Carry what a template matched onto the Suggestion" ("Fixes #477"): counted, though read as not a fix.
        #expect(try Self.facts(name, "73c2b97dd4", options: options).isFix)
    }

    @Test("SwiftProjectLintRules' file counts bodies naming a wrong finding, and drops a 'No behaviour change' body")
    func projectLintRulesBody() throws {
        let options = try Self.configuration("SwiftProjectLintRules").history
        let name = "SwiftProjectLintRules"
        let bodyFixes = [
            "35cf886554", // layers picked in hash-seed order
            "ce4803dc7b", // "Closes #110"
            "535834b7bd", // "was reported as a concrete service"
            "c1ea42fc18", // "reported the wrong line"
            "c3c33be20f", // "the rule stayed silent" (labelled fix)
            "ddebfe349f" // "Both were false positives"
        ]

        for prefix in bodyFixes {
            let found = try Self.facts(name, prefix, options: options)
            #expect(found.isFix && found.bodyMatchesFix && !found.subjectMatchesFix, "\(prefix)")
            #expect(try !Self.facts(name, prefix, options: Self.subjectOnly(options)).isFix, "\(prefix)")
        }
        // "Read a node's manifest fields through the node": its subject matches, its body says "No behaviour change".
        let refactor = try Self.facts(name, "64ed68a76a", options: options)
        #expect(refactor.subjectMatchesFix && refactor.excludedBody && !refactor.isFix)
        #expect(refactor.exclusion == "excluded-body")
        #expect(try Self.facts(name, "64ed68a76a", options: Self.subjectOnly(options)).isFix)
        // "Detect the two members of the trap family that had no rule": "were reported and two were invisible".
        #expect(try !Self.facts(name, "4de8877757", options: options).matchesFix)
    }

    @Test("no body pattern or body exclusion matches a window commit's trailers alone", arguments: configs.map(\.0))
    func trailers(_ name: String) throws {
        let options = try Self.configuration(name).history
        let window = try LabelFixtureTests.window(name)
        let prefixes = ["co-authored-by:", "claude-session:", "signed-off-by:"]
        var trailerBodies = 0

        for commit in window.commits {
            let trailers = commit.body.split(separator: "\n").filter { line in
                prefixes.contains { line.lowercased().hasPrefix($0) }
            }
            guard !trailers.isEmpty else {
                continue
            }
            trailerBodies += 1
            let body = trailers.joined(separator: "\n") + "\n"
            let found = Self.facts(subject: "Add a view", body: body, options: options)
            #expect(!found.bodyMatchesFix && !found.excludedBody, "\(commit.commit.prefix(10))")
        }
        #expect(trailerBodies > window.commits.count / 2)
    }
}
