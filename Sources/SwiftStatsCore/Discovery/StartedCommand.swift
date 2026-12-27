//
//  StartedCommand.swift
//  SwiftStatsCore
//
//  The command a running process was started with, as `ps` shows it, for
//  `LeftoverWork`. The system keeps it in the process's own memory
//  (`KERN_PROCARGS2`): the number of arguments, the path of the program,
//  then each argument and each environment variable, all ended by a zero
//  byte. The environment isn't read.
//

import Foundation

/// The program and arguments a process was started with.
struct StartedCommand: Equatable, Sendable {
    /// The name of the program's file, as it was started: a link's own.
    let program: String
    /// The arguments after the program's name; one that isn't UTF-8 is
    /// empty.
    let arguments: [String]

    /// What the process `identifier` was started with; nil when its
    /// program's name isn't one `isWanted`, or it can't be read, as when it
    /// has ended or is another user's.
    init?(of identifier: pid_t, where isWanted: (String) -> Bool) {
        var name = [CTL_KERN, KERN_PROCARGS2, identifier]
        var size = 0
        guard sysctl(&name, UInt32(name.count), nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, UInt32(name.count), &bytes, &size, nil, 0) == 0 else {
            return nil
        }
        self.init(bytes.prefix(size), where: isWanted)
    }

    /// What `bytes`, as `KERN_PROCARGS2` gives them, hold; nil when they
    /// aren't laid out so, or the program's name isn't one `isWanted`. The
    /// arguments are read only then: a user has hundreds of processes.
    init?(_ bytes: ArraySlice<UInt8>, where isWanted: (String) -> Bool) {
        let countSize = MemoryLayout<Int32>.size
        guard bytes.count > countSize else {
            return nil
        }
        let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        let path = bytes.dropFirst(countSize).prefix { $0 != 0 }
        guard count > 0,
              let name = String(bytes: path, encoding: .utf8)?.split(separator: "/").last.map(String.init),
              isWanted(name) else {
            return nil
        }
        // Zero bytes fill up what is between the path and the arguments.
        let texts = bytes[path.endIndex...].drop { $0 == 0 }
            .split(separator: 0, maxSplits: count, omittingEmptySubsequences: false)
            .prefix(count)
        program = name
        arguments = texts.dropFirst().map { String(bytes: $0, encoding: .utf8) ?? "" }
    }
}
