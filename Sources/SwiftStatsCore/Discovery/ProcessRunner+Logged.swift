//
//  ProcessRunner+Logged.swift
//  SwiftStatsCore
//
//  `ProcessRunner`'s logged run, for a command that prints for hours: both
//  its output streams are appended to a log (`LoggedRun`).
//

import Foundation

extension ProcessRunner {
    /// Runs `executable` with `arguments` in `directory` to its end, in this
    /// process's environment changed by `environment`, with standard input
    /// empty (`logging`'s lock, which it then holds too, or `/dev/null`
    /// without one) and standard output and standard error both
    /// appended to `logging`'s log, which must exist: a run that prints
    /// for hours (SwiftMutator, M6) never fills memory or a pipe. An
    /// interruption stops it by `logging`'s policy, then does its
    /// `afterStop` work. Returns how it ended,
    /// whatever its status; throws `ScanError.commandFailed` only when it
    /// can't start or the log can't be opened.
    static func runLogged(
        executable: String,
        arguments: [String],
        in directory: URL,
        environment: ProcessEnvironment,
        logging: LoggedRun
    ) throws -> ProcessTermination {
        let command = ([executable] + arguments).joined(separator: " ")
        let log = logging.log
        // Opened to append, so whatever else writes the log between runs
        // is never overwritten.
        let descriptor = open(log.path, O_WRONLY | O_APPEND)
        guard descriptor >= 0, let nothing = FileHandle(forReadingAtPath: "/dev/null") else {
            if descriptor >= 0 {
                close(descriptor)
            }
            throw ScanError.commandFailed(command, -1, "could not open \(log.path)")
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer {
            try? handle.close()
            try? nothing.close()
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let inherited = ProcessInfo.processInfo.environment
        if environment.changes(inherited) {
            process.environment = environment.applied(to: inherited)
        }
        process.standardInput = logging.lock?.standardInput ?? nothing
        process.standardOutput = handle
        process.standardError = handle
        do {
            try ScratchRegistry.shared.start(process, stop: logging.stop, afterStop: logging.afterStop)
        } catch {
            throw ScanError.commandFailed(command, -1, error.localizedDescription)
        }
        process.waitUntilExit()
        ScratchRegistry.shared.finished(process)
        return ProcessTermination(process)
    }
}
