//
//  FileIdentity.swift
//  SwiftStatsCore
//
//  Which file or directory a path leads to, whatever way the path is
//  written: through a symbolic link, or with other letter case where the
//  volume ignores it.
//

import Foundation

/// A file or directory, as its volume numbers it.
struct FileIdentity: Equatable, Sendable {
    /// The volume.
    private let device: dev_t
    /// The number there.
    private let inode: ino_t

    /// What is at `path`, links followed; nil when nothing is, or it can't
    /// be looked up.
    init?(_ path: String) {
        var status = stat()
        guard stat(path, &status) == 0 else {
            return nil
        }
        device = status.st_dev
        inode = status.st_ino
    }
}
