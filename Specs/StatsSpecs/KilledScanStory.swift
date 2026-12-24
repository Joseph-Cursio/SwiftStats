import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Two scans of one package by the `swiftstats` built beside the specs,
/// since only a real process can be killed. A stand-in for the toolchain
/// builds nothing: its build waits until it is stopped.
struct KilledScanStory {
    /// What became of a step.
    enum Outcome: Equatable {
        /// It started a build.
        case built
        /// It failed for this reason, `N` in the place of the process
        /// identifier of the first scan's build.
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
    private static let collectors = ["index": BuildAdapter.name, "coverage": CoverageAdapter.name]

    /// The folder everything is in.
    private let folder: URL
    /// The first scan.
    private let first = Process()

    /// The package.
    private var package: URL {
        folder.appendingPathComponent("package")
    }

    /// The stand-in toolchain.
    private var tools: URL {
        folder.appendingPathComponent("tools")
    }

    /// The process identifiers of the builds started, in order.
    private var builds: [pid_t] {
        let log = (try? String(contentsOf: tools.appendingPathComponent("builds"), encoding: .utf8)) ?? ""
        return log.split(separator: "\n").compactMap { pid_t($0) }
    }

    /// Every tool of the stand-in toolchain. A build writes its process
    /// identifier, then waits.
    private var script: String {
        """
        #!/bin/sh
        tools='\(tools.path)'
        case "$1" in
            -print-target-info) echo "{\\"paths\\":{\\"runtimeResourcePath\\":\\"$tools/usr/lib/swift\\"}}"; exit 0 ;;
            --version) echo "LLVM version 0 (stand-in)"; exit 0 ;;
            package) echo '{"name":"Killed","targets":[]}'; exit 0 ;;
        esac
        if [ "$2" = "--show-bin-path" ]; then echo "$tools/bin"; exit 0; fi
        echo "$$" >> "$tools/builds"
        exec /bin/sleep 600

        """
    }

    /// A package whose first scan, with `--<step>`, has reached its build.
    init(scanningWith step: String) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try write()
        do {
            try start(first, step: step, output: FileHandle.nullDevice)
            try wait(for: "the first scan's build") { builds.isEmpty == false }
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

    /// Ends the first scan's build.
    func endBuild() throws {
        let build = try expectBuild()
        kill(build, SIGKILL)
        try wait(for: "the build's end") { Self.isRunning(build) == false }
    }

    /// What becomes of `step` in a second scan.
    func scanAgain(with step: String) throws -> Outcome {
        let build = try expectBuild()
        let earlier = builds.count
        let output = folder.appendingPathComponent("report.json")
        try Data().write(to: output)
        let scan = Process()
        try start(scan, step: step, output: try FileHandle(forWritingTo: output))
        defer {
            kill(scan.processIdentifier, SIGTERM)
            scan.waitUntilExit()
        }
        try wait(for: "the second scan") { scan.isRunning == false || builds.count > earlier }
        guard builds.count == earlier else {
            return .built
        }
        let report = try JSONDecoder().decode(Report.self, from: try Data(contentsOf: output))
        guard let collector = report.collectors.first(where: { $0.name == Self.collectors[step] }),
              collector.state == CollectorState.failed.rawValue, let reason = collector.reason else {
            throw StepFailure("The step neither built nor failed.")
        }
        return .failed(reason.replacingOccurrences(of: "-INT \(build)`", with: "-INT N`"))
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
                  swiftlint:
                    enabled: false
                  swiftprojectlint:
                    enabled: false
                  swiftclonedetector:
                    enabled: false
                  swiftinferproperties:
                    enabled: false

                """,
            "tools/usr/lib/swift/README": "The stand-in's runtime resources.\n"
        ]
        for (path, text) in files {
            try Self.write(text, to: folder.appendingPathComponent(path))
        }
        for name in ["swift", "llvm-profdata", "llvm-cov"] {
            let tool = tools.appendingPathComponent("usr/bin/\(name)")
            try Self.write(script, to: tool)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        }
    }
}
