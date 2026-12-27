import Foundation
@testable import SwiftStatsCore

/// A process whose parent has ended, as a compile job's or a test process's
/// has once `swift build` or `swift test` is stopped before it: `tail`,
/// which waits, started by a name of the test's choosing.
struct OrphanProcess {
    /// An orphan that didn't start.
    struct NotStarted: Error {}

    /// How long it may take to start, on a machine with much else to do.
    private static let startTimeout: TimeInterval = 120
    /// How often to look, in microseconds.
    private static let pollInterval: useconds_t = 10_000

    /// Its process identifier.
    let identifier: pid_t
    /// The folder of the link it was started by.
    private let folder: URL

    /// Starts `tail` as `program` with `arguments` after `-F`, which lets
    /// them name files that don't exist.
    init(named program: String, arguments: [String]) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("OrphanProcess-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let link = folder.appendingPathComponent(program)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/usr/bin/tail"))
        let shell = Process()
        let output = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "\"$@\" < /dev/null > /dev/null 2>&1 & echo $!", "sh", link.path, "-F"] + arguments
        shell.standardOutput = output
        try shell.run()
        let printed = String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        shell.waitUntilExit()
        guard let started = pid_t(printed.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw NotStarted()
        }
        identifier = started
        // Until then it is still the shell's copy of itself.
        let deadline = Date().addingTimeInterval(Self.startTimeout)
        while StartedCommand(of: started, where: [program].contains) == nil {
            guard Date() < deadline else {
                end()
                throw NotStarted()
            }
            usleep(Self.pollInterval)
        }
    }

    /// Runs `body` with a new orphan, which has ended when it returns.
    static func with<Value>(
        _ program: String,
        _ arguments: [String],
        _ body: (Self) throws -> Value
    ) throws -> Value {
        let orphan = try Self(named: program, arguments: arguments)
        defer { orphan.end() }
        return try body(orphan)
    }

    /// Ends it and removes its link.
    func end() {
        kill(identifier, SIGKILL)
        try? FileManager.default.removeItem(at: folder)
    }
}
