//
//  GitReader+Checkouts.swift
//  SwiftStatsCore
//
//  The uncommitted changes inside a package's checkouts of their own
//  (issue 63): its submodules and untracked nested repositories. A build
//  of the package, and the copy SwiftMutator runs in, read their files as
//  they are on disk, so results made with such a change describe no commit,
//  and only a tree with the same change. But git says of a submodule at
//  most that it is dirty, nothing when all it has is new files or the
//  repository's settings ignore its changes, and of a nested repository
//  its folder alone. So a checkout is asked itself, by the rules the
//  package's own changes are read by, and so are the checkouts inside it.
//  What a checkout ignores itself isn't seen, as what the package ignores
//  isn't.
//
//  Asking takes several git processes, so one `git status` of the package
//  first says which submodules have anything to ask about, and the clean
//  ones are left at that. A nested repository is always asked, as is a
//  submodule `git status` can be wrong or silent about.
//
//  A checkout is only entered when git says its top level is that very
//  folder. In one whose `.git` git doesn't accept, git answers for the
//  repository around it or not at all, and in one whose `.git` leads to
//  another folder's repository, as a copied submodule's does, for that
//  folder. So what is on disk is hashed there, and such a checkout always
//  counts as changed: nothing says it isn't. (One of the second kind is
//  missed inside a submodule that has no `.gitmodules`, where nothing tells
//  of it.) Every step so goes to a real folder strictly below the last, and
//  the reading ends.
//

import CryptoKit
import Foundation

extension GitReader {
    /// The options a checkout inside another is asked with, so that nothing
    /// is written into its `.git`: `git diff` would bring the index's saved
    /// file dates up to date there, whatever `--no-optional-locks` says,
    /// and any command would start the file system monitor the checkout's
    /// settings ask for. Neither changes what is printed.
    private static let writingNothing = ["-c", "diff.autoRefreshIndex=false", "-c", "core.fsmonitor=false"]
    /// A checkout's git entry: a folder, or a file naming one.
    private static let gitEntry = ".git"
    /// What starts the text of such a file.
    private static let repositoryLabel = "gitdir: "
    /// The file that says a repository has submodules, and how to treat
    /// their changes.
    private static let submoduleSettings = ".gitmodules"
    /// The files in a repository's `.git` that can say which folder its
    /// files are in, when that isn't the one its `.git` is in; git moves
    /// the setting to the second for a sparse checkout.
    private static let repositorySettings = ["config", "config.worktree"]
    /// The name of that setting there, `core.worktree`.
    private static let folderSetting = "worktree"
    /// How many fields come before the path in `git status --porcelain=v2`'s
    /// entry of a changed file.
    private static let changedFields = 8
    /// The field that says what changed in a submodule, `S<C><M><U>`: its
    /// commit, its tracked files and its untracked ones, or a dot for each.
    private static let submoduleField = 2

    /// The submodules of the repository at `top` with uncommitted changes
    /// inside them, by path. Throws when git can't list its submodules.
    static func changedSubmodules(in top: URL) throws -> [String] {
        let submodules = try submodules(ignoring: []) { arguments in
            try run(arguments, in: top)
        }
        return doubtful(submodules, in: top, ignoring: [], nested: false).filter { path in
            checkoutChange(at: top.appendingPathComponent(path), ignoring: []).hash != nil
        }
    }

