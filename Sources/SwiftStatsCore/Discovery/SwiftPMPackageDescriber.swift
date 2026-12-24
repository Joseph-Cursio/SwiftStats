//
//  SwiftPMPackageDescriber.swift
//  SwiftStatsCore
//
//  The production describer: `swift package describe --type json`. It
//  evaluates the manifest but does not resolve or fetch dependencies, so a
//  T0 scan stays offline. It runs with a scratch path of its own, since
//  SwiftPM makes a `.build/` in the package even to describe it, and a scan
//  only reads the package. That folder is removed after it, and so is the
//  empty file SwiftPM locks it by, which it leaves in the temporary folder.
//

import Foundation

/// Describes a package by running `swift package describe --type json`.
public struct SwiftPMPackageDescriber: PackageDescriber {
    /// Creates a describer that uses the `swift` found on `PATH`.
    public init() {
        // Nothing to configure: the toolchain comes from `PATH` and any
        // `.swift-version` file in the package.
    }

    /// The package `output` describes; `packageRoot` names it in errors.
    static func decode(_ output: Data, packageRoot: URL) throws -> DescribedPackage {
        do {
            return try JSONDecoder().decode(DescribedPackage.self, from: output)
        } catch {
            throw ScanError.descriptionUnreadable(packageRoot.path, String(describing: error))
        }
    }

    /// The name of the file SwiftPM locks the folder `name` in `temporary`
    /// by: the folder's real path with a `_` for each `/`.
    private static func lockName(of name: String, in temporary: URL) -> String {
        let folder = IndexStoreReader.realPath(temporary.path)
        return "\(folder)/\(name).lock".replacingOccurrences(of: "/", with: "_")
    }

    /// Runs `swift package describe --type json` in `packageRoot`, writing
    /// nothing there, and decodes its output.
    public func describePackage(at packageRoot: URL) throws -> DescribedPackage {
        try describePackage(at: packageRoot, scratchName: "SwiftStats-\(UUID().uuidString)")
    }

    /// Describes the package at `packageRoot` with the folder `scratchName`,
    /// which mustn't exist, in the temporary folder as its scratch path.
    func describePackage(at packageRoot: URL, scratchName: String) throws -> DescribedPackage {
        let temporary = FileManager.default.temporaryDirectory
        let scratch = temporary.appendingPathComponent(scratchName)
        let lock = temporary.appendingPathComponent(Self.lockName(of: scratchName, in: temporary))
        // Registered, so an interrupted scan removes them too.
        for url in [scratch, lock] {
            ScratchRegistry.shared.track(url)
        }
        defer {
            for url in [scratch, lock] {
                ScratchRegistry.shared.remove(url)
            }
        }
        let output = try ProcessRunner.run(
            executable: "/usr/bin/env",
            arguments: ["swift", "package", "--scratch-path", scratch.path, "describe", "--type", "json"],
            in: packageRoot
        )
        return try Self.decode(output, packageRoot: packageRoot)
    }
}
