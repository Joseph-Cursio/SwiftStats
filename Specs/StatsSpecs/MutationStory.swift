import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository whose first commit is scanned
/// with `--mutation`, and whose last one is scanned with `--mutation --since`
/// the first. A stand-in for SwiftMutator tests one mutant of each commit. It
/// takes the time limit `--timeout` gives, or else the scenario's for that
/// commit, and says that a mutant whose tests take longer timed out and that
/// any other survived. With `--resume` it adds a session that tests the mutant
/// again to the results file.
struct MutationStory {
    /// What SwiftMutator's own time limits are, and what they stop, in
    /// seconds.
    struct Limits {
        /// The first commit's limit.
        let first: Double
        /// The last commit's.
        let last: Double
        /// How long the tests of the last commit's mutant take.
        let lastTestSeconds: Double
    }

    /// The build the scans are by, so that both count as one tool's.
    private static let build = SwiftStatsBuild(identity: "specs", label: nil)
    /// What the stand-in for `swift` prints for its version.
    private static let toolchain = "Swift 6.4"
    /// The results file, as a template beside the stand-in for SwiftMutator
    /// and as it leaves it.
    private static let resultsName = "results.jsonl"
    /// The file holding the time limit it takes when it is given none.
    private static let limitName = "limit"
    /// The file holding how long the mutant's tests take.
    private static let secondsName = "seconds"
    /// How long the tests of the first commit's mutant take, in seconds.
    private static let firstTestSeconds = 1.0
    /// The version of the results file's format.
    private static let formatVersion = 4

    /// The repository, and the folder of the stand-ins.
    private let repository: StoryRepository
    /// The stand-in for SwiftMutator.
    private let mutator: URL
    /// The stand-in for `swift`.
    private let swift: URL
    /// The time limits.
    private let limits: Limits

    /// A new repository, whose commits' mutants have `limits` and whose
    /// `.swiftstats.yml` is `configuration` (nil for none).
    init(limits: Limits, configuration: String?) throws {
        self.limits = limits
        repository = try StoryRepository()
        try configuration?.write(
            to: repository.root.appendingPathComponent(SwiftStatsConfiguration.fileName),
            atomically: true,
            encoding: .utf8
        )
        mutator = try repository.writeTool(MutationAdapter.executableName, """
        #!/bin/sh
        here="$(dirname "$0")"
        [ "$1" = run ] || exit 1
        limit="$(cat "$here/\(Self.limitName)")"
        file=
        while [ $# -gt 0 ]; do
            case "$1" in
                --timeout) limit="$2" ;;
                --resume) file="$2" ;;
            esac
            shift
        done
        session=2
        if [ -z "$file" ]; then
            session=1
            logs="$(pwd -P)_muter_logs/run"
            mkdir -p "$logs"
            file="$logs/\(Self.resultsName)"
        fi
        outcome=passed
        ended=exited
        if awk "BEGIN { exit !($(cat "$here/\(Self.secondsName)") > $limit) }"; then
            outcome=timeout
            ended=timedOut
        fi
        sed -e "s/\\"@LIMIT@\\"/$limit/" -e "s/\\"@SESSION@\\"/$session/" -e "s/@OUTCOME@/$outcome/" \\
            -e "s/@ENDED@/$ended/" "$here/\(Self.resultsName)" >> "$file"
        """)
        swift = try repository.writeTool("swift", """
        #!/bin/sh
        if [ "$1" = --version ]; then echo '\(Self.toolchain)'; fi
        """)
    }

    /// `records`, one JSON object a line.
    private static func lines(_ records: [[String: Any]]) throws -> String {
        try records.map { record in
            let data = try JSONSerialization.data(withJSONObject: record, options: .sortedKeys)
            return (String(bytes: data, encoding: .utf8) ?? "") + "\n"
        }
        .joined()
    }

    /// Commits `first` and scans every mutant of it, then commits `later` in
    /// turn and scans what changed since: what became of the last one's
    /// mutant.
    func verdict(first: CloneStory.Version, then later: [CloneStory.Version]) throws -> MutationVerdict {
        try repository.commit(first, day: 0)
        let base = try scanned(first, .full, testing: Self.firstTestSeconds, under: limits.first, since: nil)
        for (index, version) in later.enumerated() {
            try repository.commit(version, day: index + 1)
        }
        let commit = base.info.git.commit
        let last = try scanned(
            later.last ?? first,
            .since("HEAD~\(later.count)"),
            testing: limits.lastTestSeconds,
            under: limits.last,
            since: commit
        )
        guard let mutant = last.report.mutation?.mutants.first(where: { $0.carried == false }) else {
            throw StepFailure("SwiftMutator tested no mutant of the last commit.")
        }
        return mutant.verdict
    }

