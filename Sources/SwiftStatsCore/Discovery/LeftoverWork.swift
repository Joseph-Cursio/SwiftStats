//
//  LeftoverWork.swift
//  SwiftStatsCore
//
//  The compile jobs and test processes that an earlier scan left running in
//  a step's build directory, for `StepLock`. SwiftPM starts each in a
//  process group of its own, and doesn't hand the step's lock on to it, so
//  neither a signal to SwiftPM nor the lock says anything about it. Two
//  things leave them: Ctrl-C, since `swift build` may end before the
//  compile jobs it has started do; and the end of a killed scan's command
//  by SIGTERM or SIGKILL, which reaches none of them.
//
//  A process counts when it is the user's own, its program is a compiler, a
//  linker or a test runner, and one of its arguments is a path in the build
//  directory: the file it writes, its response file (`@<path>`), or the
//  test bundle it runs (seen with Swift 6.4, building with Swift Build and
//  with SwiftPM's own build system). A job of the latter whose command line
//  is too long, with about a megabyte of source paths, has only a response
//  file in the temporary folder, so the arguments that holds count too
//  (`ResponseFile`). SwiftMutator starts Swift Testing's runner through a
//  link it makes for each of its workers, `<project>_mutated` or
//  `<project>_mutated_worker<n>` followed by `.swiftpm-testing-helper`, so
//  a process is known by that ending too, and not by where the link leads:
//  the link may be gone. It starts XCTest's by its own name. So an editor
//  or a `tail` with a log open doesn't count, nor SwiftPM, nor an indexing
//  service, nor anything that works in another directory, such as the
//  user's own build in `.build`. Nor do this scan's own processes. Nothing
//  here signals a process.
//
//  An earlier scan may have been given the package by another path, through
//  a symbolic link for one, and Foundation writes `/private/tmp` as `/tmp`.
//  So the directory an argument names is compared as a file, not as text.
//

import Foundation

/// What an earlier scan left running in a build directory.
struct LeftoverWork {
    /// How long each kind of process gets to end by itself before a scan is
    /// refused, in seconds.
    struct Patience {
        /// The compile jobs' time in a scan.
        private static let jobSeconds: TimeInterval = 10
        /// The test processes' time in a scan.
        private static let testSeconds: TimeInterval = 1

        /// What a scan gives them. Compile jobs left by Ctrl-C ended within
        /// 8 seconds on a machine with several times more to do than it has
        /// processors. Test processes left by a killed scan run on for as
        /// long as their tests do, so they only get the time that one being
        /// stopped takes to end.
        static let standard = Self(jobs: jobSeconds, tests: testSeconds)

        /// The compilers and linkers' time.
        let jobs: TimeInterval
        /// The test runners' time.
        let tests: TimeInterval
    }

    /// A process an earlier scan left running.
    struct Found: Equatable {
        /// Its identifier.
        let identifier: pid_t
        /// Whether it runs tests, rather than compiles or links.
        let isTestRunner: Bool
    }

    /// The compilers and linkers, by the names they are started by.
    private static let jobs: Set<String> = [
        "swift-frontend", "swift-driver", "swiftc", "clang", "clang++", "cc", "c++", "clang-stat-cache", "ld",
        "ld-classic", "libtool", "ar", "dsymutil"
    ]
    /// The test runners: Swift Testing's and XCTest's.
    private static let testRunners: Set<String> = ["swiftpm-testing-helper", "xctest"]
    /// What ends the name of SwiftMutator's link to Swift Testing's.
    private static let testRunnerLinkSuffix = ".swiftpm-testing-helper"
    /// How often to look whether they have ended, in microseconds.
    private static let pollInterval: useconds_t = 200_000

    /// The build directory.
    private let directory: FileIdentity
    /// The names the build directory's path may end in.
    private let names: Set<String>

    /// What an earlier scan left running in `directory`; nil when there is
    /// no such directory, so nothing works in it.
    init?(in directory: URL) {
        guard let identity = FileIdentity(directory.path), let resolved = realpath(directory.path, nil) else {
            return nil
        }
        defer { free(resolved) }
        self.directory = identity
        names = [directory.lastPathComponent, URL(fileURLWithPath: String(cString: resolved)).lastPathComponent]
    }

    /// Whether a program started by `name` runs tests.
    private static func isTestRunner(_ name: String) -> Bool {
        testRunners.contains(name) || name.hasSuffix(testRunnerLinkSuffix)
    }

    /// Whether a program started by `name` compiles, links or runs tests.
    private static func isCounted(_ name: String) -> Bool {
        jobs.contains(name) || isTestRunner(name)
    }

    /// Those running now, in the order of their identifiers.
    func running() -> [Found] {
        RunningProcess.ofUser().compactMap { identifier in
            guard let command = StartedCommand(of: identifier, where: Self.isCounted),
                  worksInside(command.arguments),
                  RunningProcess(identifier)?.isDescendant == false else {
                return nil
            }
            return Found(identifier: identifier, isTestRunner: Self.isTestRunner(command.program))
        }
    }

    /// Those that still run once they have had the time `patience` gives
    /// them; none as soon as all have ended. It looks again from the start
    /// each time, since a compiler driver may start a job as it ends.
    func running(after patience: Patience) -> [Found] {
        let start = ContinuousClock.now
        while true {
            let left = running()
            let hasTests = left.contains(where: \.isTestRunner)
            let limit = Duration.seconds(hasTests ? patience.tests : patience.jobs)
            guard left.isEmpty == false, start.duration(to: .now) < limit else {
                return left
            }
            // An interruption ends the scan meanwhile (`InterruptCleanup`).
            usleep(Self.pollInterval)
        }
    }

    /// Whether one of `arguments`, or of those in a response file among
    /// them, is a path in the directory. The files are read last: mostly
    /// their own paths say it.
    private func worksInside(_ arguments: [String]) -> Bool {
        arguments.contains(where: isInside) || arguments.contains { argument in
            argument.hasPrefix("@/")
                && ResponseFile(at: String(argument.dropFirst()))?.arguments.contains(where: isInside) == true
        }
    }

    /// Whether `argument` is the path of something in the directory, or of
    /// the directory itself, or a response file's there.
    private func isInside(_ argument: String) -> Bool {
        let path = argument.hasPrefix("@") ? argument.dropFirst() : argument[...]
        guard path.hasPrefix("/") else {
            return false
        }
        // Only a folder with the directory's name is looked up.
        let parts = path.split(separator: "/")
        return parts.indices.contains { index in
            names.contains(String(parts[index]))
                && FileIdentity("/" + parts[...index].joined(separator: "/")) == directory
        }
    }
}
