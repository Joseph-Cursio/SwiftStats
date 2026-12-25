//
//  GitReader.swift
//  SwiftStatsCore
//
//  Reads a package's git state with read-only git (PRD §6.2): no command
//  takes git's optional locks, so a scan never writes into `.git`. An
//  exported setting for how git reads pathspecs doesn't reach it, since
//  SwiftStats' own pathspecs are written for git's defaults.
//

import CryptoKit
import Foundation

/// Reads commit, branch and dirtiness for a package directory.
enum GitReader {
    /// The git executable.
    static let git = "/usr/bin/git"
    /// The variables that change how git reads every pathspec it is given:
    /// with them, `:(exclude)` can be read as part of a file's name, and
    /// `*.swift` can match nothing below the top folder.
    static let pathspecVariables: Set<String> = [
        "GIT_LITERAL_PATHSPECS", "GIT_GLOB_PATHSPECS", "GIT_NOGLOB_PATHSPECS", "GIT_ICASE_PATHSPECS"
    ]
    /// Pathspecs for the package directory without SwiftStats' own store or
    /// SwiftPM's build folder. A repository needn't ignore `.build`, whose
    /// lock file names the process that took it last, so there every SwiftPM
    /// command, a scan's or the user's, would count as a change.
    private static let packagePathspecs = ["--", ".", ":(exclude).swiftstats", ":(exclude).build"]
    /// Makes git write messages in UTF-8, and its own format around them,
    /// whatever `i18n.logOutputEncoding` or `i18n.commitEncoding` says.
    static let utf8Messages = "--encoding=UTF-8"
    /// Makes git list a diff's files by path, not in the order
    /// `diff.orderFile` gives; a diff fails when that names no file.
    static let pathOrder = "-O/dev/null"
    /// Options that make `git diff`'s output depend on the trees alone, not
    /// on the user's diff configuration (external tools, text conversion,
    /// prefixes, rename detection, file order, context, colour). They ask for
    /// git's own defaults where it has one, so they change no hash already
    /// stored. The mutation collector's copy lists the changes it overlays
    /// with them too (M6, design §1.2).
    static let plainDiff = [
        "--binary", "--no-ext-diff", "--no-textconv", "--no-color", "--no-renames", "--full-index",
        "--src-prefix=a/", "--dst-prefix=b/", pathOrder,
        "-U3", "--inter-hunk-context=0", "--diff-algorithm=myers", "--indent-heuristic"
    ]
    /// The UTF-8 byte order mark.
    private static let byteOrderMark = Array("\u{FEFF}".utf8)
    /// Suffixes of the files SQLite keeps beside a database.
    private static let databaseCompanions = ["", "-journal", "-wal", "-shm"]

    /// The state of the package at `root`; `GitState.outsideGit` outside git.
    static func read(packageRoot root: URL) -> GitState {
        read(packageRoot: root, ignoring: [])
    }

    /// The state of the package at `root`, its changes not counting the
    /// files at `ignored` (paths relative to `root`, such as a store kept in
    /// the package) or SQLite's companions of them.
    static func read(packageRoot root: URL, ignoring ignored: [String]) -> GitState {
        guard line(["rev-parse", "--show-toplevel"], in: root) != nil else {
            return .outsideGit
        }
        let prefix = line(["rev-parse", "--show-prefix"], in: root) ?? ""
        let packagePath = prefix.hasSuffix("/") ? String(prefix.dropLast()) : prefix
        guard let commit = line(["rev-parse", "--verify", "--quiet", "HEAD"], in: root) else {
            // A repository with no commits: nothing to name the state by.
            return GitState(commit: nil, branch: nil, isDirty: false, dirtyHash: nil, packagePath: packagePath)
        }
        let branch = line(["symbolic-ref", "--short", "--quiet", "HEAD"], in: root)
        let dirtyHash = changesHash(in: root, pathspecs: pathspecs(ignoring: ignored))
        return GitState(
            commit: commit,
            branch: branch,
            isDirty: dirtyHash != nil,
            dirtyHash: dirtyHash,
            packagePath: packagePath
        )
    }