    /// Removes the repository and the stand-ins.
    func remove() {
        repository.remove()
    }

    /// Scans the package, whose files are `version`'s, asking for the
    /// mutation run `request` of a mutant whose tests take `seconds` when
    /// SwiftMutator's own limit is `limit`, with what changed since `commit`
    /// when there is one; it fails unless SwiftMutator ran.
    private func scanned(
        _ version: CloneStory.Version,
        _ request: MutationRequest,
        testing seconds: Double,
        under limit: Double,
        since commit: String?
    ) throws -> ScannedSnapshot {
        let given = [
            Self.resultsName: try results(of: version, since: commit),
            Self.limitName: "\(limit)",
            Self.secondsName: "\(seconds)"
        ]
        for (name, text) in given {
            try text.write(to: repository.tools.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: nil,
            build: Self.build,
            describer: CloneStory.Describer(paths: version.files.keys.filter { $0.hasSuffix(".swift") }.sorted()),
            tools: ToolLocator { name in
                [MutationAdapter.executableName: mutator, "swift": swift][name]
            }
        )
        let tiers = RequestedTiers(mutation: request)
        let snapshot = try workspace.scanWorkingTree(history: .skipped("not needed"), tiers: tiers).snapshot
        let status = snapshot.info.collectors.first { $0.name == MutationAdapter.name }
        try expect(status?.state == .ran, "SwiftMutator didn't run: \(status?.reason ?? "no reason").")
        return snapshot
    }

    /// The results file of a run of a commit whose files are `version`'s,
    /// with one mutant and with what changed since `commit` when there is
    /// one. The stand-in puts the session, the time limit and how the mutant
    /// ended in place of the words between `@`s.
    private func results(of version: CloneStory.Version, since commit: String?) throws -> String {
        var tree: [String: String] = [:]
        for path in version.files.keys.filter({ $0.hasSuffix(".swift") }) + ["Package.swift"] {
            tree[path] = ContentHash.sha256(ofFileAt: repository.root.appendingPathComponent(path))
        }
        let mutated = tree.keys.max() ?? ""
        let hash = tree[mutated] ?? ""
        let environment = MutationBase.sdkEnvironment(of: ProcessInfo.processInfo.environment)
        let provenance: [String: Any] = [
            "swiftMutator": ["executableSHA256": ContentHash.sha256(ofFileAt: mutator) ?? "", "version": "0.1.0"],
            "toolchain": ["environment": environment, "testCommandVersion": Self.toolchain]
        ]
        var header: [String: Any] = [
            "kind": "header", "formatVersion": Self.formatVersion, "session": "@SESSION@",
            "startedAt": "2026-01-01T00:00:00.000Z", "provenance": provenance,
            "project": ["files": tree, "treeSHA256": MutationTree.hash(of: tree)],
            "operators": ["RelationalOperatorReplacement"], "skipCoverage": false, "workers": 1,
            "timeoutSeconds": "@LIMIT@", "stopsAtFirstFailure": true, "mutantsDiscovered": 1,
            "mutantsNotCovered": [String]()
        ]
        header["since"] = commit.map { commit in
            [
                "ref": commit, "commit": commit, "mergeBase": commit, "changedLines": false,
                "files": [["path": mutated, "sha256": hash]]
            ]
        }
        return try Self.lines([
            header,
            [
                "kind": "mutant", "session": "@SESSION@", "path": mutated, "line": 1, "column": 1, "occurrence": 0,
                "mutationOperatorId": "RelationalOperatorReplacement", "outcome": "@OUTCOME@", "endedBy": "@ENDED@",
                "durationSeconds": 1, "fileSHA256": hash,
                "snapshot": ["before": "<", "after": ">=", "description": "changed < to >="]
            ],
            [
                "kind": "end", "session": "@SESSION@", "endedAt": "2026-01-01T00:01:00.000Z",
                "reason": "finished"
            ]
        ])
    }
}
