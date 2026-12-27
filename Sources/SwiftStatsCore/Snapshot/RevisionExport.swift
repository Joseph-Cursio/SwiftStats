//
//  RevisionExport.swift
//  SwiftStatsCore
//
//  A package as it was at a past commit (PRD §10, diff): checked out from a
//  temporary index into a temporary directory. That leaves no state in the
//  repository, unlike a worktree, and keeps every tracked file, unlike
//  `git archive`, which drops `export-ignore` paths and rewrites
//  `export-subst` files. A file whose path isn't UTF-8, which macOS
//  refuses, is left out and named to the caller. A nested package gets the
//  nearest toolchain pin above it in the repository, written just above the
//  export, so swiftly picks the toolchain it would in the working tree; a
//  scan of the export that fails under a pin is tried again without it
//  (SnapshotWorkspace's `scanExport`).
//

import Foundation

/// Exports a package directory at a commit.
enum RevisionExport {
    /// An exported package.
    struct Exported {
        /// Its directory.
        let package: URL
        /// The files it lacks, since macOS refuses their names.
        let refused: RefusedNames
    }

    /// The toolchain pin swiftly reads.
    private static let toolchainPinName = ".swift-version"

    /// The commit `revision` names, so an annotated tag names its commit;
    /// nil when it names none.
    static func commit(of revision: String, in directory: URL) -> String? {
        GitReader.line(["rev-parse", "--verify", "--quiet", "\(revision)^{commit}"], in: directory)
    }

    /// Exports the package at `packagePath` (from the repository's top
    /// level) as of `commit` into a new temporary directory and returns it
    /// with the names of the files left out (`checkOut`),
    /// with the nearest `.swift-version` above the package at that commit
    /// in the directory above it; the caller removes that directory, with
    /// `ScratchRegistry.shared.remove`, which an interruption also does. Throws
    /// when the package isn't there at that commit. Submodules are not
    /// exported.
    static func export(commit: String, packagePath: String, from directory: URL) throws -> Exported {
        let tree = packagePath.isEmpty ? commit : "\(commit):\(packagePath)"
        let manifest = packagePath.isEmpty ? "\(commit):Package.swift" : "\(commit):\(packagePath)/Package.swift"
        guard GitReader.output(["cat-file", "-e", manifest], in: directory) != nil else {
            throw ScanError.notAPackage("\(packagePath.isEmpty ? "." : packagePath) at \(commit)")
        }
        // Run from the top level: from a subdirectory, `checkout-index`
        // keeps only paths under that subdirectory, which a tree's paths are not.
        guard let topPath = GitReader.line(["rev-parse", "--show-toplevel"], in: directory) else {
            throw ScanError.notAPackage("\(directory.path), which is not in a git repository")
        }
        let top = URL(fileURLWithPath: topPath)
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("SwiftStats-\(UUID().uuidString)")
        let target = work.appendingPathComponent("package")
        let index = work.appendingPathComponent("index")
        // Registered until the caller removes it, so an interruption does.
        ScratchRegistry.shared.track(work)
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            _ = try git(["read-tree", tree], index: index, in: top)
            let refused = try checkOut(index, to: target, in: top)
            try FileManager.default.removeItem(at: index)
            if let pin = toolchainPin(above: packagePath, at: commit, in: top) {
                try pin.write(to: work.appendingPathComponent(toolchainPinName))
            }
            return Exported(package: target, refused: refused)
        } catch {
            ScratchRegistry.shared.remove(work)
            throw error
        }
    }

    /// Checks out every file of `index`, a temporary index of the repository
    /// at `top`, into the directory `target`. When that fails and some paths
    /// in the index aren't UTF-8, which macOS refuses, they are taken out of
    /// it and it is checked out once more, afresh, since git can stop at the
    /// first; that try fails for any other reason. So a file system that
    /// takes such names gets every file. Returns the files left out.
    private static func checkOut(_ index: URL, to target: URL, in top: URL) throws -> RefusedNames {
        let checkout = ["checkout-index", "--all", "--prefix=\(target.path)/"]
        do {
            _ = try git(checkout, index: index, in: top)
            return RefusedNames(paths: [])
        } catch {
            let refused = try git(["ls-files", "-z"], index: index, in: top)
                .split(separator: 0)
                .filter { GitReader.text(of: $0) == nil }
            guard refused.isEmpty == false else {
                throw error
            }
            // Through a file, since a command's arguments are text.
            let list = index.appendingPathExtension("refused")
            try Data(refused.flatMap { $0 + [0] }).write(to: list)
            _ = try git(["update-index", "-z", "--force-remove", "--stdin"], index: index, in: top, input: list)
            try FileManager.default.removeItem(at: list)
            try FileManager.default.removeItem(at: target)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            _ = try git(checkout, index: index, in: top)
            return RefusedNames(paths: refused)
        }
    }

    /// What `git <arguments>` prints in the repository at `top`, with
    /// `index` in place of the repository's own index and standard input
    /// read from the file at `input` when given.
    private static func git(_ arguments: [String], index: URL, in top: URL, input: URL? = nil) throws -> Data {
        try ProcessRunner.run(
            executable: GitReader.git,
            arguments: arguments,
            in: top,
            environment: ["GIT_INDEX_FILE": index.path],
            input: input
        )
    }

    /// The contents of the nearest `.swift-version` in a directory above
    /// `packagePath` as of `commit`; nil for a package at the top level or
    /// when there is none.
    private static func toolchainPin(above packagePath: String, at commit: String, in top: URL) -> Data? {
        guard packagePath.isEmpty == false else {
            return nil
        }
        var directories = packagePath.split(separator: "/").dropLast().map(String.init)
        while true {
            let pin = (directories + [toolchainPinName]).joined(separator: "/")
            if let data = GitReader.output(["cat-file", "blob", "\(commit):\(pin)"], in: top) {
                return data
            }
            guard directories.popLast() != nil else {
                return nil
            }
        }
    }

    /// The directory to remove once the export at `package` is scanned.
    static func workDirectory(of package: URL) -> URL {
        package.deletingLastPathComponent()
    }

    /// The toolchain pins swiftly would read for the export at `package`:
    /// the package's own and the one inherited just above it, where present.
    static func toolchainPins(of package: URL) -> [URL] {
        [package, workDirectory(of: package)]
            .map { $0.appendingPathComponent(toolchainPinName) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}