    /// A hash of the changes of the folder at `root` against `commit`: the
    /// binary diff of tracked files, staged or not, then each untracked
    /// file that isn't ignored or in SwiftPM's build folder, by path and
    /// content (a symlink by its target), then the changes inside its
    /// checkouts. The files at `ignored` (paths relative to `root`) don't
    /// count. `root` is a checkout inside another when `nested`; when git
    /// can't compare one, the hash is of its files on disk. Nil when there
    /// are none.
    static func changesHash(
        in root: URL,
        against commit: String,
        ignoring ignored: [String],
        nested: Bool
    ) -> String? {
        // A submodule's own changes are read inside it, whatever the
        // repository's settings say of them, so here it is its commit.
        let command = [
            "--no-optional-locks", "-c", "core.quotepath=off", "-c", "diff.suppressBlankEmpty=false",
            "diff", commit, "--no-relative", "--ignore-submodules=dirty"
        ] + plainDiff + trackedPathspecs(ignoring: ignored)
        let diff = output(command, in: root, nested: nested)
        let listing = ["ls-files", "-z", "--others", "--exclude-standard"] + pathspecs(ignoring: ignored)
        let untracked = output(listing, in: root, nested: nested)
            .map { data in
                data.split(separator: 0).compactMap(text(of:)).sorted()
            }
        let checkouts = checkoutChanges(in: root, untracked: untracked ?? [], ignoring: ignored, nested: nested)
        // A failed listing must not read as no change, nor may a checkout's
        // failed diff. For the package itself a failed diff, such as over a
        // tracked file it may not read, has always read as an empty one.
        let isUnread = untracked == nil || checkouts == nil
        if nested ? isUnread || diff == nil : isUnread && hasSubmodules(root) {
            return FolderHash.sha256(of: root, ignoring: Set(companions(of: ignored)))
        }
        guard diff?.isEmpty == false || untracked?.isEmpty == false || checkouts?.isEmpty == false else {
            return nil
        }
        var hasher = SHA256()
        hasher.update(data: diff ?? Data())
        for path in untracked ?? [] {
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
        hasher.update(data: checkouts ?? Data())
        return ContentHash.hex(hasher.finalize())
    }

    /// The changes inside the checkouts in the folder at `root`, itself a
    /// checkout when `nested`, whose untracked files are `untracked`, but
    /// for the files at `ignored` (paths relative to `root`): for each with
    /// any, its path, its commit and the hash of its changes. A nested
    /// repository, which no commit of the folder's holds, always has some.
    /// Empty when none has; nil when git can't list the submodules.
    private static func checkoutChanges(
        in root: URL,
        untracked: [String],
        ignoring ignored: [String],
        nested: Bool
    ) -> Data? {
        let listed = try? submodules(ignoring: ignored) { arguments in
            try run(arguments, in: root, nested: nested)
        }
        guard let listed else {
            return nil
        }
        // With no list of the worktrees, one is read like any other.
        let repositories = nestedRepositories(among: untracked, in: root) { arguments in
            output(arguments, in: root, nested: nested) ?? Data()
        }
        let submodules = Set(doubtful(listed, in: root, ignoring: ignored, nested: nested))
        var changes = Data()
        for path in submodules.union(repositories).sorted() {
            let prefix = path + "/"
            let inside = ignored.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
            let change = checkoutChange(at: root.appendingPathComponent(path), ignoring: inside)
            // Another commit than the recorded one is a change of the
            // folder's own.
            guard change.hash != nil || submodules.contains(path) == false else {
                continue
            }
            for part in [path, change.commit ?? "", change.hash ?? ""] {
                changes.append(contentsOf: Data(part.utf8) + [0])
            }
        }
        return changes
    }

    /// The commit of the checkout at `folder`, nil without one, and the
    /// hash of its changes against it, nil when it has none; the files at
    /// `ignored` (paths relative to `folder`) don't count.
    private static func checkoutChange(at folder: URL, ignoring ignored: [String]) -> (commit: String?, hash: String?) {
        let top = output(["rev-parse", "--show-toplevel"], in: folder, nested: true).flatMap(text(of:))
        guard let top, let identity = FileIdentity(String(top.dropLast())), identity == FileIdentity(folder.path) else {
            return (nil, FolderHash.sha256(of: folder, ignoring: Set(companions(of: ignored))))
        }
        let commit = object(["rev-parse", "--verify", "--quiet", "HEAD"], in: folder)
        // Without a commit it is compared with a tree of no files, whose
        // name depends on how the repository hashes.
        let base = commit ?? object(["hash-object", "-t", "tree", "/dev/null"], in: folder)
        return (commit, changesHash(in: folder, against: base ?? "HEAD", ignoring: ignored, nested: true))
    }

    /// The name of the object `git <arguments>` prints in the checkout at
    /// `folder`; nil when it fails.
    private static func object(_ arguments: [String], in folder: URL) -> String? {
        output(arguments, in: folder, nested: true).flatMap(text(of:))?.trimmingCharacters(in: .newlines)
    }

    /// The paths of those of `submodules`, of the folder at `root`, that
    /// may have changes inside: all that are checked out but the ones one
    /// `git status` of the folder finds clean. It fails over a broken
    /// submodule, takes it for one that isn't checked out, or looks at the
    /// folder its repository belongs to instead, so those are left out of
    /// it and named. So is one it doesn't watch, and one that says it has
    /// submodules in it, for which git goes by its own settings; and all
    /// are when it fails all the same.
    private static func doubtful(
        _ submodules: [Submodule],
        in root: URL,
        ignoring ignored: [String],
        nested: Bool
    ) -> [String] {
        // In a submodule that isn't checked out, git would answer for the
        // repository around it.
        let present = submodules.filter { submodule in
            let folder = root.appendingPathComponent(submodule.path)
            return FileClone.isDirectory(folder) && FileClone.exists(folder.appendingPathComponent(gitEntry))
        }
        let broken = Set(present.map(\.path).filter { path in
            hasOwnRepository(root.appendingPathComponent(path)) == false
        })
        guard broken.count < present.count else {
            return present.map(\.path)
        }
        let pathspecs = trackedPathspecs(ignoring: ignored) + broken.sorted().map { ":(exclude,literal)\($0)" }
        guard let changed = try? statusOfSubmodules(in: root, pathspecs: pathspecs, nested: nested) else {
            return present.map(\.path)
        }
        return present.filter { submodule in
            let folder = root.appendingPathComponent(submodule.path)
            return changed.contains(submodule.path) || broken.contains(submodule.path) || submodule.isWatched == false
                || FileClone.exists(folder.appendingPathComponent(submoduleSettings))
        }
        .map(\.path)
    }

    /// Whether the `.git` of the submodule at `folder`, a folder or a file
    /// naming one, leads to what looks like a repository, with a HEAD, whose
    /// files are the ones in `folder`. Told without asking git, which would
    /// take a process for each; a folder this can't make out in the
    /// settings, such as a quoted one, makes it false, and git is asked.
    private static func hasOwnRepository(_ folder: URL) -> Bool {
        let entry = folder.appendingPathComponent(gitEntry)
        guard FileClone.isSpecial(entry) == false else {
            return false
        }
        var repository = entry.path
        if let text = (try? Data(contentsOf: entry)).flatMap(text(of:)), text.hasPrefix(repositoryLabel) {
            let named = text.dropFirst(repositoryLabel.count).trimmingCharacters(in: .newlines)
            repository = path(named, from: folder.path)
        }
        let identity = FileIdentity(folder.path)
        return FileClone.exists(URL(fileURLWithPath: path("HEAD", from: repository)))
            && repositorySettings.allSatisfy { name in
                folders(namedIn: path(name, from: repository)).allSatisfy { named in
                    FileIdentity(path(named, from: repository)) == identity
                }
            }
    }

    /// The folders that the git settings in `file` say a repository's files
    /// are in, as written there.
    private static func folders(namedIn file: String) -> [String] {
        let settings = (try? Data(contentsOf: URL(fileURLWithPath: file))).map(anyText(of:)) ?? ""
        return settings.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            // The section can be on the same line.
            return parts.count > 1 && parts[0].lowercased().hasSuffix(folderSetting) ? parts[1] : nil
        }
    }

