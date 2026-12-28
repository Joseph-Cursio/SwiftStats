//
//  LeftOutPackages.swift
//  SwiftStatsCore
//
//  Finds the local packages a scan leaves out (PRD §7.14, issue 178): those
//  in the package's folder that it depends on by a path, directly or
//  through another package. SwiftPM lists only a package's own
//  dependencies, so each package found is described in turn. A package in
//  the folder that nothing depends on isn't looked for: those are mostly
//  test fixtures and samples.
//

import Foundation

/// Looks for the local packages in a package's folder.
struct LeftOutPackages: Sendable {
    /// A local package a dependency leads to.
    private struct Found: Sendable {
        /// Its folder, symbolic links resolved.
        let folder: String
        /// What SwiftPM says of it; nil when its folder has no manifest or
        /// SwiftPM can't describe it.
        let description: DescribedPackage?
    }

    /// Asks SwiftPM about each package.
    private let describer: any PackageDescriber
    /// The scanned package's folder, symbolic links resolved.
    private let root: String
    /// What `excluded:` names is no part of a package. The globs are in
    /// NFC and match paths in NFC, since a name can be spelled one way on
    /// disk and another in a manifest.
    private let excluded: [GlobPattern]

    /// Looks in the package at `root`, scanned under `configuration`.
    init(root: URL, configuration: SwiftStatsConfiguration, describer: any PackageDescriber) {
        self.root = SourcePaths.resolve(root.path)
        excluded = configuration.excluded.map { GlobPattern(NFC.normalized($0)) }
        self.describer = describer
    }

    /// The folders of the packages that `package`, whose folder is
    /// `folder`, depends on by a path, symbolic links resolved.
    private static func localFolders(of package: DescribedPackage, in folder: String) -> [String] {
        let base = URL(fileURLWithPath: folder, isDirectory: true)
        return package.dependencies.filter { $0.type == DescribedDependency.localType }.map { dependency in
            let url = URL(fileURLWithPath: dependency.location, relativeTo: base)
            return SourcePaths.resolve(url.standardizedFileURL.path)
        }
    }

    /// `target`, of the package in the folder `folder`, with paths from the
    /// folder around that.
    private static func target(_ target: TargetSummary, in folder: String) -> TargetSummary {
        TargetSummary(
            name: target.name,
            type: target.type,
            isTest: target.isTest,
            path: target.path.isEmpty ? folder : folder + "/" + target.path,
            files: target.files.map { folder + "/" + $0 },
            dependencies: target.dependencies
        )
    }

    /// The packages in the folder that `package` depends on, sorted by
    /// path. A file one of `scanned` compiles too, by a symbolic link, is
    /// scanned, so it isn't counted, and neither is a package without any
    /// other Swift file.
    func find(from package: DescribedPackage, scanned: [TargetSummary]) -> [LeftOutPackage] {
        guard NestedPackages.arePossible(in: package) else {
            return []
        }
        let inside = reached(from: package).filter { $0.folder.hasPrefix(root + "/") }
        let known = Set(scanned.flatMap(\.files).map { SourcePaths.resolve(root + "/" + $0) })
        return Parallel.map(inside) { record(of: $0, scanned: known) }
            .compactMap(\.self)
            .sorted { NFC.precedes($0.path, $1.path) }
    }

    /// Every package `package` reaches by paths, wherever it is, once each
    /// and without `package` itself.
    private func reached(from package: DescribedPackage) -> [Found] {
        var seen: Set<String> = [root]
        var reached: [Found] = []
        var next = Self.localFolders(of: package, in: root)
        while next.isEmpty == false {
            let found = Parallel.map(next.filter { seen.insert($0).inserted }) { folder in
                Found(folder: folder, description: description(of: folder))
            }
            reached += found
            next = found.flatMap { found in
                found.description.map { Self.localFolders(of: $0, in: found.folder) } ?? []
            }
        }
        return reached
    }

    /// What SwiftPM says of the package in `folder`; nil when it can't say.
    /// In a folder without a manifest, such as a submodule that isn't
    /// checked out, SwiftPM would describe the package around it.
    private func description(of folder: String) -> DescribedPackage? {
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path) else {
            return nil
        }
        return try? describer.describePackage(at: url)
    }

    /// The record of `package`, in the folder, without the files whose real
    /// paths are `scanned`; nil when it holds no other Swift file, or when
    /// it couldn't be described and `excluded:` names its manifest.
    private func record(of package: Found, scanned: Set<String>) -> LeftOutPackage? {
        let path = String(package.folder.dropFirst(root.count + 1))
        guard let description = package.description else {
            let name = package.folder.split(separator: "/").last.map(String.init) ?? path
            return isExcluded(path + "/Package.swift")
                ? nil
                : LeftOutPackage(name: name, path: path, files: nil, lines: nil, testFiles: nil)
        }
        let targets = TargetResolver.resolve(description).map { Self.target($0, in: path) }
        let lines = { (isTest: Bool) in
            Set(targets.filter { $0.isTest == isTest }.flatMap(\.files)).compactMap { file -> Int? in
                let isLeftOut = isExcluded(file) || scanned.contains(SourcePaths.resolve(root + "/" + file))
                return isLeftOut ? nil : physicalLines(of: file)
            }
        }
        let (sources, tests) = (lines(false), lines(true))
        guard sources.isEmpty == false || tests.isEmpty == false else {
            return nil
        }
        return LeftOutPackage(
            name: description.name,
            path: path,
            files: sources.count,
            lines: sources.reduce(0, +),
            testFiles: tests.count
        )
    }

    /// Whether `excluded:` names the file at `path` from the root.
    private func isExcluded(_ path: String) -> Bool {
        let normalized = NFC.normalized(path)
        return excluded.contains { $0.matches(normalized) }
    }

    /// The physical lines of the file at `path` from the root; nil when it
    /// can't be read or isn't UTF-8, which a scan skips.
    private func physicalLines(of path: String) -> Int? {
        guard let data = FileManager.default.contents(atPath: root + "/" + path) else {
            return nil
        }
        return String(data: data, encoding: .utf8).map(FileMeasure.physicalLines(in:))
    }
}
