import Foundation
import Gherkin
@testable import SwiftStatsCore

/// The stand-ins for SwiftMutator and `swift` beside a scenario's
/// repository, and the scans that run them. The one for SwiftMutator tests
/// one mutant a run: a story's script says which, under what time limit and
/// how it ended, and adds it to the results file as a session of its own.
struct StoryMutator {
    /// What a results file's header says of a run, besides what the stand-in
    /// fills in.
    struct Run {
        /// The package's files, by their paths.
        let paths: [String]
        /// How many mutants SwiftMutator finds.
        var mutants = 1
        /// The commit it tests what changed since; nil for every mutant.
        var since: String?
    }

    /// The shell functions a story's script can call: `limit` keeps the last
    /// `--timeout` in `$limit` and the `--resume` file in `$file`, and
    /// `started` finds a new run's file, whose session is the first.
    /// `add <session> <line> <seconds> <reason>` adds a session that tested
    /// the mutant on that line, whose tests take that long.
    static let functions = """
        here="$(dirname "$0")"
        limit=
        file=
        limit() {
            while [ $# -gt 0 ]; do
                case "$1" in
                    --timeout) limit="$2" ;;
                    --resume) file="$2" ;;
                esac
                shift
            done
        }
        started() {
            logs="$(pwd -P)_muter_logs/run"
            mkdir -p "$logs"
            file="$logs/\(resultsName)"
        }
        add() {
            outcome=passed
            ended=exited
            if awk "BEGIN { exit !($3 > $limit) }"; then
                outcome=timeout
                ended=timedOut
            fi
            sed -e "s/\\"@LIMIT@\\"/$limit/" -e "s/\\"@SESSION@\\"/$1/" -e "s/\\"@LINE@\\"/$2/" \\
                -e "s/@OUTCOME@/$outcome/" -e "s/@ENDED@/$ended/" -e "s/@REASON@/$4/" \\
                "$here/\(resultsName)" >> "$file"
        }
        [ "$1" = run ] || exit 1

        """
    /// The build the scans are by, so that all count as one tool's.
    private static let build = SwiftStatsBuild(identity: "specs", label: nil)
    /// What the stand-in for `swift` prints for its version.
    private static let toolchain = "Swift 6.4"
    /// The results file, as a template beside the stand-in for SwiftMutator
    /// and as it leaves it.
    private static let resultsName = "results.jsonl"
    /// The version of the results file's format.
    private static let formatVersion = 4

    /// The repository, and the folder of the stand-ins.
    let repository: StoryRepository
    /// The stand-in for SwiftMutator.
    private let mutator: URL
    /// The stand-in for `swift`.
    private let swift: URL

    /// A new repository whose `.swiftstats.yml` is `configuration` (nil for
    /// none), whose SwiftMutator runs `script` after `functions`, and whose
    /// `swift build` runs `building`.
    init(script: String, building: String, configuration: String?) throws {
        repository = try StoryRepository()
        try configuration?.write(
            to: repository.root.appendingPathComponent(SwiftStatsConfiguration.fileName),
            atomically: true,
            encoding: .utf8
        )
        mutator = try repository.writeTool(MutationAdapter.executableName, "#!/bin/sh\n" + Self.functions + script)
        swift = try repository.writeTool("swift", """
        #!/bin/sh
        here="$(dirname "$0")"
        if [ "$1" = --version ]; then echo '\(Self.toolchain)'; exit 0; fi
        \(building)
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

    /// What became of the mutation run of `snapshot`.
    static func status(of snapshot: ScannedSnapshot) throws -> CollectorRunInfo {
        guard let status = snapshot.info.collectors.first(where: { $0.name == MutationAdapter.name }) else {
            throw StepFailure("The scan ran no mutations.")
        }
        return status
    }

    /// Fails unless SwiftMutator ran for `snapshot`; its status.
    @discardableResult
    static func ran(_ snapshot: ScannedSnapshot) throws -> CollectorRunInfo {
        let status = try status(of: snapshot)
        try expect(status.state == .ran, "SwiftMutator didn't run: \(status.reason ?? "no reason").")
        return status
    }

    /// Writes `text` at `name` beside the stand-ins, which read it.
    func give(_ name: String, _ text: String) throws {
        try text.write(to: repository.tools.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    /// Scans the package whose files are at `paths`, asking for the mutation
    /// run `request`; for none when nil.
    func scan(_ paths: [String], _ request: MutationRequest?) throws -> ScannedSnapshot {
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: nil,
            build: Self.build,
            describer: CloneStory.Describer(paths: paths.filter { $0.hasSuffix(".swift") }.sorted()),
            tools: ToolLocator { name in
                [MutationAdapter.executableName: mutator, "swift": swift][name]
            }
        )
        let tiers = RequestedTiers(mutation: request)
        return try workspace.scanWorkingTree(history: .skipped("not needed"), tiers: tiers).snapshot
    }

    /// Gives the stand-in one session of `run`, with a mutant in the last of
    /// the package's files. It puts the session, the time limit, the line
    /// and how the mutant and the session ended in place of the words
    /// between `@`s.
    func giveResults(of run: Run) throws {
        var tree: [String: String] = [:]
        for path in run.paths.filter({ $0.hasSuffix(".swift") }) + ["Package.swift"] {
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
            "timeoutSeconds": "@LIMIT@", "stopsAtFirstFailure": true, "mutantsDiscovered": run.mutants,
            "mutantsNotCovered": [String]()
        ]
        header["since"] = run.since.map { commit in
            [
                "ref": commit, "commit": commit, "mergeBase": commit, "changedLines": false,
                "files": [["path": mutated, "sha256": hash]]
            ]
        }
        try give(Self.resultsName, Self.lines([
            header,
            [
                "kind": "mutant", "session": "@SESSION@", "path": mutated, "line": "@LINE@", "column": 1,
                "occurrence": 0, "mutationOperatorId": "RelationalOperatorReplacement",
                "outcome": "@OUTCOME@", "endedBy": "@ENDED@", "durationSeconds": 1, "fileSHA256": hash,
                "snapshot": ["before": "<", "after": ">=", "description": "changed < to >="]
            ],
            [
                "kind": "end", "session": "@SESSION@", "endedAt": "2026-01-01T00:01:00.000Z",
                "reason": "@REASON@"
            ]
        ]))
    }
}
