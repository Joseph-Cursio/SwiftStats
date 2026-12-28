import Foundation
@testable import SwiftStatsCore

/// A folder with the package `Root` in `root`, and others in it and
/// beside it, for the tests of the packages a scan leaves out.
struct LeftOutLayout {
    /// Describes the packages it was given, by folder, and refuses others.
    private struct Describer: PackageDescriber {
        /// Each package by its folder's real path.
        let packages: [String: DescribedPackage]

        func describePackage(at root: URL) throws -> DescribedPackage {
            guard let package = packages[SourcePaths.resolve(root.path)] else {
                throw ScanError.commandFailed("swift package describe", 1, "error: no such package")
            }
            return package
        }
    }

    /// Describes the packages `other` does, but takes a while over the one
    /// in the folder `slow`, and writes the file `ended` when it is done.
    private struct SlowDescriber: PackageDescriber {
        /// Describes the packages.
        let other: any PackageDescriber
        /// The real path of the package that takes a while.
        let slow: String
        /// Written once that package is described.
        let ended: URL

        func describePackage(at root: URL) throws -> DescribedPackage {
            if SourcePaths.resolve(root.path) == slow {
                Thread.sleep(forTimeInterval: 1)
                try Data().write(to: ended)
            }
            return try other.describePackage(at: root)
        }
    }

    /// The folder around the package.
    let folder: URL
    /// What SwiftPM says of each package, by folder from `folder`.
    private var packages: [String: DescribedPackage] = [:]

    /// The scanned package's folder.
    var root: URL {
        folder.appendingPathComponent("root")
    }

    /// A layout with no package yet.
    init() throws {
        folder = try SnapshotHarness.temporaryDirectory("LeftOut")
    }

    /// A package of one file.
    static func record(_ path: String, lines: Int) -> LeftOutPackage {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        return LeftOutPackage(name: name, path: path, files: 1, lines: lines, testFiles: 0)
    }

    /// A target `name` with the files `sources`.
    static func target(_ name: String, _ sources: [String], type: String) -> DescribedTarget {
        DescribedTarget(
            name: name,
            type: type,
            moduleType: "SwiftTarget",
            path: type == "test" ? "Tests/\(name)" : "Sources/\(name)",
            sources: sources
        )
    }

    /// Writes the package in the folder `path`, whose library has a
    /// file of `lines` lines, and which depends on those in `others`,
    /// given from its own folder.
    mutating func add(_ path: String, lines: Int, dependingOn others: [String]) throws {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        let source = "Sources/\(name)/\(name).swift"
        try write("\(path)/Package.swift", lines: 1)
        try write("\(path)/\(source)", lines: lines)
        let target = Self.target(name, ["\(name).swift"], type: "library")
        describe(path, name: name, targets: [target], dependingOn: others)
    }

    /// Has SwiftPM describe the package in the folder `path` so.
    mutating func describe(
        _ path: String,
        name: String,
        targets: [DescribedTarget],
        dependingOn others: [String]
    ) {
        let own = folder.appendingPathComponent(path)
        packages[SourcePaths.resolve(own.path)] = DescribedPackage(
            name: name,
            targets: targets,
            dependencies: others.map { other in
                DescribedDependency(
                    identity: other,
                    type: DescribedDependency.localType,
                    location: own.appendingPathComponent(other).standardizedFileURL.path,
                    requirement: nil
                )
            }
        )
    }

    /// Writes a file of `lines` lines at `path`.
    func write(_ path: String, lines: Int) throws {
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(String(repeating: "// A line.\n", count: lines).utf8).write(to: url)
    }

    /// The packages a scan of `root` under the configuration `text`
    /// leaves out.
    func leftOut(configuration text: String) throws -> [LeftOutPackage] {
        let describer = Describer(packages: packages)
        let configuration = try SwiftStatsConfiguration.parse(text, path: "c.yml")
        let package = try describer.describePackage(at: root)
        return LeftOutPackages(root: root, configuration: configuration, describer: describer)
            .find(from: package, scanned: TargetResolver.resolve(package))
    }

    /// A scanner whose description of the package in the folder `path`
    /// takes a while, then writes the file `ended`.
    func scanner(slowOver path: String, ended: URL) -> PackageScanner {
        let slow = SlowDescriber(
            other: Describer(packages: packages),
            slow: SourcePaths.resolve(folder.appendingPathComponent(path).path),
            ended: ended
        )
        return PackageScanner(describer: slow, tools: SnapshotHarness.noTools)
    }

    /// The scan of `root`.
    func scan() throws -> ScanReport {
        try PackageScanner(describer: Describer(packages: packages), tools: SnapshotHarness.noTools)
            .scan(packageAt: root)
    }

    /// Removes the folder.
    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}
