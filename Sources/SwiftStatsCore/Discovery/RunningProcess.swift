//
//  RunningProcess.swift
//  SwiftStatsCore
//
//  A process that runs now, as the system describes it, for `StepLock` and
//  `LeftoverWork`: which one it is, by its identifier and when it started,
//  since the system gives an ended process's identifier to a later one;
//  whether this process started it; and which processes the user has, or
//  have a file as their standard input. Another user's processes can't be
//  looked at, and count as not running. Nor does one that has ended and
//  whose parent hasn't asked for its status.
//

import Foundation

/// A process that runs now.
struct RunningProcess: Equatable, Sendable {
    /// How many processes that have a file open are looked at.
    private static let openerLimit = 64
    /// Room for the user's processes that start between asking how many
    /// there are and listing them.
    private static let listingMargin = 64

    /// Its identifier.
    let identifier: pid_t
    /// Its parent's identifier.
    let parent: pid_t
    /// Its process group's identifier: that of the process leading it.
    private let group: pid_t
    /// When it started, in seconds and microseconds since 1970.
    private let started: (seconds: UInt64, microseconds: UInt64)

    /// What tells it from every other process, on one line.
    var record: String {
        "\(identifier) \(started.seconds) \(started.microseconds)"
    }

    /// Whether this process started it, or started one that did. One whose
    /// parent has ended has the system's first process, 1, as its parent.
    var isDescendant: Bool {
        var ancestor = Self(parent)
        while let current = ancestor, current.identifier > 1 {
            guard current.identifier != getpid() else {
                return true
            }
            ancestor = Self(current.parent)
        }
        return false
    }

    /// The process `identifier`; nil when none runs, or it can't be looked
    /// at.
    init?(_ identifier: pid_t) {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(identifier, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }
        self.identifier = identifier
        parent = pid_t(info.pbi_ppid)
        group = pid_t(info.pbi_pgid)
        started = (info.pbi_start_tvsec, info.pbi_start_tvusec)
    }

    /// Whether two values are of one process.
    static func == (first: Self, second: Self) -> Bool {
        first.record == second.record
    }

    /// The identifiers of the user's processes, sorted; none when the system
    /// doesn't say.
    static func ofUser() -> [pid_t] {
        let stride = MemoryLayout<pid_t>.stride
        let size = proc_listpids(UInt32(PROC_UID_ONLY), geteuid(), nil, 0)
        guard size > 0 else {
            return []
        }
        var found = [pid_t](repeating: 0, count: Int(size) / stride + listingMargin)
        let filled = proc_listpids(UInt32(PROC_UID_ONLY), geteuid(), &found, Int32(found.count * stride))
        return found.prefix(max(0, Int(filled)) / stride).sorted()
    }

    /// What `kill` takes to signal every process whose standard input is
    /// `file`, by identifier: each one that none of the others started, or
    /// the group it leads, as a negative number, when that holds another, as
    /// when a script runs the command. None when the system doesn't say.
    static func signalTargets(reading file: URL) -> [pid_t] {
        var status = stat()
        guard stat(file.path, &status) == 0 else {
            return []
        }
        var found = [pid_t](repeating: 0, count: openerLimit)
        let stride = MemoryLayout<pid_t>.stride
        let size = proc_listpidspath(
            UInt32(PROC_ALL_PIDS),
            0,
            file.path,
            0,
            &found,
            Int32(openerLimit * stride)
        )
        let readers = found.prefix(max(0, Int(size)) / stride)
            .filter { hasStandardInput($0, device: status.st_dev, inode: status.st_ino) }
            .sorted()
            .compactMap(Self.init)
        let identifiers = Set(readers.map(\.identifier))
        return readers.filter { identifiers.contains($0.parent) == false }.map { first in
            let leadsOthers = readers.contains { $0 != first && $0.group == first.identifier }
            return leadsOthers ? -first.identifier : first.identifier
        }
    }

    /// Whether the standard input of the process `identifier` is the file
    /// `inode` on `device`.
    private static func hasStandardInput(_ identifier: pid_t, device: dev_t, inode: ino_t) -> Bool {
        var info = vnode_fdinfo()
        let size = Int32(MemoryLayout<vnode_fdinfo>.size)
        guard proc_pidfdinfo(identifier, STDIN_FILENO, PROC_PIDFDVNODEINFO, &info, size) == size else {
            return false
        }
        let input = info.pvi.vi_stat
        return input.vst_dev == UInt32(bitPattern: device) && input.vst_ino == inode
    }
}
