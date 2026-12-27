import Foundation
@testable import SwiftStatsCore
import Testing

/// Which processes count as an earlier scan's compile jobs and tests, still
/// running in a step's build directory, and how long a step waits for them
/// (PRD §7.7).
@Suite("Leftover work")
struct LeftoverWorkTests {
    /// A build directory in a new package, which is given to `body` and then
    /// removed.
    private static func withBuild<Value>(_ body: (URL) throws -> Value) throws -> Value {
        let package = FileManager.default.temporaryDirectory.appendingPathComponent("Leftover-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: package) }
        let build = package.appendingPathComponent(".swiftstats/index-build")
        try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
        return try body(build)
    }

    /// The identifiers of what is left running in `build`.
    private static func left(in build: URL) -> [pid_t] {
        (LeftoverWork(in: build)?.running() ?? []).map(\.identifier)
    }

    /// Runs `body` with the path of a response file, outside every build
    /// directory, that holds `text`; it is removed then.
    private static func withResponseFile<Value>(_ text: String, _ body: (String) throws -> Value) throws -> Value {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Response-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("arguments-1.resp")
        try Data(text.utf8).write(to: file)
        return try body(file.path)
    }

    @Test(
        "a compiler, linker or test runner with a path in the build directory counts",
        arguments: [
            ("swift-frontend", "@BUILD@/out/Lib.o"), ("clang", "@BUILD@/out/C.o"), ("ld", "@BUILD@/out/Lib"),
            ("swiftc", "@@BUILD@/out/arguments-1.resp"), ("xctest", "@BUILD@/out/Products/Debug/LibTests.xctest"),
            ("swiftpm-testing-helper", "@BUILD@/out/Products/Debug/LibTests.xctest"), ("swift-driver", "@BUILD@"),
            ("My App_mutated.swiftpm-testing-helper", "@BUILD@/My App_mutated.noindex/.build/debug/T.xctest/T"),
            ("App_mutated_worker1.swiftpm-testing-helper", "@BUILD@/App_mutated_worker1.noindex/.build/T.xctest/T")
        ]
    )
    func counts(program: String, argument: String) throws {
        try Self.withBuild { build in
            let path = argument.replacingOccurrences(of: "@BUILD@", with: WorkCopyHarness.realPath(build))
            try OrphanProcess.with(program, ["other", path]) { orphan in
                #expect(Self.left(in: build) == [orphan.identifier])
            }
            #expect(Self.left(in: build).isEmpty)
        }
    }

    @Test(
        "nothing else does: another program, another directory, or a path that isn't there",
        arguments: [
            ("tail", "@BUILD@/swiftstats-build.log"), ("swift-build", "@BUILD@"), ("SourceKitService", "@BUILD@/out"),
            ("swift-frontend", "@BUILD@2/out/Lib.o"), ("swift-frontend", "@PACKAGE@/.build/out/Lib.o"),
            ("swift-frontend", "@PACKAGE@/.swiftstats/coverage-build/out/Lib.o"),
            ("swift-frontend", "/elsewhere/.swiftstats/index-build/out/Lib.o"), ("swift-frontend", "index-build/Lib.o"),
            ("swiftpm-testing-helper.log", "@BUILD@/out"), ("my-swiftpm-testing-helper", "@BUILD@/out")
        ]
    )
    func countsNot(program: String, argument: String) throws {
        try Self.withBuild { build in
            let package = build.deletingLastPathComponent().deletingLastPathComponent()
            let path = argument.replacingOccurrences(of: "@BUILD@", with: WorkCopyHarness.realPath(build))
                .replacingOccurrences(of: "@PACKAGE@", with: WorkCopyHarness.realPath(package))
            try OrphanProcess.with(program, [path]) { _ in
                #expect(Self.left(in: build).isEmpty)
            }
        }
    }

    @Test("a job whose arguments are all in a response file in the temporary folder counts by what that holds")
    func responseFile() throws {
        try Self.withBuild { build in
            let real = WorkCopyHarness.realPath(build)
            let sources = "-frontend\n-emit-module\n'/a package/it'\\''s/Lib.swift'\n"
            try Self.withResponseFile("\(sources)-o\n\(real)/debug/Modules/Lib.swiftmodule") { file in
                try OrphanProcess.with("swift-frontend", ["@\(file)"]) { orphan in
                    #expect(Self.left(in: build) == [orphan.identifier])
                }
                // Not for a program that isn't a compiler's.
                try OrphanProcess.with("tail", ["@\(file)"]) { _ in
                    #expect(Self.left(in: build).isEmpty)
                }
            }
            try Self.withResponseFile("\(sources)-o\n\(real)2/debug/Modules/Lib.swiftmodule") { file in
                try OrphanProcess.with("swift-frontend", ["@\(file)"]) { _ in
                    #expect(Self.left(in: build).isEmpty)
                }
            }
        }
    }

    @Test("the directory is known by any path to it, a link's or its own, in the argument or in the scan")
    func spellings() throws {
        try Self.withBuild { build in
            let real = WorkCopyHarness.realPath(build)
            let package = build.deletingLastPathComponent().deletingLastPathComponent()
            let link = package.deletingLastPathComponent().appendingPathComponent("Leftover-\(UUID().uuidString)")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: package)
            defer { try? FileManager.default.removeItem(at: link) }
            let linked = link.appendingPathComponent(".swiftstats/index-build")

            try OrphanProcess.with("swift-frontend", ["\(real)/out/Lib.o"]) { orphan in
                #expect(Self.left(in: linked) == [orphan.identifier])
            }
            try OrphanProcess.with("swift-frontend", ["\(linked.path)/out/Lib.o"]) { orphan in
                #expect(Self.left(in: build) == [orphan.identifier])
            }
        }
    }

