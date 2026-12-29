import Foundation
import Gherkin

/// The `swiftstats` built with the specs, run as a program of its own, for
/// what a scan inside the tests' process can't show: what it prints and how
/// it exits.
enum BuiltTool {
    /// What one run did.
    struct Run {
        /// The status it exited with.
        let exitCode: Int
        /// All it printed on standard output.
        let output: String
        /// All it printed on standard error.
        let errors: String
    }

    /// The name of the tool.
    static let name = "swiftstats"

    /// The tool in the folder this test bundle was built in. A failure when
    /// it isn't there: one installed elsewhere would be another build.
    static func swiftstats() throws -> URL {
        var info = Dl_info()
        _ = dladdr(#dsohandle, &info)
        var bundle = URL(fileURLWithPath: info.dli_fname.map { String(cString: $0) } ?? "/")
        while bundle.pathExtension != "xctest", bundle.path != "/" {
            bundle = bundle.deletingLastPathComponent()
        }
        return try existing(bundle.deletingLastPathComponent().appendingPathComponent(name))
    }

    /// `tool`, or a failure when there is no such program.
    static func existing(_ tool: URL) throws -> URL {
        try expect(
            FileManager.default.isExecutableFile(atPath: tool.path),
            "\(name) isn't built with the specs: there is no program at \(tool.path)."
        )
        return tool
    }

    /// Runs `tool` with `arguments` in `folder`, with `environment` and
    /// nothing of the tests' own, and waits for it to end. What it prints
    /// goes to files in `logs`, since a pipe nobody reads could fill up. A
    /// crash fails, as no one chose the status it leaves.
    static func run(
        _ tool: URL,
        _ arguments: [String],
        in folder: URL,
        environment: [String: String],
        logs: URL
    ) throws -> Run {
        let output = logs.appendingPathComponent("output")
        let errors = logs.appendingPathComponent("errors")
        for log in [output, errors] {
            try Data().write(to: log)
        }
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = try FileHandle(forWritingTo: output)
        process.standardError = try FileHandle(forWritingTo: errors)
        try process.run()
        process.waitUntilExit()
        let said = try String(contentsOf: errors, encoding: .utf8)
        try expect(
            process.terminationReason == .exit,
            "\(name) crashed, with signal \(process.terminationStatus). It said:\n\(said)"
        )
        return Run(
            exitCode: Int(process.terminationStatus),
            output: try String(contentsOf: output, encoding: .utf8),
            errors: said
        )
    }
}
