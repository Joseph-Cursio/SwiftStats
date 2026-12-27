import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository in a temporary folder: its first
/// commit, the clones found in it, and the commits after it.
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

    /// Describes the package from its files: a library for each folder two
    /// deep, such as `Sources/Lib`, named as the folder is.
    struct Describer: PackageDescriber {
        /// How deep a library's folder is.
        private static let depth = 2

        /// The files' paths.
        let paths: [String]

        /// The package, wherever it is.
        func describePackage(at _: URL) -> DescribedPackage {
            let folders = Dictionary(grouping: paths) { path in
                path.split(separator: "/").prefix(Self.depth).joined(separator: "/")
            }
            let targets = folders.sorted { $0.key < $1.key }.map { folder, files in
                DescribedTarget(
                    name: String(folder.split(separator: "/").last ?? ""),
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: folder,
                    sources: files.sorted().map { String($0.dropFirst(folder.count + 1)) }
                )
            }
            return DescribedPackage(name: "Package", targets: targets)
        }
    }

    /// The column a copy ends before: past the end of any line.
    private static let endColumn = 1_000
    /// The build the scans are by, so that both count as one tool's.
    private static let build = SwiftStatsBuild(identity: "specs", label: nil)
    /// The detector's option for each kind of clone; none for a renamed one.
    static let passes = ["near-miss": "--type3", "renamed": "default", "sequence": "--sequence"]

    /// The repository, and the folder of the stand-in for
    /// SwiftCloneDetector.
    private let repository: StoryRepository
    /// The stand-in.
    private let detector: URL

    /// A new, empty repository, and a detector that finds `copies` in one
    /// clone of the kind `pass`, whatever it is asked to read.
    init(pass: String, copies: [Copy]) throws {
        repository = try StoryRepository()
        try Self.report(copies).write(
            to: repository.tools.appendingPathComponent("found\(pass)"),
            atomically: true,
            encoding: .utf8
        )
        try Self.report([]).write(
            to: repository.tools.appendingPathComponent("nothing"),
            atomically: true,
            encoding: .utf8
        )
        detector = try repository.writeTool("tool", """
        #!/bin/sh
        here="$(dirname "$0")"
        pass=default
        for argument in "$@"; do
            case "$argument" in --type1|--type3|--sequence) pass="$argument" ;; esac
        done
        if [ -f "$here/found$pass" ]; then cat "$here/found$pass"; else cat "$here/nothing"; fi
        exit 2
        """)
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
            try repository.commit(version, day: day)
            guard day == 0 || day == versions.count - 1 else {
                continue
            }
            let workspace = try SnapshotWorkspace(
                packageRoot: repository.root,
                configurationFile: nil,
                storeOverride: nil,
                build: Self.build,
                describer: Describer(paths: version.files.keys.filter { $0.hasSuffix(".swift") }.sorted()),
                tools: ToolLocator { name in
                    name == SwiftCloneDetectorAdapter.executableName ? detector : nil
                }
            )
            signals = try workspace.signals(id: workspace.scanWorkingTree().id)
        }
        return signals.first { $0.name == .divergentClones }
    }

    /// Removes the repository and the detector.
    func remove() {
        repository.remove()
    }
}