    @Test("a build directory that is a link elsewhere is known by the folder it leads to")
    func movedDirectory() throws {
        try Self.withBuild { elsewhere in
            let link = elsewhere.deletingLastPathComponent().appendingPathComponent("coverage-build")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: elsewhere)
            try OrphanProcess.with("xctest", ["\(WorkCopyHarness.realPath(elsewhere))/LibTests.xctest"]) { orphan in
                #expect(Self.left(in: link) == [orphan.identifier])
            }
        }
    }

    @Test("a process this one started doesn't count")
    func ownProcess() throws {
        try Self.withBuild { build in
            let link = build.appendingPathComponent("swift-frontend")
            try FileManager.default.createSymbolicLink(
                at: link,
                withDestinationURL: URL(fileURLWithPath: "/usr/bin/tail")
            )
            let command = Process()
            command.executableURL = link
            command.arguments = ["-F", build.appendingPathComponent("Lib.o").path]
            command.standardError = FileHandle.nullDevice
            try command.run()
            defer {
                command.terminate()
                command.waitUntilExit()
            }

            let running = try #require(RunningProcess(command.processIdentifier))
            #expect(StartedCommand(of: running.identifier, where: ["swift-frontend"].contains) != nil)
            #expect(running.isDescendant)
            #expect(RunningProcess.ofUser().contains(running.identifier))
            #expect(Self.left(in: build).isEmpty)
        }
    }

    @Test("there is nothing to look for, and no wait, without a build directory or with nothing left in it")
    func nothingLeft() throws {
        try Self.withBuild { build in
            #expect(LeftoverWork(in: build.appendingPathComponent("none")) == nil)
            let patience = LeftoverWork.Patience(jobs: 600, tests: 600)
            #expect(LeftoverWork(in: build)?.running(after: patience).isEmpty == true)
        }
    }

    @Test("a compile job is waited for until it ends")
    func waits() throws {
        try Self.withBuild { build in
            try OrphanProcess.with("swift-frontend", ["\(build.path)/Lib.o"]) { orphan in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                    kill(orphan.identifier, SIGKILL)
                }
                let patience = LeftoverWork.Patience(jobs: 600, tests: 0)
                #expect(LeftoverWork(in: build)?.running(after: patience).isEmpty == true)
                #expect(RunningProcess(orphan.identifier) == nil)
            }
        }
    }

    @Test("one that goes on is given up on, and tests are, sooner, whatever else runs")
    func givesUp() throws {
        try Self.withBuild { build in
            try OrphanProcess.with("swift-frontend", ["\(build.path)/Lib.o"]) { job in
                let brief = LeftoverWork.Patience(jobs: 0.2, tests: 0)
                #expect(LeftoverWork(in: build)?.running(after: brief).map(\.identifier) == [job.identifier])
                try OrphanProcess.with("xctest", ["\(build.path)/LibTests.xctest"]) { tests in
                    let long = LeftoverWork.Patience(jobs: 600, tests: 0.2)
                    let left = LeftoverWork(in: build)?.running(after: long).map(\.identifier)
                    #expect(left == [job.identifier, tests.identifier].sorted())
                }
            }
        }
    }

    @Test("a process's arguments are read as it was started with, long and empty ones too, without its environment")
    func arguments() throws {
        let long = "/" + String(repeating: "é", count: 60_000)
        try OrphanProcess.with("clang", ["", long, "a b"]) { orphan in
            let command = try #require(StartedCommand(of: orphan.identifier, where: ["ld", "clang"].contains))
            #expect(command.program == "clang")
            #expect(StartedCommand(of: orphan.identifier, where: ["ld", "tail"].contains) == nil)
            #expect(command.arguments == ["-F", "", long, "a b"])
        }
        let program = try #require(CommandLine.arguments.first).split(separator: "/").last.map(String.init)
        let own = StartedCommand(of: getpid()) { $0 == program }
        #expect(own?.arguments == Array(CommandLine.arguments.dropFirst()))
    }

    @Test("what isn't laid out as the system lays a command out is none")
    func damagedArguments() {
        let read = { (bytes: [UInt8]) in StartedCommand(bytes[...], where: ["A", ""].contains) }
        #expect(read([]) == nil)
        #expect(read([1, 0, 0]) == nil)
        #expect(read([1, 0, 0, 0, 0, 0]) == nil)
        #expect(read([255, 255, 255, 255, 65, 0]) == nil)
        // Three are promised, and two are there: `B` and `C`, started as `A`.
        #expect(read([3, 0, 0, 0, 47, 65, 0, 0, 66, 0, 67])?.arguments == ["C"])
    }

    @Test("the index build and the coverage run fail, building nothing, while an earlier scan's tests still run")
    func buildSteps() throws {
        var orphan: OrphanProcess?
        defer { orphan?.end() }
        let start = { (root: URL, name: String) in
            let build = root.appendingPathComponent(".swiftstats/\(name)")
            try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
            orphan?.end()
            orphan = try OrphanProcess(named: "xctest", arguments: ["\(build.path)/LibTests.xctest"])
        }
        try BuildHarness.run(try FakeToolchain.recordedBuild()) { root in
            try start(root, BuildSession.directoryName)
        } check: { outcome in
            #expect(outcome.run.status.state == .failed)
            let named = try #require(orphan).identifier
            #expect(outcome.run.status.reason == StepLock.heldReason(.index, leftovers: [named]))
            #expect(outcome.toolchain.calls(of: "swift") == ["--version"])
        }
        try CoverageHarness.run(try FakeToolchain.recorded(), arguments: []) { root in
            try start(root, CoverageAdapter.buildDirectory)
        } check: { outcome in
            #expect(outcome.run.status.state == .failed)
            let named = try #require(orphan).identifier
            #expect(outcome.run.status.reason == StepLock.heldReason(.coverage, leftovers: [named]))
            #expect(outcome.toolchain.calls(of: "swift") == ["--version"])
        }
    }

    @Test(
        """
        a mutation step, a full run or a resume, fails, leaving the copy, while tests a killed SwiftMutator started \
        still run in it, by any name it starts them by
        """,
        arguments: [
            "xctest", "swiftpm-testing-helper", "@PROJECT@_mutated.swiftpm-testing-helper",
            "@PROJECT@_mutated_worker1.swiftpm-testing-helper"
        ]
    )
    func mutationStep(name: String) throws {
        let harness = try MutationResumeTests.interrupted(then: try FakeMutator.recorded("full"))
        defer { harness.remove() }
        let calls = [harness.fake.calls(of: "swift"), harness.fake.calls(of: "swift-mutator")]
        let program = name.replacingOccurrences(of: "@PROJECT@", with: harness.project.lastPathComponent)
        let tests = harness.realProject + "_mutated.noindex/.build/debug/LibTests.xctest"
        try OrphanProcess.with(program, [tests]) { orphan in
            for request in [MutationRequest.full, .resume] {
                let run = harness.run(request)
                #expect(run.status.state == .failed)
                #expect(run.status.reason == StepLock.heldReason(.mutation, leftovers: [orphan.identifier]))
            }
            #expect([harness.fake.calls(of: "swift"), harness.fake.calls(of: "swift-mutator")] == calls)
            #expect(FileClone.exists(harness.project) && harness.pending != nil)
        }
        #expect(harness.run().status.state == .ran)
    }

    @Test("a mutation step fails while a killed SwiftMutator's tests run in a copy that its scan has removed")
    func mutationStepWithoutCopy() throws {
        let harness = try MutationRunHarness(try FakeMutator.recorded("full"))
        defer { harness.remove() }
        let tests = harness.directory.appendingPathComponent("work/App_mutated.noindex/.build/debug/T.xctest").path
        try OrphanProcess.with("App_mutated.swiftpm-testing-helper", [tests]) { orphan in
            #expect(harness.run().status.reason == StepLock.heldReason(.mutation, leftovers: [orphan.identifier]))
            #expect(harness.fake.calls(of: "swift").isEmpty && harness.fake.calls(of: "swift-mutator").isEmpty)
        }
    }
}
