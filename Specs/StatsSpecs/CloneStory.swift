import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository in a temporary folder: its first
/// commit, the clones found in it, and the commits after it. Each commit is a
/// day after the one before, the first on 2026-01-01.
struct CloneStory {
    /// What the package is at one commit.
    struct Version {
        /// The commit's subject.
        let subject: String
        /// Every file's text, by path.
        var files: [String: String]
    }

    /// A copy SwiftCloneDetector finds.
    struct Copy {
        /// Its file.
        let file: String
        /// Its first line.
        let start: Int
        /// Its last line.
        let end: Int
    }

    /// Describes the package from its files: a library for each folder of
    /// `Sources`.
    struct Describer: PackageDescriber {
        /// The files' paths.
        let paths: [String]

        /// The package, wherever it is.
        func describePackage(at _: URL) -> DescribedPackage {
            let modules = Dictionary(grouping: paths) { path in
                path.split(separator: "/").dropFirst().first.map(String.init) ?? ""
            }
            let targets = modules.sorted { $0.key < $1.key }.map { module, files in
                let folder = "Sources/\(module)"
                return DescribedTarget(
                    name: module,
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: folder,
                    sources: files.sorted().map { String($0.dropFirst(folder.count + 1)) }
                )
            }
            return DescribedPackage(name: "Package", targets: targets)
        }
    }

    /// 2026-01-01T00:00:00Z.
    private static let firstDay = 1_767_225_600
    /// The column a copy ends before: past the end of any line.
    private static let endColumn = 1_000
    /// The build the scans are by, so that both count as one tool's.
    private static let build = SwiftStatsBuild(identity: "specs", label: nil)
    /// The detector's option for each kind of clone; none for a renamed one.
    static let passes = ["near-miss": "--type3", "renamed": "default", "sequence": "--sequence"]

    /// The repository's folder, which the package is at the top of.
    private let root: URL
    /// The folder of the stand-in for SwiftCloneDetector.
    private let tool: URL

    /// A new, empty repository, and a detector that finds `copies` in one
    /// clone of the kind `pass`, whatever it is asked to read.
    init(pass: String, copies: [Copy]) throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        root = folder.appendingPathComponent("package")
        tool = folder.appendingPathComponent("detector")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tool, withIntermediateDirectories: true)
        try Self.report(copies).write(
            to: tool.appendingPathComponent("found\(pass)"),
            atomically: true,
            encoding: .utf8
        )
        try Self.report([]).write(to: tool.appendingPathComponent("nothing"), atomically: true, encoding: .utf8)
        let script = """
        #!/bin/sh
        here="$(dirname "$0")"
        pass=default
        for argument in "$@"; do
            case "$argument" in --type1|--type3|--sequence) pass="$argument" ;; esac
        done
        if [ -f "$here/found$pass" ]; then cat "$here/found$pass"; else cat "$here/nothing"; fi
        exit 2
        """
        let executable = tool.appendingPathComponent("tool")
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try Data("// swift-tools-version: 6.0\n".utf8).write(to: root.appendingPathComponent("Package.swift"))
        try git(["init", "-q", "-b", "main"], day: 0)
    }

    /// What the detector prints on finding `copies`, as one clone.
    private static func report(_ copies: [Copy]) throws -> String {
        let instances = copies.map { copy -> [String: Any] in
            [
                "path": copy.file, "startLine": copy.start, "startColumn": 1,
                "endLine": copy.end, "endColumn": endColumn
            ]
        }
        let clone: [String: Any] = [
            "fingerprint": "clone", "mass": 1, "lineSpan": 1, "similarity": 1, "instances": instances
        ]
        let data = try JSONSerialization.data(withJSONObject: [
            "tool": "swift-clone-detector", "version": "0.1.0", "duplicatedLines": 0,
            "clones": copies.isEmpty ? [] : [clone]
        ])
        return String(bytes: data, encoding: .utf8) ?? ""
    }

    /// Commits `versions` in turn, scans the first and the last, and gives
    /// the last one's divergent clones.
    func divergentClones(_ versions: [Version]) throws -> SignalResult? {
        var signals: [SignalResult] = []
        for (day, version) in versions.enumerated() {
            try commit(version, day: day)
            guard day == 0 || day == versions.count - 1 else {
                continue
            }
            let workspace = try SnapshotWorkspace(
                packageRoot: root,
                configurationFile: nil,
                storeOverride: nil,
                build: Self.build,
                describer: Describer(paths: version.files.keys.filter { $0.hasSuffix(".swift") }.sorted()),
                tools: ToolLocator { name in
                    name == SwiftCloneDetectorAdapter.executableName ? tool.appendingPathComponent("tool") : nil
                }
            )
            signals = try workspace.signals(id: workspace.scanWorkingTree().id)
        }
        return signals.first { $0.name == .divergentClones }
    }

    /// Removes the repository and the detector.
    func remove() {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }

    /// Makes the package's files `version`'s, and commits them.
    private func commit(_ version: Version, day: Int) throws {
        for (path, text) in version.files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(text.utf8).write(to: url)
        }
        try git(["add", "-A"], day: day)
        try git(["commit", "-q", "-m", version.subject], day: day)
    }

    /// Runs git in the repository, on day `day`.
    private func git(_ arguments: [String], day: Int) throws {
        let date = "@\(Self.firstDay + day * HistoryCollector.day) +0000"
        _ = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: [
                "-c", "user.name=Specs", "-c", "user.email=specs@example.invalid", "-c", "commit.gpgsign=false"
            ] + arguments,
            in: root,
            environment: ["GIT_AUTHOR_DATE": date, "GIT_COMMITTER_DATE": date]
        )
    }
}
