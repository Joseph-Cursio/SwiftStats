import Foundation
@testable import SwiftStatsCore
import Testing

/// A collector's failure reason quotes the command that failed as one
/// Markdown code span (U15), so a command holding a backtick stays one span
/// in the collectors table: a coverage command whose arguments hold one,
/// run or not started, and a tool whose path holds one.
@Suite("Collector reason code spans")
struct CollectorReasonSpanTests {
    /// Arguments for `swift test` holding a backtick, as a `--skip` regex
    /// aimed at a Swift Testing ID can.
    private static let arguments = ["--skip", "`two words`"]

    @Test("a failing swift test whose arguments hold a backtick is one code span in the reason")
    func coverageArguments() throws {
        var scenario = try FakeToolchain.recorded()
        scenario.profiles = []
        scenario.testStatus = 1
        scenario.testError = "error: no tests found\n"
        let prepare = { (_: URL) in /* Nothing to prepare. */ }
        try CoverageHarness.run(scenario, arguments: Self.arguments, prepare: prepare) { outcome in
            #expect(outcome.run.status.state == .failed)
            #expect(outcome.run.status.reason == """
                `` swift test --skip-build --build-system swiftbuild --enable-code-coverage --scratch-path <build> \
                --event-stream-output-path <build>/swiftstats-events.jsonl --skip `two words` `` \
                exited with status 1: `error: no tests found`
                """)
        }
    }

    @Test("a coverage command that can't be started, its arguments holding a backtick, is one code span")
    func coverageLaunch() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NoPackage-\(UUID().uuidString)")
        let command = CoverageCommand(
            root: root,
            build: root.appendingPathComponent("build"),
            toolchain: nil,
            lock: nil
        )
        let missing = root.appendingPathComponent("bin/swift")
        let invocation = ["test"] + Self.arguments

        let reason: String
        do {
            _ = try command.runToEnd(missing, invocation, display: command.display(missing, invocation))
            reason = ""
        } catch {
            reason = String(describing: error)
        }

        #expect(reason.hasPrefix("`` swift test --skip `two words` `` could not be run: "))
    }

    @Test("a failing SwiftLint whose path holds a backtick names its command as one code span in the reason")
    func toolPath() throws {
        let package = try TemporaryPackage(["Sources/Lib/Store.swift": "func one() -> Int { 1 }\n"])
        defer { package.remove() }
        let made = try FakeTool.make(outputs: [""], errorText: "Error: broke\n", statuses: [1])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Fake`Tool-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: made.deletingLastPathComponent(), to: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = folder.appendingPathComponent(made.lastPathComponent)

        let report = try package.scan(tools: ToolLocator { $0 == "swiftlint" ? tool : nil })

        let status = try #require(report.collectors.first { $0.name == "swiftlint" })
        #expect(status.state == .failed)
        #expect(status.reason == "``\(tool.path) version`` exited with status 1: `Error: broke`")
    }

    @Test("a failed command's description fences the command by its longest backtick run")
    func commandFailed() {
        let failure = ScanError.commandFailed("/tmp/a`b/swiftlint lint", 1, "x")

        #expect(failure.description == "``/tmp/a`b/swiftlint lint`` exited with status 1: `x`")
        #expect(AdapterResult.failed("swiftlint", error: failure, options: []).status.reason == failure.description)
        #expect(ScanError.commandFailed("swiftlint lint", 2, "y").description
            == "`swiftlint lint` exited with status 2: `y`")
    }
}
