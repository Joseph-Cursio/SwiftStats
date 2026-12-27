//
//  MutationWorkCopy+LeftOut.swift
//  SwiftStatsCore
//
//  What a failed warm build says of the copy it ran in (issue 63): what
//  the package builds with in place and the copy may lack. A clone holds
//  the package's repository and nothing outside it, such as a local
//  package beside it, which a relative path then doesn't lead to, though an
//  absolute one does; what git ignores is mostly missing (the copy takes
//  the files SwiftMutator lists all the same, and a checkout's inside it),
//  and git checks it out with the user's settings but not the repository's
//  own. So the files git ignores that aren't in it are named, folders
//  wholly ignored as one, the package's first and hidden ones last; so are
//  the files of a checkout inside it that the copy couldn't read. The
//  ignored ones are listed only once a build has failed, and a listing that
//  fails names none: the build's own failure is what matters. A whole copy
//  of a package outside git holds the package's folder alone.
//

import Foundation

extension MutationWorkCopy {
    /// The most left-out files and folders a failure names.
    private static let namedLeftOut = 5
    /// What Finder writes in a folder, which no build needs.
    private static let finderFile = ".DS_Store"

    /// The files of the repository at `top` that git ignores and `clone`,
    /// its copy, lacks, a wholly ignored folder as one path ending in `/`:
    /// those of the package at `packagePath` first, and hidden ones last.
    /// None when git can't list them.
    static func leftOut(of top: URL, packagePath: String, in clone: URL) -> [String] {
        let listed = try? paths(
            "ls-files",
            ["--no-optional-locks", "ls-files", "-z", "--others", "--ignored", "--exclude-standard", "--directory"],
            in: top,
            named: "<repository>"
        )
        var folder: String?
        var leftOut: [String] = []
        // A folder sorts just before what it holds, which git lists too.
        for path in (listed ?? []).sorted() {
            if let folder, path.hasPrefix(folder) {
                continue
            }
            folder = path.hasSuffix("/") ? path : nil
            if isOurs(path) == false, lacks(clone, path, of: top) {
                leftOut.append(path)
            }
        }
        let package = packagePath.isEmpty ? "" : packagePath + "/"
        return leftOut
            .map { path in
                let isHidden = path.split(separator: "/").contains { $0.hasPrefix(".") }
                return (isHidden ? 1 : 0, path.hasPrefix(package) ? 0 : 1, path)
            }
            .sorted { $0 < $1 }
            .map(\.2)
    }

    /// Whether the ignored `path` is one no build in the copy needs from
    /// the work tree: SwiftStats' folder, one SwiftMutator never lists (a
    /// build's own among them), or Finder's file.
    private static func isOurs(_ path: String) -> Bool {
        isPruned(path) || path.split(separator: "/").contains { $0 == StoreLocation.directoryName || $0 == finderFile }
    }

    /// Whether `clone` lacks the file at `path` of the repository at `top`,
    /// or any file of the folder there: a file git ignores can be in the
    /// copy, since SwiftMutator lists Swift files whatever git says.
    private static func lacks(_ clone: URL, _ path: String, of top: URL) -> Bool {
        guard path.hasSuffix("/") else {
            return FileClone.exists(clone.appendingPathComponent(path)) == false
        }
        let folder = top.appendingPathComponent(path)
        let copied = clone.appendingPathComponent(path)
        do {
            try MutationProjectFiles.walk(folder, excluding: isOurs, skippingCheckouts: false) { file, isDirectory in
                if isDirectory == false, FileClone.exists(copied.appendingPathComponent(file)) == false {
                    throw CancellationError()
                }
            }
            return false
        } catch {
            // The first file it lacks ends the walk, as does a folder that
            // can't be read, which the copy can't hold either.
            return true
        }
    }

    /// The first of `paths`, with how many more there are.
    private static func named(_ paths: [String]) -> String {
        paths.prefix(namedLeftOut).map(MarkdownCode.span).joined(separator: ", ")
            + (paths.count > namedLeftOut ? " and \(paths.count - namedLeftOut) more" : "")
    }

    /// What the copy of the package at `packageRoot`, whose state is `git`,
    /// may lack that the package builds with in place, as a failed build's
    /// reason says it.
    func leftOutNote(packageRoot: URL, git: GitState) -> String {
        guard let top = Self.clonedRepository(of: packageRoot, git: git) else {
            return "the copy it ran in holds only the package's own folder, so a local package outside it that is "
                + "given by a relative path is missing"
        }
        let held = "the copy it ran in holds only this repository, so a local package outside it that is given by a "
            + "relative path is missing, and so are most files git ignores and the repository's own settings, such as "
            + "core.autocrlf"
        let clone = work.appendingPathComponent(top.lastPathComponent)
        let leftOut = Self.leftOut(of: top, packagePath: git.packagePath, in: clone)
        let place = git.packagePath.isEmpty ? "" : ", from the repository's top folder"
        return ([held] + [("git ignores them", leftOut), ("they can't be read", unread)]
            .filter { $0.1.isEmpty == false }
            .map { why, paths in "Left out, since \(why)\(place): " + Self.named(paths) })
            .joined(separator: ". ")
    }
}
