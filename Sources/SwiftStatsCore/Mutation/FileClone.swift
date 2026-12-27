//
//  FileClone.swift
//  SwiftStatsCore
//
//  Copies single files for the mutation collector's copy (M6, design
//  §1.2): a regular file as an APFS clone where the volume allows, else as
//  a byte copy, its permissions kept; a symbolic link as a link with the
//  same target, never followed. Paths are looked at without following a
//  final link, so a link to a missing file still exists.
//
//  A file can be locked (`chflags uchg`, or Finder's Locked) or only grow
//  (`uappnd`), and then nobody can change, rename or remove it, its owner
//  included, until the flag is cleared. A copy would keep the flag, and
//  neither SwiftMutator could write its mutants in it nor SwiftStats remove
//  it, so a copied file loses it (the source keeps its own), and a removal
//  that fails clears it and tries again, for a copy an earlier version
//  made or a file the tests locked in it.
//

import Darwin
import Foundation

/// File copies and lookups that never follow a final symbolic link.
enum FileClone {
    /// The flags that keep a file from being changed or removed. The
    /// superuser's are only ever copied by a scan the superuser runs. No
    /// other flag may be cleared: without `UF_COMPRESSED` a compressed file
    /// reads as empty.
    private static let locks = UInt32(UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND)

    /// Whether anything, a dangling link included, is at `url`.
    static func exists(_ url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0
    }

    /// Whether `url` is a directory itself, not a link to one.
    static func isDirectory(_ url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0 && status.st_mode & S_IFMT == S_IFDIR
    }

    /// Whether `url` is neither a file, a directory nor a link, but a
    /// socket, a pipe or a device, which can't be copied.
    static func isSpecial(_ url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0 && [S_IFREG, S_IFDIR, S_IFLNK].contains(status.st_mode & S_IFMT) == false
    }

    /// Whether this process may read `url`: a file's bytes, a directory's
    /// entries, or a link itself.
    static func isReadable(_ url: URL) -> Bool {
        var status = stat()
        guard lstat(url.path, &status) == 0, status.st_mode & S_IFMT != S_IFLNK else {
            return true
        }
        return access(url.path, isDirectory(url) ? R_OK | X_OK : R_OK) == 0
    }

    /// Copies the file or link at `source` to `destination`, replacing
    /// what is there and making its folder; the copy isn't locked.
    static func copy(_ source: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        try remove(destination)
        try fileManager.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if let target = try? fileManager.destinationOfSymbolicLink(atPath: source.path) {
            try fileManager.createSymbolicLink(atPath: destination.path, withDestinationPath: target)
            return
        }
        // COPYFILE_CLONE clones when it can and copies otherwise, data,
        // permissions, dates and flags alike.
        guard copyfile(source.path, destination.path, nil, copyfile_flags_t(COPYFILE_CLONE)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        unlock(destination)
    }

    /// Writes `data` to `destination` as a regular file, replacing what is
    /// there (a link too) and making its folder.
    static func write(_ data: Data, to destination: URL) throws {
        try remove(destination)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: destination)
    }

    /// Removes what is at `url`, if anything, locked or not.
    static func remove(_ url: URL) throws {
        guard exists(url) else {
            return
        }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            unlockAll(at: url)
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Clears the locks on the file, folder or link at `url`. One that
    /// can't be cleared is left for the write or the removal that needs it
    /// to fail on, which says so.
    private static func unlock(_ url: URL) {
        var status = stat()
        if lstat(url.path, &status) == 0, status.st_flags & locks != 0 {
            lchflags(url.path, status.st_flags & ~locks)
        }
    }

    /// Clears the locks on what is at `url` and everything in it, and lets
    /// this user list and empty each folder, following no link. A file
    /// with another name, a hard link, is left as it is: that one may be
    /// outside `url`, in the source, and the two share their flags.
    private static func unlockAll(at url: URL) {
        var status = stat()
        guard lstat(url.path, &status) == 0 else {
            return
        }
        guard status.st_mode & S_IFMT == S_IFDIR else {
            if status.st_nlink == 1 {
                unlock(url)
            }
            return
        }
        unlock(url)
        if status.st_mode & S_IRWXU != S_IRWXU {
            chmod(url.path, status.st_mode & ~S_IFMT | S_IRWXU)
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [] {
            unlockAll(at: url.appendingPathComponent(name))
        }
    }

    /// Renames `source` to `destination`, replacing what is there; both on
    /// one volume.
    static func move(_ source: URL, to destination: URL) throws {
        try remove(destination)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(at: source, to: destination)
    }
}
