import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository, with repositories inside it,
/// scanned with `--mutation`. The stand-in for SwiftMutator keeps the package
/// it is run in, which is a copy of the scenario's, and the one for `swift`
/// can need a file to build.
struct MutationCopyStory {
    /// What the package has besides its committed files.
    struct Contents {
        /// The submodules, by folder, each with its files as committed.
        var submodules: [String: [String: String]] = [:]
        /// The repositories in it that git doesn't track, likewise.
        var untracked: [String: [String: String]] = [:]
        /// The files edited and not committed, by path.
        var edits: [String: String] = [:]
        /// The file, committed or not, that can't be read.
        var unreadable: String?
        /// The file, committed or not, that is locked.
        var locked: String?
        /// The submodules' files that a commit of theirs changes after the
        /// first mutation run, by folder.
        var laterSubmodules: [String: [String: String]] = [:]
        /// The files edited after the mutation run, by path.
        var laterEdits: [String: String] = [:]
        /// The file git ignores that the tests don't build without.
        var ignored: String?
    }

    /// What a scan did with it.
    struct Outcome {
        /// The files SwiftMutator was given, by path; none when it wasn't
        /// started.
        let given: [String: String]
        /// Why the mutation run failed; nil when it ran.
        let failure: String?
        /// The note on the mutation run; nil for none.
        let note: String?
        /// Whether the copy is still there.
        let isCopyLeft: Bool
        /// The package's file that is still locked, when it had one.
        let locked: String?
    }

    /// The folder the stand-in keeps the package it is run in at.
    private static let givenName = "given"
    /// The time limit of the one mutant, whose tests take a second.
    private static let limit = 20

    /// The stand-ins, and the repository.
    private let mutator: StoryMutator
    /// What the package has.
    private let contents: Contents

    /// A new repository for a package with `contents`.
    init(contents: Contents) throws {
        self.contents = contents
        mutator = try StoryMutator(
            script: """
            rm -rf "$here/\(Self.givenName)"
            cp -R "$(pwd -P)" "$here/\(Self.givenName)"
            limit=\(Self.limit)
            started
            add 1 1 1 finished
            """,
            building: contents.ignored.map { "[ -f '\($0)' ] || { echo 'error: no \($0)'; exit 1; }" } ?? ":",
            configuration: nil
        )
    }

    /// Whether the file at `url` is locked.
    private static func isLocked(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.immutable] as? Bool == true
    }

    /// Runs the mutations of `version` as `prepare` leaves it.
    func scanned(_ version: CloneStory.Version) throws -> Outcome {
        try prepare(version)
        let paths = Array(version.files.keys)
        try mutator.giveResults(of: .init(paths: paths))
        return try outcome(of: mutator.scan(paths, .full))
    }

    /// Runs the mutations of `version`, makes the later edits, and scans the
    /// package without them: why that is refused; nil when it isn't.
    func refusalOfNextScan(_ version: CloneStory.Version) throws -> String? {
        let failure = try scanned(version).failure
        try expect(failure == nil, "The mutation run failed: \(failure ?? "").")
        try mutator.repository.write(contents.laterEdits, in: mutator.repository.root)
        do {
            _ = try mutator.scan(Array(version.files.keys), nil)
            return nil
        } catch StoreError.mutationNotKept(_, _, let reason) {
            return reason
        }
    }

    /// Runs the mutations of `version`, commits the submodules' later files
    /// and their new commits, and runs the mutations of what changed since.
    func scannedSinceSubmodules(_ version: CloneStory.Version) throws -> Outcome {
        try prepare(version)
        let paths = Array(version.files.keys)
        try mutator.giveResults(of: .init(paths: paths))
        let first = try mutator.scan(paths, .full)
        try StoryMutator.ran(first)
        for (folder, files) in contents.laterSubmodules {
            try mutator.repository.commit(files, at: mutator.repository.root.appendingPathComponent(folder), day: 1)
        }
        try mutator.repository.commit(version, day: 1)
        try mutator.giveResults(of: .init(paths: paths, since: first.info.git.commit))
        return try outcome(of: mutator.scan(paths, .since("HEAD~1")))
    }

    /// What `snapshot`'s mutation run was given, and how it ended.
    private func outcome(of snapshot: ScannedSnapshot) throws -> Outcome {
        let status = try StoryMutator.status(of: snapshot)
        let failure = status.state == .ran ? nil : status.reason ?? "no reason"
        let root = mutator.repository.root
        return Outcome(
            given: given(),
            failure: failure,
            note: failure == nil ? status.reason : nil,
            isCopyLeft: FileClone.exists(root.appendingPathComponent(".swiftstats/mutation/work")),
            locked: contents.locked.flatMap { Self.isLocked(root.appendingPathComponent($0)) ? $0 : nil }
        )
    }

    /// Commits `version` with the submodules, and makes the changes that
    /// aren't committed.
    private func prepare(_ version: CloneStory.Version) throws {
        let repository = mutator.repository
        for (folder, files) in contents.submodules.sorted(by: { $0.key < $1.key }) {
            try repository.addSubmodule(at: folder, holding: files)
        }
        var committed = version
        if let ignored = contents.ignored {
            committed.files[".gitignore"] = ignored + "\n"
        }
        try repository.commit(committed, day: 0)
        for (folder, files) in contents.untracked {
            try repository.nest(files, at: repository.root.appendingPathComponent(folder))
        }
        try repository.write(contents.edits, in: repository.root)
        if let ignored = contents.ignored {
            try repository.write([ignored: ""], in: repository.root)
        }
        if let unreadable = contents.unreadable {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0],
                ofItemAtPath: repository.root.appendingPathComponent(unreadable).path
            )
        }
        if let locked = contents.locked {
            try FileManager.default.setAttributes(
                [.immutable: true],
                ofItemAtPath: repository.root.appendingPathComponent(locked).path
            )
        }
    }

    /// The files the stand-in for SwiftMutator kept that are text.
    private func given() -> [String: String] {
        let folder = mutator.repository.tools.appendingPathComponent(Self.givenName)
        var given: [String: String] = [:]
        let files = FileManager.default.enumerator(atPath: folder.path)
        while let path = files?.nextObject() as? String {
            given[path] = try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
        }
        return given
    }

    /// Removes the repository and the stand-ins.
    func remove() {
        mutator.repository.remove()
    }
}
