//
//  ProcessRunner+Held.swift
//  SwiftStatsCore
//
//  `ProcessRunner`'s run of a command that holds a step's lock (`StepLock`)
//  while it runs, and so must outlive a scan that is killed.
//

import Foundation

extension ProcessRunner {
    /// Runs `executable` as `runToEnd(executable:arguments:in:)` does, with
    /// `lock` as its standard input, which is empty, so it holds the lock
    /// too. Its standard output goes to a temporary file, not a pipe: when
    /// the scan is killed, writing to a pipe would end `swift build` and
    /// release the lock while its compile jobs go on.
    static func runToEnd(
        executable: String,
        arguments: [String],
        in directory: URL,
        holding lock: StepLock
    ) throws -> ProcessOutput {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftStats-stdout-\(UUID().uuidString)")
        ScratchRegistry.shared.track(file)
        defer { ScratchRegistry.shared.remove(file) }
        let finished = try runToEnd(
            executable: executable,
            arguments: arguments,
            in: directory,
            holding: lock,
            writingOutputTo: file
        )
        do {
            return finished.with(output: try Data(contentsOf: file))
        } catch {
            let command = ([executable] + arguments).joined(separator: " ")
            throw ScanError.commandFailed(command, -1, "could not read its standard output")
        }
    }
}
