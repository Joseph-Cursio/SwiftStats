//
//  StepLock.swift
//  SwiftStatsCore
//
//  The lock on a step that one scan at a time runs in a package: `--index`
//  (M7, design §1.2), `--coverage` or `--mutation` (M6, design §1.2). It is
//  an exclusive, non-blocking `flock` on a file in `.swiftstats/`, outside
//  the build directories so it never meets SwiftPM's own lock. A second
//  scan's step fails at once rather than waiting on SwiftPM, or removing
//  what the first one is using. Each step says how long it holds it.
//
//  The step passes the lock to the commands that build or test, as their
//  standard input (`ProcessRunner`), and a `flock` lasts until the last
//  process that has it lets go. So a scan that ends in any way of its own
//  releases it, and when a scan is killed outright (SIGKILL), which leaves
//  such a command running, the lock stays held until that command ends, and
//  the next scan says so (issue 62). SwiftPM doesn't pass its standard
//  input on, so the lock is the command's, not its compile jobs' or test
//  processes'. Test processes outlive it when it is sent SIGTERM or SIGKILL,
//  but not SIGINT (`StopPolicy`), so that is what the refusal says to send.
//  Compile jobs already started outlive it whichever it is sent, and end by
//  themselves.
//
//  The file records the scan that took the lock. While that one runs, a
//  scan that is refused says that another is running, and otherwise it
//  names the commands left behind. An earlier SwiftStats recorded nothing
//  and passed the lock to nothing, so then too it is another scan.
//
//  Only `EWOULDBLOCK` means another holder: a volume without `flock`
//  support (`ENOTSUP`, or `ENOLCK` on NFS without its lock daemon) is
//  reported as the error it is, never as another scan.
//

import Foundation

/// A held lock on a step of a scan.
struct StepLock: Sendable {
    /// A step that has a lock.
    enum Step: String, Sendable {
        /// `--index`.
        case index
        /// `--coverage`.
        case coverage
        /// `--mutation`.
        case mutation

        /// The lock file's path from `.swiftstats/`.
        var path: String {
            switch self {
            case .index, .coverage:
                "\(rawValue).lock"

            case .mutation:
                "\(MutationDirectory.name)/\(MutationDirectory.lockName)"
            }
        }

        /// The scan that takes the step.
        var command: String {
            "scan --\(rawValue)"
        }
    }

    /// The lock file's open descriptor, which holds the `flock`.
    private let descriptor: Int32

    /// The lock as a command's standard input, which is at its end: the
    /// command then holds the lock too, for as long as it runs.
    var standardInput: FileHandle {
        FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
    }

    /// Takes the lock on `step` in the package whose `.swiftstats/` is
    /// `directory`, creating the file when missing; a failure when a
    /// process (or another open of the file in this one) holds it, the
    /// file can't be opened, or it can't be locked for another reason,
    /// which the failure names.
    init(_ step: Step, in directory: URL) throws(CoverageFailure) {
        let file = directory.appendingPathComponent(step.path)
        let place = "\(StoreLocation.directoryName)/\(step.path)"
        let opened = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR | S_IRGRP | S_IROTH)
        guard opened >= 0 else {
            throw CoverageFailure(description: "could not open \(place)")
        }
        guard flock(opened, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(opened)
            guard code == EWOULDBLOCK else {
                throw CoverageFailure(description: "could not lock \(place): \(String(cString: strerror(code)))")
            }
            throw CoverageFailure(description: Self.heldReason(step, file: file))
        }
        descriptor = opened
        // Written through the descriptor, which leaves it at the file's
        // end, where a command that reads its standard input finds nothing.
        let record = Data(((RunningProcess(getpid())?.record ?? "") + "\n").utf8)
        ftruncate(opened, 0)
        _ = record.withUnsafeBytes { write(opened, $0.baseAddress, $0.count) }
    }

    /// Why `step`'s lock can't be taken when the scan that took it no longer
    /// runs and left `leftovers` running, each a process or, negative, a
    /// process group, as `kill` takes them; with none known, as when the scan
    /// still runs, another scan has it.
    static func heldReason(_ step: Step, leftovers: [pid_t]) -> String {
        guard leftovers.isEmpty == false else {
            return "another \(step.command) is running in this package"
        }
        // After `--`, a negative number isn't taken for an option.
        let arguments = (leftovers.contains { $0 < 0 } ? "-- " : "")
            + leftovers.map(String.init).joined(separator: " ")
        let isOne = leftovers.count == 1
        return "\(isOne ? "a process" : "processes") an earlier \(step.command) started "
            + "\(isOne ? "is" : "are") still running; stop \(isOne ? "it" : "them") with `kill -INT \(arguments)`, "
            + "or wait for \(isOne ? "it" : "them") to end, then scan again"
    }

    /// Why `step`'s lock, on `file`, can't be taken now. The commands are
    /// looked up before the record is read: a scan records itself before it
    /// starts one, so one found here is never taken for an earlier scan's.
    private static func heldReason(_ step: Step, file: URL) -> String {
        let commands = RunningProcess.signalTargets(reading: file)
        return heldReason(step, leftovers: isScanRunning(recordedIn: file) ? [] : commands)
    }

    /// Whether the scan that last took the lock on `file` still runs.
    private static func isScanRunning(recordedIn file: URL) -> Bool {
        guard let text = try? String(contentsOf: file, encoding: .utf8),
              let identifier = text.split(separator: " ").first.flatMap({ pid_t($0) }) else {
            return false
        }
        return RunningProcess(identifier)?.record == text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Releases the lock, whatever still has it, and closes its
    /// descriptor; called once.
    func release() {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}
