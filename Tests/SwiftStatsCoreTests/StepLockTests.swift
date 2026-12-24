import Foundation
@testable import SwiftStatsCore
import Testing

/// The lock on a step that one scan at a time runs in a package: what holds
/// it, and what a scan that can't take it says (issue 62).
@Suite("Step lock")
struct StepLockTests {
    /// Every step that has a lock.
    private static let steps: [StepLock.Step] = [.index, .coverage, .mutation]
    /// What a scan that no longer runs recorded, longer than any other.
    private static let endedScan = "999999999 1000000000000 1000000"
    /// What a scan recorded whose process identifier a later process, this
    /// one, was given.
    private static let reusedIdentifier = "\(getpid()) 1 1"

    /// A new `.swiftstats/` with the mutation folder in it.
    private static func directory() throws -> URL {
        let made = FileManager.default.temporaryDirectory.appendingPathComponent("StepLock-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: made.appendingPathComponent(MutationDirectory.name),
            withIntermediateDirectories: true
        )
        return made
    }

    /// Why `step`'s lock in `directory` can't be taken now; nil when it
    /// can, after releasing it again.
    private static func refusal(taking step: StepLock.Step, in directory: URL) -> String? {
        do {
            try StepLock(step, in: directory).release()
            return nil
        } catch {
            return error.description
        }
    }

