//
//  MutationWorkCopy+Git.swift
//  SwiftStatsCore
//
//  How the mutation collector's copy is filled (M6, design §1.2 steps 1–3
//  and 6). With git: a shared clone without a checkout, so it reads the
//  source's objects through `objects/info/alternates` and copies none; a
//  full (not sparse) detached checkout of the commit the scan read, so a
//  package below the top level finds whatever else of its repository it
//  reaches (a `.package(path: "../Core")`, a link to a shared folder, the
//  `.swift-version`s above it), with no hook run, no LFS download (a file
//  git checks out with other bytes is put right by
//  `MutationWorkCopy+Flagged.swift` and the hash check) and none of the
//  variables that name a repository, so no command can write into the
//  source's. Then the overlay, as byte copies with links kept as links:
//  the package's changes against that commit, listed with the options and
//  pathspecs `GitReader` hashes them with, deleted files removed first,
//  none in a folder SwiftMutator never lists; the files SwiftMutator lists
//  even when git ignores them that the copy doesn't have; the rest of the
//  repository's changes against that commit, tracked and untracked, the
//  same way, for a package below the top level; and each `.swift-version`
//  above the package as the work tree holds it, ignored or not. Outside
//  git, the package is copied whole, but for SwiftStats' own folder, the
//  files at `ignored` and every folder SwiftMutator never lists.
//
//  A submodule, or an untracked nested repository, is one path to git, so
//  the overlay leaves it to `MutationWorkCopy+Checkouts.swift`, which
//  copies its files from the work tree.
//

import Foundation

extension MutationWorkCopy {
    /// The variables that name a repository, as `git rev-parse
    /// --local-env-vars` lists them: the commands that write the copy run
    /// without them, so one a hook or a shell exported can't point them at
    /// the source's repository (SwiftMutator's own git runs without them).
    static let repositoryVariables: Set<String> = [
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT",
        "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE",
        "GIT_INDEX_FILE", "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE",
        "GIT_COMMON_DIR"
    ]
    /// Environment for the git commands that check out the copy: LFS
    /// leaves its pointers rather than downloading anything.
    private static let checkoutEnvironment = ["GIT_LFS_SKIP_SMUDGE": "1"]
    /// Options for those commands: no hook runs in the copy.
    private static let noHooks = ["-c", "core.hooksPath=/dev/null"]

    /// Clones the repository at `top` into `clone` and checks out
    /// `commit`, the whole tree.
    static func checkOut(_ commit: String, of top: URL, into clone: URL) throws(MutationFailure) {
        let work = clone.deletingLastPathComponent()
        let redactions = [(work, "<copy>"), (top, "<repository>")]
        try git(
            "clone",
            ["clone", "--quiet", "--shared", "--no-checkout", top.path, clone.path],
            in: work,
            redacting: redactions,
            isolated: true
        )
        try git(
            "checkout",
            noHooks + ["checkout", "--quiet", "--detach", commit],
            in: clone,
            redacting: redactions,
            isolated: true
        )
    }

    /// Lays over `project`, the package's folder in a checkout of
    /// `commit`, the package at `packageRoot`'s changes against `commit`
    /// (the commit the scan read, which HEAD may have left since), and the
    /// files SwiftMutator lists though git ignores them.
    static func overlay(
        _ packageRoot: URL,
        against commit: String,
        ignoring ignored: [String],
        onto project: URL
    ) throws(MutationFailure) {
        try overlayChanges(
            of: packageRoot,
            named: "<package>",
            pathspecs: GitReader.pathspecs(ignoring: ignored),
            against: commit,
            onto: project
        )
        try copyListed(packageRoot, ignoring: ignored, to: project)
    }

    /// Lays over `clone`, a checkout of `commit` of the repository at
    /// `top`, the repository's changes against `commit` outside the
    /// package at `packagePath` (which `overlay` covers): tracked and
    /// untracked files a package below the top level can reach, such as a
    /// local dependency's beside it. Nothing when the package is the top
    /// level.
    static func overlayOutside(
        _ top: URL,
        packagePath: String,
        against commit: String,
        onto clone: URL
    ) throws(MutationFailure) {
        guard packagePath.isEmpty == false else {
            return
        }
        try overlayChanges(
            of: top,
            named: "<repository>",
            pathspecs: ["--", ".", ":(exclude,literal)\(packagePath)"],
            against: commit,
            onto: clone
        )
    }

