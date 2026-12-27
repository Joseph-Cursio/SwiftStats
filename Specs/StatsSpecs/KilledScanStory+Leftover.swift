import Foundation
import Gherkin
@testable import SwiftStatsCore

extension KilledScanStory {
    /// A stand-in for a compile job or a test process that outlived the
    /// `swift build` or `swift test` that started it: `tail`, started by the
    /// program's name, with a file of the build directory as its argument.
    /// Like the real one's, its parent has ended.
    struct Leftover {
        /// Its process identifier.
        let identifier: pid_t
        /// The program's name.
        private let program: String
        /// How long after the second scan has taken its lock it ends; nil
        /// when it goes on.
        let seconds: Int?

        /// Whether it runs: until the shell that starts it has become
        /// `tail`, it doesn't yet.
        var isStarted: Bool {
            StartedCommand(of: identifier, where: [program].contains) != nil
        }

        /// Starts `program`'s stand-in, made in `tools`, on a file in
        /// `build`.
        init(_ program: String, in build: URL, tools: URL, endingAfter seconds: Int?) throws {
            let link = tools.appendingPathComponent(program)
            try FileManager.default.createSymbolicLink(
                at: link,
                withDestinationURL: URL(fileURLWithPath: "/usr/bin/tail")
            )
            let shell = Process()
            let output = Pipe()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = [
                "-c", "\"$@\" < /dev/null > /dev/null 2>&1 & echo $!", "sh",
                link.path, "-F", build.appendingPathComponent("out/Lib").path
            ]
            shell.standardOutput = output
            try shell.run()
            let printed = String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
            shell.waitUntilExit()
            guard let started = printed.flatMap({ pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else {
                throw StepFailure("The stand-in for \(program) didn't start.")
            }
            identifier = started
            self.program = program
            self.seconds = seconds
        }

        /// Ends it, when it hasn't ended.
        func end() {
            if isStarted {
                kill(identifier, SIGKILL)
            }
        }
    }
}
