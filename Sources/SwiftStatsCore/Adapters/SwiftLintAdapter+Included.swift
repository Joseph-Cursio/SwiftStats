//
//  SwiftLintAdapter+Included.swift
//  SwiftStatsCore
//
//  Lints a configuration's `included` list once (PRD §7.7, issue 196), and
//  reads what SwiftLint finds in it. The list can name folders that belong
//  to no target, whose findings are left out, as they are without a list.
//  SwiftLint can also name a target's file another way than the target
//  does, in other letter case or by where a link leads, or name one file in
//  two ways, each with all its findings.
//

import Foundation

extension SwiftLintAdapter {
    /// What SwiftLint finds in a configuration's `included` list.
    struct Listed {
        /// Its violations, as SwiftLint gives them.
        let violations: [SwiftLintViolationRecord]
    }

    /// One lint run's fixed parts.
    struct Command {
        /// What SwiftLint's error says when it is given no file to lint.
        private static let nothingToLint = "No lintable files found"

        /// SwiftLint.
        let executable: URL
        /// The configuration's path, as SwiftLint is given it.
        let config: String
        /// The package's folder.
        let root: URL

        /// Whether `summary`, SwiftLint's messages on a run that found
        /// nothing, says it linted a file: `Done linting! Found 0
        /// violations, 0 serious in 3 files.`
        private static func lintedAny(_ summary: String) -> Bool {
            summary.range(of: " serious in [1-9]", options: .regularExpression) != nil
        }

        /// What SwiftLint finds when it is given `paths`.
        func lint(_ paths: [String]) throws -> [RawFinding] {
            try decode(output(lintArguments, paths).output).map { finding(for: $0, root: root) }
        }

        /// What SwiftLint finds in the configuration's `included` list, once
        /// each, when it is given `directory`, which holds no Swift file.
        /// Nil when there is no list, or none of its folders holds one.
        func lintList(givenEmpty directory: URL) throws -> Listed? {
            let output: ProcessOutput
            do {
                // Not `--quiet`, which leaves out how many files it linted.
                output = try self.output(
                    lintArguments.filter { $0 != "--quiet" } + baselineArguments(in: directory),
                    [directory.path]
                )
            } catch let ScanError.commandFailed(_, _, reason) where reason.contains(Self.nothingToLint) {
                return nil
            }
            let violations = try decode(output.output)
            // A configuration can allow that there is no file to lint.
            let hasList = violations.isEmpty == false || Self.lintedAny(output.errorText)
            return hasList ? Listed(violations: violations) : nil
        }

        /// Arguments that keep the empty directory's run from writing the
        /// baseline the configuration has SwiftLint write: the run after it
        /// may read that, and would find it empty. None otherwise, since
        /// older versions of SwiftLint don't know them.
        private func baselineArguments(in directory: URL) -> [String] {
            let text = try? String(contentsOf: root.appendingPathComponent(config), encoding: .utf8)
            guard text?.contains("write_baseline") == true else {
                return []
            }
            return ["--write-baseline", directory.appendingPathComponent("baseline.json").path]
        }

        /// What a run with `arguments` on `paths` leaves.
        private func output(_ arguments: [String], _ paths: [String]) throws -> ProcessOutput {
            try ProcessRunner.run(
                executable: executable.path,
                arguments: arguments + ["--config", config] + paths,
                in: root,
                accepting: [0, foundErrors]
            )
        }
    }

    /// The targets' files, to be found by any name SwiftLint gives them.
    struct ListedFiles {
        /// The package's folder.
        private let root: URL
        /// The targets' files, as the targets name them.
        private let files: Set<String>
        /// The same names, by where the disk has the files.
        private let namesByPlace: [String: String]
        /// The targets' directories, by where the disk has them.
        private let directoriesByPlace: [String: String]

        /// The files of `targets`, in the package at `root`.
        init(targets: [TargetSummary], root: URL) {
            let names = { (paths: [String]) in
                Dictionary(paths.sorted().map { (Self.place(of: $0, in: root), $0) }) { first, _ in first }
            }
            self.root = root
            files = Set(targets.flatMap(\.files))
            namesByPlace = names(targets.flatMap(\.files))
            directoriesByPlace = names(targets.map(\.path).filter { $0.isEmpty == false })
        }

        /// Where the disk has the file SwiftLint or a target calls `path`:
        /// its path with links followed and in the disk's letter case. As
        /// given when the disk doesn't say.
        private static func place(of path: String, in root: URL) -> String {
            let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)
            let place = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
            return place ?? url.path
        }

        /// The findings `listed` gives: those in the targets' files and
        /// directories, each file's once and under the target's name for
        /// it. A violation without a file is kept.
        func findings(for listed: Listed) -> [RawFinding] {
            // By the bytes: two names that only differ in how an accent is
            // written are equal strings.
            let bytes = { (path: String) in Data(path.utf8) }
            var names: [Data: String] = [:]
            var taken: Set<String> = []
            for path in listed.violations.compactMap(\.file) where names[bytes(path)] == nil {
                let name = name(of: path)
                // Empty for a file left out, or read under its other name.
                names[bytes(path)] = name.map { taken.insert($0).inserted ? $0 : "" } ?? ""
            }
            return listed.violations.compactMap { violation in
                guard let path = violation.file else {
                    return finding(for: violation, root: root)
                }
                guard let name = names[bytes(path)], name.isEmpty == false else {
                    return nil
                }
                return finding(for: violation, file: name)
            }
        }

        /// The target's name for the file SwiftLint calls `path`; nil when
        /// it is in no target's directory.
        private func name(of path: String) -> String? {
            let given = RelativePath.of(path, under: root)
            if files.contains(given) {
                return given
            }
            let place = Self.place(of: path, in: root)
            if let name = namesByPlace[place] {
                return name
            }
            // A file the target leaves out, by its innermost directory.
            let directory = directoriesByPlace.filter { place.hasPrefix($0.key + "/") }
                .max { $0.key.count < $1.key.count }
            return directory.map { $0.value + place.dropFirst($0.key.count) }
        }
    }
}
