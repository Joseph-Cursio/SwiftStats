//
//  CouplingProbe.swift
//  coupling-probe
//
//  The entry point of the checker's SwiftCodeMetrics probe (M7b design
//  §10.2). `coupling-probe <package root> [--table <PlatformTable.json>]
//  [--ignores-case-statements] [--output <file>]` describes the package with
//  its own `swift package describe --type json`, parses every target's files
//  with SwiftParser, runs SwiftCodeMetrics' one-call module path and the
//  package pass, and prints one JSON document with sorted keys.
//  `coupling-probe sites <positions.json> [--output <file>]` classifies the
//  index's type mentions by their syntax (§5.3, with errata E6, E7 and
//  E10). `coupling-probe spans <files.json> [--output <file>]` lists where
//  the files' statements, closures, force marks and the like start and end,
//  for `Scripts/coverage-check.py`. It shares no code with SwiftStats.
//

import Foundation

/// Runs the probe and maps its outcome to an exit status: 0 when the JSON is
/// written, 2 on bad arguments or input that doesn't read.
@main
enum CouplingProbe {
    /// Parses the arguments, runs the probe or one of its other modes, and writes its JSON.
    static func main() {
        do {
            let arguments = Array(CommandLine.arguments.dropFirst())
            if arguments.first == "sites" {
                let options = try SiteOptions(arguments: Array(arguments.dropFirst()))
                try write(try SiteRun(options: options).output(), to: options.outputPath)
                return
            }
            if arguments.first == "spans" {
                let options = try SiteOptions(arguments: Array(arguments.dropFirst()))
                try write(try SpanRun(options: options).output(), to: options.outputPath)
                return
            }
            let options = try ProbeOptions(arguments: arguments)
            let output = try ProbeRun(options: options).output()
            try write(output, to: options.outputPath)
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

    /// Encodes `value` with sorted keys and writes it to `path`, or to
    /// standard output when `path` is nil.
    private static func write(_ value: some Encodable, to path: String?) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        if let path {
            try data.write(to: URL(fileURLWithPath: path))
        } else {
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }
}
