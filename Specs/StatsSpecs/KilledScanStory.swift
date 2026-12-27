import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Two scans of one package by the `swiftstats` built beside the specs,
/// since only a real process can be killed. A stand-in for the toolchain
/// builds nothing: its build, or its tests, wait until they are stopped.
struct KilledScanStory {
    /// What a scan had reached when it was stopped.
    enum Stage {
        /// Its build.
        case build
        /// The package's tests, once built.
        case tests
    }

    /// What became of a step.
    enum Outcome: Equatable {
        /// It started a build, while the process the first scan's command
        /// left still ran or not.
        case built(besideLeftover: Bool)
        /// It failed for this reason, `N` in the place of the process
        /// identifier of the first scan's command, or of what that left.
        case failed(String)
    }

    /// A collector's outcome in a report.
    private struct Collector: Decodable {
        /// Its name.
        let name: String
        /// Whether it ran.
        let state: String
        /// Why it didn't.
        let reason: String?
    }

    /// The part of a report that says what became of a step.
    private struct Report: Decodable {
        /// Every collector's outcome.
        let collectors: [Collector]
    }

    /// How long a scan may take to reach its build, or to end.
    private static let timeout: TimeInterval = 120
    /// How often to look, in microseconds.
    private static let pollInterval: useconds_t = 20_000
    /// The collector that runs each step's build, by the step's flag.
    private static let collectors = [
        "index": BuildAdapter.name, "coverage": CoverageAdapter.name, "mutation": MutationAdapter.name
    ]

    /// The folder everything is in.
    private let folder: URL
    /// The first scan's step.
    private let step: String
    /// The first scan.
    private let first = Process()
    /// A compile job or a test process the first scan's command left
    /// running.
    private var leftover: Leftover?

    /// The package.
    private var package: URL {
        folder.appendingPathComponent("package")
    }

    /// The stand-in toolchain.
    private var tools: URL {
        folder.appendingPathComponent("tools")
    }

    /// The process identifiers of the builds started, or of the test runs
    /// in a story that reaches them, in order.
    private var builds: [pid_t] {
        let log = (try? String(contentsOf: tools.appendingPathComponent("builds"), encoding: .utf8)) ?? ""
        return log.split(separator: "\n").compactMap { pid_t($0) }
    }

    /// Where the first scan's step builds: for `--mutation`, the folder of
    /// the copy SwiftMutator is run in.
    private var buildFolder: URL {
        package.appendingPathComponent(step == "mutation" ? ".swiftstats/mutation/work" : ".swiftstats/\(step)-build")
    }

    /// Every tool of the stand-in toolchain, and SwiftMutator, which runs
    /// the tests when the step is `--mutation`. A build writes its process
    /// identifier, then waits; when the story reaches the tests, the build
    /// ends, leaving an empty test bundle, and the tests do so.
    private var script: String {
        """
        #!/bin/sh
        tools='\(tools.path)'
        case "$1" in
            -print-target-info) echo "{\\"paths\\":{\\"runtimeResourcePath\\":\\"$tools/usr/lib/swift\\"}}"; exit 0 ;;
            --version) echo "LLVM version 0 (stand-in)"; exit 0 ;;
            package) cat "$tools/description.json"; exit 0 ;;
        esac
        if [ "$2" = "--show-bin-path" ]; then echo "$tools/bin"; exit 0; fi
        if [ "$1" = "build" ] && [ -e "$tools/reaches-tests" ]; then
            mkdir -p "$tools/bin/LibTests.xctest/Contents/MacOS"
            : > "$tools/bin/LibTests.xctest/Contents/MacOS/LibTests"
            exit 0
        fi
        echo "$$" >> "$tools/builds"
        exec /bin/sleep 600

        """
    }

    /// A package whose first scan, with `--<step>`, has reached `stage`.
    init(scanningWith step: String, reaching stage: Stage) throws {
        self.step = step
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try write()
        if stage == .tests {
            try Self.write("", to: tools.appendingPathComponent("reaches-tests"))
        }
        do {
            try start(first, step: step, output: FileHandle.nullDevice)
            try wait(for: "the first scan's build or tests") { builds.isEmpty == false }
        } catch {
            remove()
            throw error
        }
    }