    /// Lays over `destination`, the checkout of `commit` of the folder at
    /// `root` (`placeholder` in an error), the changes `pathspecs` select
    /// against `commit`, untracked files included: deleted files removed,
    /// the others copied, none in a folder SwiftMutator never lists.
    private static func overlayChanges(
        of root: URL,
        named placeholder: String,
        pathspecs: [String],
        against commit: String,
        onto destination: URL
    ) throws(MutationFailure) {
        let diff = ["--no-optional-locks", "-c", "core.quotepath=off", "diff", commit]
            + ["--name-only", "-z", "--relative"] + GitReader.plainDiff
        let deleted = try paths("diff", diff + ["--diff-filter=D"] + pathspecs, in: root, named: placeholder)
        let changed = try paths("diff", diff + ["--diff-filter=d"] + pathspecs, in: root, named: placeholder)
        let untracked = try paths(
            "ls-files",
            ["ls-files", "-z", "--others", "--exclude-standard"] + pathspecs,
            in: root,
            named: placeholder
        )
        // Deletions first, as git lists them rather than by a lookup: on a
        // case-insensitive volume a case-only rename's old name finds the
        // new file, and a file replaced by a folder must go before the
        // folder's files come.
        for path in deleted.sorted() {
            try attempt(path) {
                try FileClone.remove(destination.appendingPathComponent(path))
            }
        }
        for path in Set(changed + untracked).sorted() where isLeftOut(path, in: root) == false {
            let source = root.appendingPathComponent(path)
            let copied = destination.appendingPathComponent(path)
            try attempt(path) {
                if FileClone.exists(source) {
                    try FileClone.copy(source, to: copied)
                } else {
                    try FileClone.remove(copied)
                }
            }
        }
    }

    /// Makes each `.swift-version` directly in a folder above the package
    /// in `clone` (the checkout of the repository at `top`, holding the
    /// package at `packagePath`) the one the work tree holds there, or
    /// removes it when the work tree holds none: the checkout holds the
    /// committed one, which `overlayOutside` misses when git ignores the
    /// work tree's, and swiftly reads the first it finds walking up from
    /// the copy's project.
    static func overlayPins(of top: URL, packagePath: String, into clone: URL) throws(MutationFailure) {
        let folders = packagePath.split(separator: "/").map(String.init)
        for depth in folders.indices {
            let path = (folders.prefix(depth) + [MutationProjectFiles.toolchainPin]).joined(separator: "/")
            let source = top.appendingPathComponent(path)
            let destination = clone.appendingPathComponent(path)
            try attempt(path) {
                if FileClone.exists(source) {
                    try FileClone.copy(source, to: destination)
                } else {
                    try FileClone.remove(destination)
                }
            }
        }
    }

    /// Copies the package at `packageRoot` to `project`, which doesn't
    /// exist, but for SwiftStats' folder, `ignored` and the folders
    /// SwiftMutator never lists.
    static func copyPackage(_ packageRoot: URL, ignoring ignored: [String], to project: URL) throws(MutationFailure) {
        try attempt(".") {
            try copyFiles(of: packageRoot, to: project, excluding: excluded(ignored).contains)
        }
    }

    /// Makes `destination`, with every folder, file and link below `folder`
    /// but for the paths `isExcluded`, relative to `folder`, and the
    /// folders SwiftMutator never lists. A nested checkout's files come as
    /// any other's, without its `.git`. A socket or another special file,
    /// which git never carries and no copy can, is left out.
    static func copyFiles(
        of folder: URL,
        to destination: URL,
        excluding isExcluded: (String) -> Bool
    ) throws {
        let files = FileManager.default
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        try MutationProjectFiles.walk(folder, excluding: isExcluded, skippingCheckouts: false) { path, isDirectory in
            let source = folder.appendingPathComponent(path)
            let copied = destination.appendingPathComponent(path)
            if isDirectory {
                try files.createDirectory(at: copied, withIntermediateDirectories: true)
            } else if FileClone.isSpecial(source) == false {
                try FileClone.copy(source, to: copied)
            }
        }
    }