    /// Pathspecs for the package directory without SwiftStats' own store,
    /// SwiftPM's build folder, the files at `ignored` (paths relative to the
    /// package root) or SQLite's companions of them: the files whose changes
    /// `read` hashes.
    static func pathspecs(ignoring ignored: [String]) -> [String] {
        packagePathspecs + companions(of: ignored).map { ":(exclude)\($0)" }
    }

    /// The files at `ignored` and SQLite's companions of each, as paths
    /// spelled as `ignored` spells them.
    static func companions(of ignored: [String]) -> [String] {
        ignored.flatMap { path in databaseCompanions.map { path + $0 } }
    }

    /// Whether the directory at `root` is the top level of a git work tree.
    static func isTopLevel(_ root: URL) -> Bool {
        guard let top = line(["rev-parse", "--show-toplevel"], in: root) else {
            return false
        }
        return URL(fileURLWithPath: top).resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().path
    }

    /// Whether the work tree at `root` has any change against HEAD.
    static func isClean(_ root: URL) -> Bool {
        guard let status = output(["--no-optional-locks", "status", "--porcelain"], in: root) else {
            return false
        }
        return status.isEmpty
    }

    /// The first line `git <arguments>` prints in `directory`, or nil when
    /// it fails or prints nothing.
    static func line(_ arguments: [String], in directory: URL) -> String? {
        guard let data = output(arguments, in: directory), let text = text(of: data),
              let first = text.split(whereSeparator: \.isNewline).first else {
            return nil
        }
        return String(first)
    }

    /// What `git <arguments>` prints in `directory`, or nil when it fails.
    static func output(_ arguments: [String], in directory: URL) -> Data? {
        try? run(arguments, in: directory)
    }

    /// What `git <arguments>` prints in `directory`, run without
    /// `pathspecVariables` but with the rest of this process's environment:
    /// a hook's GIT_DIR, say, names the repository to read. Throws
    /// `ScanError.commandFailed` when it fails.
    static func run(_ arguments: [String], in directory: URL) throws -> Data {
        try ProcessRunner.run(
            executable: git,
            arguments: arguments,
            in: directory,
            environment: [:],
            removing: pathspecVariables
        )
    }

    /// `bytes`, as git prints a name or a path, as text; nil when they
    /// aren't UTF-8. Foundation's decoding drops one byte order mark that
    /// starts them, which would name another file, so it is put back.
    static func text(of bytes: Data) -> String? {
        String(bytes: bytes, encoding: .utf8).map { bytes.starts(with: byteOrderMark) ? "\u{FEFF}" + $0 : $0 }
    }

    /// `bytes` as text whether or not they are UTF-8: as Latin-1 when they
    /// aren't. Each message and each path is decoded on its own, so one in
    /// another encoding spoils nothing beside it.
    static func anyText(of bytes: Data) -> String {
        text(of: bytes) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
    }

    /// A hash of the package directory's changes against HEAD: the binary
    /// diff of tracked files, staged or not, then each untracked file that
    /// isn't ignored, by path and content (a symlink by its target). Nil
    /// when there are none.
    private static func changesHash(in root: URL, pathspecs: [String]) -> String? {
        let command = [
            "--no-optional-locks", "-c", "core.quotepath=off", "-c", "diff.suppressBlankEmpty=false",
            "diff", "HEAD", "--no-relative"
        ] + plainDiff + pathspecs
        let diff = output(command, in: root) ?? Data()
        let untracked = output(["ls-files", "-z", "--others", "--exclude-standard"] + pathspecs, in: root)
            .map { data in
                data.split(separator: 0).compactMap(text(of:)).sorted()
            } ?? []
        guard diff.isEmpty == false || untracked.isEmpty == false else {
            return nil
        }
        var hasher = SHA256()
        hasher.update(data: diff)
        for path in untracked {
            hasher.update(data: Data(path.utf8))
            hasher.update(data: Data([0]))
            let file = root.appendingPathComponent(path)
            if let target = try? FileManager.default.destinationOfSymbolicLink(atPath: file.path) {
                hasher.update(data: Data(target.utf8))
            } else if let contents = try? Data(contentsOf: file) {
                hasher.update(data: contents)
            }
            hasher.update(data: Data([0]))
        }
        return ContentHash.hex(hasher.finalize())
    }
}
