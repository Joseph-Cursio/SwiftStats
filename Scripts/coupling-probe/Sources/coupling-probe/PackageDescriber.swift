//
//  PackageDescriber.swift
//  coupling-probe
//
//  Runs `swift package describe --type json` in the package root, with the
//  `swift` on `PATH` (so the package's `.swift-version` applies), and
//  decodes its output. Describe doesn't resolve dependencies.
//

import Foundation

/// Describes a package with SwiftPM.
enum PackageDescriber {
    /// The described package at `root`.
    static func describe(root: URL) throws -> DescribedPackage {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "package", "describe", "--type", "json"]
        process.currentDirectoryURL = root
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ProbeFailure(message: "swift package describe failed in \(root.path) "
                + "(exit \(process.terminationStatus))")
        }
        do {
            return try JSONDecoder().decode(DescribedPackage.self, from: data)
        } catch {
            throw ProbeFailure(message: "swift package describe's output doesn't decode: \(error)")
        }
    }
}
