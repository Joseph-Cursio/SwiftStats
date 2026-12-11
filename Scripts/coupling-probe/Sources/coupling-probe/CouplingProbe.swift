//
//  CouplingProbe.swift
//  coupling-probe
//
//  The entry point of the checker's SwiftCodeMetrics probe (M7b design
//  §10.2). `coupling-probe <package root> [--table <PlatformTable.json>]
//  [--ignores-case-statements] [--output <file>]` describes the package with
//  its own `swift package describe --type json`, parses every target's files
//  with SwiftParser, runs SwiftCodeMetrics' one-call module path and the
//  package pass, and prints one JSON document with sorted keys. It shares no
//  code with SwiftStats. The `sites` mode (§5.3) is written in plan step 6b.
//

import Foundation

/// Runs the probe and maps its outcome to an exit status: 0 when the JSON is
/// written, 2 on bad arguments or input that doesn't read.
@main
enum CouplingProbe {
    /// Parses the arguments, runs the probe and writes its JSON.
    static func main() {
        do {
            let options = try ProbeOptions(arguments: Array(CommandLine.arguments.dropFirst()))
            let output = try ProbeRun(options: options).output()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            let data = try encoder.encode(output)
            if let path = options.outputPath {
                try data.write(to: URL(fileURLWithPath: path))
            } else {
                FileHandle.standardOutput.write(data)
                FileHandle.standardOutput.write(Data("\n".utf8))
            }
            for line in output.checks {
                FileHandle.standardError.write(Data("check: \(line)\n".utf8))
            }
        } catch let failure as ProbeFailure {
            FileHandle.standardError.write(Data("coupling-probe: \(failure.message)\n".utf8))
            exit(ProbeFailure.exitStatus)
        } catch {
            FileHandle.standardError.write(Data("coupling-probe: \(error)\n".utf8))
            exit(ProbeFailure.exitStatus)
        }
    }
}
