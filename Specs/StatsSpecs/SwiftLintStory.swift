import Foundation
@testable import SwiftStatsCore

/// A scenario's package in a temporary folder, and a stand-in for SwiftLint
/// that reads its configuration's `included` list as SwiftLint 0.65.1 does.
struct SwiftLintStory {
    /// A finding of the scan.
    struct Finding {
        /// Its file and line, as `Sources/Kit/Kit.swift:3`.
        let place: String
        /// Its rule.
        let rule: String
    }

    /// The scenario's folder.
    private let folder: URL
    /// The paths of the targets' files.
    private let paths: [String]

    /// The package, in the scenario's folder.
    private var root: URL {
        folder.appendingPathComponent("Package")
    }

    /// A story whose package holds `files`, by path, each in the target of
    /// its folder, and `others`, which belong to none, under
    /// `configuration`.
    init(files: [String: String], others: [String: String], configuration: String) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        paths = files.keys.sorted()
        let written = files.merging(others) { first, _ in first }
            .merging([
                "Package.swift": "",
                SwiftLintAdapter.configurationName: configuration
            ]) { first, _ in first }
        for (path, text) in written {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(text.utf8).write(to: file)
        }
    }

    /// The stand-in, a script that says it is of the version `version` and
    /// keeps its list of files in the folder `scratch`. It finds the lines
    /// with `as!`, and lints the whole list for each folder it is given, or
    /// the folder when there is no list. As SwiftLint, it fails when there is
    /// no file to lint.
    static func tool(version: String, scratch: URL) -> String {
        """
        #!/bin/sh
        list="\(scratch.path)/linted"
        if [ "$1" = version ]; then echo \(version); exit 0; fi
        while [ "$1" != "--config" ]; do shift; done
        config="$2"
        shift 2
        included="$(awk '/^[^ ]/ { on = ($1 == "included:") } on && $1 == "-" { print $2 }' "$config")"
        for path in "$@"; do
            find ${included:-"$path"} -name '*.swift'
        done > "$list"
        if [ ! -s "$list" ]; then echo "Error: No lintable files found" >&2; exit 1; fi
        echo "Done linting! Found some violations, 0 serious in $(wc -l < "$list" | tr -d ' ') files." >&2
        printf '['
        separator=""
        while read -r file; do
            for line in $(grep -n 'as!' "$file" | cut -d : -f 1); do
                printf '%s{"character": 1, "file": "%s", "line": %s, "reason": "Force casts",' \
                    "$separator" "$PWD/$file" "$line"
                printf ' "rule_id": "force_cast", "severity": "Error", "type": "Force Cast"}'
                separator=","
            done
        done < "$list"
        printf ']'
        exit 2

        """
    }

    /// What a scan of the package lists of SwiftLint's findings, in its
    /// order: by file, then line.
    func findings() throws -> [Finding] {
        let executable = folder.appendingPathComponent("swiftlint")
        try Data(Self.tool(version: "0.65.1", scratch: folder).utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let scanner = PackageScanner(
            describer: CloneStory.Describer(paths: paths),
            tools: ToolLocator { $0 == SwiftLintAdapter.name ? executable : nil }
        )
        let listed = try scanner.scan(packageAt: root).findings.filter { $0.tool == SwiftLintAdapter.name }
        return listed.flatMap { finding in
            finding.locations.map { Finding(place: "\($0.file):\($0.line ?? 0)", rule: finding.rule) }
        }
    }

    /// Removes the package.
    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}