    /// The `swiftstats` built beside this test bundle.
    private static func swiftstats() -> URL {
        var info = Dl_info()
        _ = dladdr(#dsohandle, &info)
        var bundle = URL(fileURLWithPath: info.dli_fname.map { String(cString: $0) } ?? "/")
        while bundle.pathExtension != "xctest", bundle.path != "/" {
            bundle = bundle.deletingLastPathComponent()
        }
        return bundle.deletingLastPathComponent().appendingPathComponent("swiftstats")
    }

    /// The file the process `identifier` has open as `descriptor`; nil when
    /// it isn't a file, or the process has ended.
    private static func path(of descriptor: Int32, in identifier: pid_t) -> URL? {
        var info = vnode_fdinfowithpath()
        let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
        guard proc_pidfdinfo(identifier, descriptor, PROC_PIDFDVNODEPATHINFO, &info, size) == size else {
            return nil
        }
        let path = withUnsafeBytes(of: &info.pvip.vip_path) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) }
        return path.map { URL(fileURLWithPath: $0) }
    }

    /// The process identifier of the scan that took the lock `file` last.
    private static func recorded(in file: URL) -> pid_t? {
        (try? String(contentsOf: file, encoding: .utf8))?.split(separator: " ").first.flatMap { pid_t($0) }
    }

    /// Whether the process `identifier` runs.
    private static func isRunning(_ identifier: pid_t) -> Bool {
        kill(identifier, 0) == 0
    }

    /// Writes `text` to `url`, in a new folder when it has none.
    private static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// Kills the first scan outright.
    func killScan() {
        kill(first.processIdentifier, SIGKILL)
        first.waitUntilExit()
    }

    /// Stops the first scan as Ctrl-C does.
    func interruptScan() {
        kill(first.processIdentifier, SIGINT)
        first.waitUntilExit()
    }

    /// Waits until the first scan has ended by itself, which for
    /// `--mutation` removes the copy.
    func waitForScan() throws {
        try wait(for: "the first scan's end") { first.isRunning == false }
        guard FileManager.default.fileExists(atPath: buildFolder.path) == false else {
            throw StepFailure("The first scan left \(buildFolder.lastPathComponent).")
        }
    }

    /// Ends the first scan's build, or its tests' command.
    func endBuild() throws {
        let build = try expectBuild()
        kill(build, SIGKILL)
        try wait(for: "the build's end") { Self.isRunning(build) == false }
    }

    /// Leaves a process of the kind of `program`, a compiler's name or a test
    /// runner's, running in the first scan's build directory; it ends by
    /// itself `seconds` after the second scan has taken its lock, unless nil.
    mutating func leave(_ program: String, endingAfter seconds: Int?) throws {
        // The stand-in for `swift` makes none, as the real one would have.
        try FileManager.default.createDirectory(at: buildFolder, withIntermediateDirectories: true)
        leftover = try Leftover(program, in: buildFolder, tools: tools, endingAfter: seconds)
        try wait(for: "the process left running") { leftover?.isStarted == true }
    }

    /// What becomes of `step` in a second scan.
    func scanAgain(with step: String) throws -> Outcome {
        let named = try leftover?.identifier ?? expectBuild()
        let earlier = builds.count
        let output = folder.appendingPathComponent("report.json")
        try Data().write(to: output)
        let scan = Process()
        try start(scan, step: step, output: try FileHandle(forWritingTo: output))
        defer {
            kill(scan.processIdentifier, SIGTERM)
            scan.waitUntilExit()
        }
        let lock = package.appendingPathComponent(step == "mutation" ? ".swiftstats/mutation/.lock"
            : ".swiftstats/\(step).lock")
        var takenAt: Date?
        var besideLeftover = false
        try wait(for: "the second scan") {
            if takenAt == nil, Self.recorded(in: lock) == scan.processIdentifier {
                takenAt = Date()
            }
            if let takenAt, let seconds = leftover?.seconds, Date().timeIntervalSince(takenAt) >= Double(seconds) {
                leftover?.end()
            }
            besideLeftover = leftover?.isStarted == true
            return scan.isRunning == false || builds.count > earlier
        }
        guard builds.count == earlier else {
            return .built(besideLeftover: besideLeftover)
        }
        let report = try JSONDecoder().decode(Report.self, from: try Data(contentsOf: output))
        guard let collector = report.collectors.first(where: { $0.name == Self.collectors[step] }),
              collector.state == CollectorState.failed.rawValue, let reason = collector.reason else {
            throw StepFailure("The step neither built nor failed.")
        }
        return .failed(reason.replacingOccurrences(of: "-INT \(named)`", with: "-INT N`"))
    }

    /// Ends what still runs and removes the package and the stand-ins.
    func remove() {
        if first.isRunning {
            kill(first.processIdentifier, SIGTERM)
            first.waitUntilExit()
        }
        for build in builds {
            // A killed scan can't remove the temporary files its build
            // writes to.
            for file in [STDOUT_FILENO, STDERR_FILENO].compactMap({ Self.path(of: $0, in: build) })
            where file.lastPathComponent.hasPrefix("SwiftStats-") {
                try? FileManager.default.removeItem(at: file)
            }
            kill(build, SIGKILL)
        }
        leftover?.end()
        try? FileManager.default.removeItem(at: folder)
    }

    /// The first scan's build, which a scenario ends once.
    private func expectBuild() throws -> pid_t {
        guard let build = builds.first else {
            throw StepFailure("The first scan started no build.")
        }
        return build
    }

    /// Starts `scan`, a scan of the package with `--<step>` whose report
    /// goes to `output`.
    private func start(_ scan: Process, step: String, output: FileHandle) throws {
        // A scan built for coverage writes a profile, which would fail a
        // coverage run of the specs if it were among the tests' own.
        let profile = folder.appendingPathComponent("scan-%p.profraw").path
        scan.environment = ProcessInfo.processInfo.environment.merging(["LLVM_PROFILE_FILE": profile]) { $1 }
        scan.executableURL = Self.swiftstats()
        scan.arguments = ["scan", package.path, "--\(step)", "--no-store", "--format", "json"]
        scan.standardOutput = output
        scan.standardError = FileHandle.nullDevice
        try scan.run()
    }

    /// Waits until `condition` holds; a failure naming `what` when it takes
    /// too long.
    private func wait(for what: String, until condition: () -> Bool) throws {
        let deadline = Date().addingTimeInterval(Self.timeout)
        while condition() == false {
            guard Date() < deadline else {
                throw StepFailure("Waited too long for \(what).")
            }
            usleep(Self.pollInterval)
        }
    }

    /// Writes the package and the stand-ins.
    private func write() throws {
        let swift = tools.appendingPathComponent("usr/bin/swift")
        let files = [
            "package/Package.swift": """
                // swift-tools-version:5.9
                import PackageDescription
                let package = Package(name: "Killed", targets: [.target(name: "Lib")])

                """,
            "package/Sources/Lib/Lib.swift": "func one() -> Int { 1 }\n",
            "package/.swiftstats.yml": """
                collectors:
                  coverage:
                    path: \(swift.path)
                  swiftmutator:
                    path: \(tools.appendingPathComponent("usr/bin/swift-mutator").path)
                  swiftlint:
                    enabled: false
                  swiftprojectlint:
                    enabled: false
                  swiftclonedetector:
                    enabled: false
                  swiftinferproperties:
                    enabled: false

                """,
            "tools/description.json": """
                {"name": "Killed", "targets": [{"name": "LibTests", "c99name": "LibTests", "type": "test",
                 "module_type": "SwiftTarget", "path": "Tests/LibTests", "sources": ["LibTests.swift"]}]}

                """,
            "tools/usr/lib/swift/README": "The stand-in's runtime resources.\n"
        ]
        for (path, text) in files {
            try Self.write(text, to: folder.appendingPathComponent(path))
        }
        for name in ["swift", "llvm-profdata", "llvm-cov", "swift-mutator"] {
            let tool = tools.appendingPathComponent("usr/bin/\(name)")
            try Self.write(script, to: tool)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        }
    }
}