    /// The NUL-separated paths in `data`, as git prints them with `-z`, each
    /// name's bytes as they are; a failure when any name isn't UTF-8, rather
    /// than leaving that file out of the copy unsaid. A byte order mark that
    /// starts a name is kept (design B36).
    static func decodedPaths(_ data: Data) throws(MutationFailure) -> [String] {
        let names = data.split(separator: 0)
        let paths = names.compactMap(GitReader.text(of:))
        guard paths.count == names.count else {
            throw MutationFailure(
                description: "making the copy failed: git lists paths that aren't UTF-8: "
                    + "\(names.count - paths.count) of \(names.count)"
            )
        }
        return paths
    }

    /// Whether the overlay leaves out the changed path `path` of the
    /// folder at `root`: a folder, which is a submodule's or an untracked
    /// nested repository's (git lists either as one path, and
    /// `copyCheckouts` copies it), or a path that `isPruned`.
    static func isLeftOut(_ path: String, in root: URL) -> Bool {
        FileClone.isDirectory(root.appendingPathComponent(path)) || isPruned(path)
    }

    /// Whether `path` is or lies in a folder SwiftMutator never lists, such
    /// as a build folder git doesn't ignore, which build-cache replaces.
    static func isPruned(_ path: String) -> Bool {
        path.split(separator: "/").contains { MutationProjectFiles.prunedNames.contains(String($0)) }
    }

    /// Copies each file below `packageRoot` that SwiftMutator lists even
    /// when git ignores it, and that `project` lacks.
    private static func copyListed(
        _ packageRoot: URL,
        ignoring ignored: [String],
        to project: URL
    ) throws(MutationFailure) {
        try attempt(".") {
            try MutationProjectFiles.walk(
                packageRoot,
                excluding: excluded(ignored).contains,
                skippingCheckouts: true
            ) { path, isDirectory in
                let destination = project.appendingPathComponent(path)
                guard isDirectory == false, MutationProjectFiles.isAlwaysListed(path),
                      FileClone.exists(destination) == false else {
                    return
                }
                try FileClone.copy(packageRoot.appendingPathComponent(path), to: destination)
            }
        }
    }

    /// The paths the copy never takes from the package: SwiftStats' own
    /// folder, and the files at `ignored` with SQLite's companions.
    private static func excluded(_ ignored: [String]) -> Set<String> {
        Set([StoreLocation.directoryName] + GitReader.companions(of: ignored))
    }

    /// The NUL-separated paths `git <arguments>` (its `subcommand`) prints
    /// in the folder at `root`, of the package or its repository, which an
    /// error names as `placeholder`.
    static func paths(
        _ subcommand: String,
        _ arguments: [String],
        in root: URL,
        named placeholder: String
    ) throws(MutationFailure) -> [String] {
        let data = try git(subcommand, arguments, in: root, redacting: [(root, placeholder)], isolated: false)
        return try decodedPaths(data)
    }

    /// What `git <arguments>` prints in `directory`, without the variables
    /// that change how git reads pathspecs, as `GitReader` runs it, nor,
    /// when `isolated` (a command that writes the copy), those that name a
    /// repository; a failure names the `subcommand`, its exit status and
    /// its cleaned error, each directory in `redactions` replaced by its
    /// placeholder.
    @discardableResult
    static func git(
        _ subcommand: String,
        _ arguments: [String],
        in directory: URL,
        redacting redactions: [(URL, String)],
        isolated: Bool
    ) throws(MutationFailure) -> Data {
        do {
            return try ProcessRunner.run(
                executable: GitReader.git,
                arguments: arguments,
                in: directory,
                environment: checkoutEnvironment,
                removing: GitReader.pathspecVariables.union(isolated ? repositoryVariables : [])
            )
        } catch {
            var reason = "making the copy failed: git \(subcommand)"
            if case let .commandFailed(_, status, text) = error as? ScanError {
                let cleaned = CoverageStderr.cleaned(text, replacing: redactions)
                reason += " exited \(status)" + (cleaned.isEmpty ? "" : ": " + MarkdownCode.lines(cleaned))
            }
            throw MutationFailure(description: reason)
        }
    }

    /// Runs `body`, a file operation on `path` (relative to the package,
    /// or to the repository for a path outside it), turning its error into
    /// a failure naming the path.
    static func attempt(_ path: String, _ body: () throws -> Void) throws(MutationFailure) {
        do {
            try body()
        } catch {
            throw failure("copy \(path) into the copy", error)
        }
    }
}