    /// The inode of the file at `path` in the package at `root`.
    private static func inode(of path: String, in root: URL) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent(path).path)
        return "\(try #require(attributes[.systemFileNumber] as? Int))"
    }

    /// The text of the file at `path` in the package at `root`, trimmed.
    private static func text(of path: String, in root: URL) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @Test(
        "a process a killed scan started keeps the lock, and the refusal names it, until it ends",
        arguments: steps, [endedScan, reusedIdentifier]
    )
    func leftRunning(step: StepLock.Step, record: String) throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // What the system does when a scan is killed: its descriptor is
        // closed, with no unlocking, while its command keeps its own.
        let file = directory.appendingPathComponent(step.path)
        try Data("\(record)\n".utf8).write(to: file)
        let descriptor = open(file.path, O_RDWR | O_CLOEXEC)
        try #require(descriptor >= 0 && flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/bin/sleep")
        command.arguments = ["60"]
        command.standardInput = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        try command.run()
        defer { command.terminate() }
        close(descriptor)

        let refusal = Self.refusal(taking: step, in: directory)
        command.terminate()
        command.waitUntilExit()

        #expect(refusal == """
            a process an earlier scan --\(step.rawValue) started is still running; stop it with \
            `kill -INT \(command.processIdentifier)`, or wait for it to end, then scan again
            """)
        #expect(Self.refusal(taking: step, in: directory) == nil)
    }

    @Test("a scan that still runs is another scan, though its commands hold the lock too", arguments: steps)
    func anotherScan(step: StepLock.Step) throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // What an earlier scan recorded is no part of the new record.
        try Data("\(Self.endedScan)\n".utf8).write(to: directory.appendingPathComponent(step.path))
        let lock = try StepLock(step, in: directory)
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/bin/sleep")
        command.arguments = ["60"]
        command.standardInput = lock.standardInput
        try command.run()
        defer { command.terminate() }

        let held = Self.refusal(taking: step, in: directory)
        // A step that ends lets go for whatever it started, too.
        lock.release()

        #expect(held == "another scan --\(step.rawValue) is running in this package")
        #expect(command.isRunning)
        #expect(Self.refusal(taking: step, in: directory) == nil)
    }

    @Test("a refusal names no process that only has the lock file open, nor an earlier SwiftStats' scan")
    func notLeftovers() throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // An earlier SwiftStats: a lock held, nothing recorded, and no
        // command holding it too.
        let file = directory.appendingPathComponent(StepLock.Step.index.path)
        let descriptor = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        try #require(descriptor >= 0 && flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        defer { close(descriptor) }
        let reader = Process()
        reader.executableURL = URL(fileURLWithPath: "/usr/bin/tail")
        reader.arguments = ["-f", file.path]
        reader.standardOutput = FileHandle.nullDevice
        try reader.run()
        defer { reader.terminate() }

        #expect(Self.refusal(taking: .index, in: directory) == "another scan --index is running in this package")
    }

    @Test("the refusal names every process left, and says another scan when it knows of none")
    func wording() {
        #expect(StepLock.heldReason(.index, leftovers: [7]) == """
            a process an earlier scan --index started is still running; stop it with `kill -INT 7`, or wait for it \
            to end, then scan again
            """)
        #expect(StepLock.heldReason(.index, leftovers: [7, 9]) == """
            processes an earlier scan --index started are still running; stop them with `kill -INT 7 9`, or wait for \
            them to end, then scan again
            """)
        #expect(StepLock.heldReason(.index, leftovers: [-7]) == """
            a process an earlier scan --index started is still running; stop it with `kill -INT -- -7`, or wait for \
            it to end, then scan again
            """)
        #expect(StepLock.heldReason(.index, leftovers: []) == "another scan --index is running in this package")
    }

    @Test("a process is known again by its start, and one that ended isn't found, and a script stands for its group")
    func runningProcesses() throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("input")
        try Data().write(to: file)
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/bin/sh")
        command.arguments = ["-c", "/bin/sleep 60 <&0 & echo; wait"]
        command.standardInput = try FileHandle(forReadingFrom: file)
        let started = Pipe()
        command.standardOutput = started
        try command.run()
        defer { killpg(command.processIdentifier, SIGKILL) }
        _ = started.fileHandleForReading.readData(ofLength: 1)

        let found = try #require(RunningProcess(command.processIdentifier))
        // The script and the command it runs both read the file.
        #expect(RunningProcess.signalTargets(reading: file) == [-command.processIdentifier])
        #expect(found.parent == getpid())
        #expect(found != RunningProcess(getpid()))

        killpg(command.processIdentifier, SIGKILL)
        command.waitUntilExit()
        #expect(RunningProcess(command.processIdentifier) == nil)
    }

    @Test("a command that holds the lock finds nothing on its standard input, and ending it leaves the lock held")
    func emptyInput() throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let lock = try StepLock(.coverage, in: directory)
        defer { lock.release() }

        let read = try ProcessRunner.runToEnd(
            executable: "/bin/cat",
            arguments: [],
            in: directory,
            holding: lock
        )

        #expect(read.status == 0)
        #expect(read.output.isEmpty)
        #expect(Self.refusal(taking: .coverage, in: directory) != nil)
    }

    @Test("a command that holds the lock writes its output to a file, so a killed scan breaks no pipe of it")
    func outputToFile() throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let lock = try StepLock(.coverage, in: directory)
        defer { lock.release() }

        let finished = try ProcessRunner.runToEnd(
            executable: "/bin/sh",
            arguments: ["-c", "test -f /dev/stdout && /usr/sbin/lsof -a -p $$ -d 1 -Fn; exit 3"],
            in: directory,
            holding: lock
        )

        // `lsof` gives the file's name on a line starting with `n`. It is
        // removed once it has been read.
        let lines = try #require(String(bytes: finished.output, encoding: .utf8)).split(separator: "\n")
        let path = try #require(lines.first { $0.hasPrefix("n") }).dropFirst()
        #expect(path.contains("SwiftStats-stdout-"))
        #expect(FileManager.default.fileExists(atPath: String(path)) == false)
        #expect(finished.status == 3 && finished.termination == .exited(3))
    }

    @Test("the index build holds index.lock")
    func indexBuild() throws {
        var scenario = try FakeToolchain.recordedBuild()
        scenario.script = "/usr/bin/stat -f %i > .swiftstats/build-input\n"
        try BuildHarness.run(scenario) { outcome in
            #expect(outcome.run.status.state == .ran)
            let lock = try Self.inode(of: ".swiftstats/index.lock", in: outcome.root)
            #expect(try Self.text(of: ".swiftstats/build-input", in: outcome.root) == lock)
        }
    }

    @Test("the coverage build and the tests hold coverage.lock, which is free once the run ends")
    func coverageCommands() throws {
        var scenario = try FakeToolchain.recorded()
        scenario.buildScript = "/usr/bin/stat -f %i > .swiftstats/build-input\n"
        scenario.testScript = "/usr/bin/stat -f %i > .swiftstats/test-input\n"
        try CoverageHarness.run(scenario) { outcome in
            #expect(outcome.run.status.state == .ran)
            let lock = try Self.inode(of: ".swiftstats/coverage.lock", in: outcome.root)
            #expect(try Self.text(of: ".swiftstats/build-input", in: outcome.root) == lock)
            #expect(try Self.text(of: ".swiftstats/test-input", in: outcome.root) == lock)
            let directory = outcome.root.appendingPathComponent(".swiftstats")
            #expect(Self.refusal(taking: .coverage, in: directory) == nil)
        }
    }

    @Test("a second scan --coverage in the same package fails while the first holds the lock, building nothing")
    func coverageHeld() throws {
        var lock: StepLock?
        defer { lock?.release() }
        try CoverageHarness.run(try FakeToolchain.recorded(), arguments: []) { root in
            lock = try StepLock(.coverage, in: try StoreLocation.ignoreDirectory(packageRoot: root))
        } check: { outcome in
            #expect(outcome.run.status.state == .failed)
            #expect(outcome.run.status.reason == "another scan --coverage is running in this package")
            #expect(outcome.toolchain.calls(of: "swift") == ["--version"])
            #expect(FileClone.exists(outcome.build) == false)
        }
    }
}