    /// `path` as it is read in `folder`: from there, unless it is absolute.
    private static func path(_ path: String, from folder: String) -> String {
        path.hasPrefix("/") ? path : folder + "/" + path
    }

    /// The paths of the submodules of the folder at `root`, among the files
    /// `pathspecs` select, that `git status` finds changes inside, new
    /// files too, whatever the settings of the user or the repository say
    /// of them. One that is only at another commit isn't among them.
    private static func statusOfSubmodules(
        in root: URL,
        pathspecs: [String],
        nested: Bool
    ) throws -> Set<String> {
        // The folder's own untracked files are listed elsewhere. Unlike the
        // options, the settings also reach the `git status` this one runs
        // in each submodule.
        let command = ["--no-optional-locks"] + writingNothing + [
            "-c", "status.showUntrackedFiles=normal", "-c", "diff.ignoreSubmodules=none",
            "status", "--porcelain=v2", "-z", "--untracked-files=no", "--no-renames", "--ignore-submodules=none"
        ] + pathspecs
        let status = try run(command, in: root, nested: nested)
        // It names files from the top level, not from the folder.
        let prefix = try run(["rev-parse", "--show-prefix"], in: root, nested: nested)
        let folder = anyText(of: prefix.dropLast())
        let paths = status.split(separator: 0).compactMap(text(of:)).compactMap(changedSubmodule(entry:))
        return Set(paths.map { path in
            path.hasPrefix(folder) ? String(path.dropFirst(folder.count)) : path
        })
    }

    /// The path in `entry`, of `git status --porcelain=v2`, when it is a
    /// submodule's with changes inside. One in a merge conflict has an
    /// entry of another form, which gives no submodule's path, and is read
    /// whatever git says of it (`Submodule.isWatched`).
    private static func changedSubmodule(entry: String) -> String? {
        let fields = entry.split(separator: " ", maxSplits: changedFields, omittingEmptySubsequences: false)
        guard fields.count > changedFields, fields[submoduleField].hasPrefix("S"),
              fields[submoduleField].hasSuffix("..") == false else {
            return nil
        }
        return String(fields[changedFields])
    }

    /// Whether the repository around `root` says it has submodules, for
    /// when git can't list them.
    private static func hasSubmodules(_ root: URL) -> Bool {
        line(["rev-parse", "--show-toplevel"], in: root).map { top in
            FileClone.exists(URL(fileURLWithPath: top).appendingPathComponent(submoduleSettings))
        } ?? false
    }

    /// What `git <arguments>` prints in `directory`, or nil when it fails;
    /// for a checkout inside another (`nested`), as `run` runs it there.
    private static func output(_ arguments: [String], in directory: URL, nested: Bool) -> Data? {
        try? run(arguments, in: directory, nested: nested)
    }

    /// What `git <arguments>` prints in `directory`; for a checkout inside
    /// another (`nested`), writing nothing in its `.git`, and without the
    /// variables that name a repository, which would name the one around
    /// it. Throws `ScanError.commandFailed` when it fails.
    private static func run(_ arguments: [String], in directory: URL, nested: Bool) throws -> Data {
        guard nested else {
            return try run(arguments, in: directory)
        }
        return try ProcessRunner.run(
            executable: git,
            arguments: writingNothing + arguments,
            in: directory,
            environment: [:],
            removing: pathspecVariables.union(MutationWorkCopy.repositoryVariables)
        )
    }
}
