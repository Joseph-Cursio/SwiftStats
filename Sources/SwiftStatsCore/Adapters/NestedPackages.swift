//
//  NestedPackages.swift
//  SwiftStatsCore
//
//  The local packages in the scanned package's own folder that it depends
//  on (`.package(path: "Packages/Inner")`), directly or through other
//  packages. A compiler warning in one is placed in the package, so it is a
//  finding (`WarningReader`), and each T1 build compiles these packages
//  again so that every scan has it (`RootBuildProducts`). They are read
//  from `manifest.pif`, the projects SwiftPM last handed Swift Build in the
//  build directory, one for each package it compiles: its folder, and the
//  name its intermediates' folder has. SwiftPM's `workspace-state.json`
//  isn't used: it keeps a package's old name after its manifest gives
//  another. Nor is `swift package show-dependencies`: it repeats a package
//  for every path that reaches it, and crashes on packages that depend on
//  each other in a circle, which SwiftPM builds (all 6.4.4, measured).
//

import Foundation

/// Finds the local packages in a package's own folder.
enum NestedPackages {
    /// A package the build compiles.
    struct Package: Hashable {
        /// Its name, as its manifest gave it to the build.
        let name: String
        /// Its folder, absolute.
        let path: String
    }

    /// An entry of `manifest.pif`: a workspace, a project or a target.
    private struct Entry: Decodable {
        /// What it says.
        let contents: Contents
    }

    /// The part of an entry read here; a workspace or a target has no
    /// project's name or folder.
    private struct Contents: Decodable {
        /// Its identifier: a package's project's starts with
        /// `packagePrefix`.
        let guid: String?
        /// A project's name.
        let projectName: String?
        /// A project's folder.
        let projectDirectory: String?
    }

    /// Why a list that names no package can't be right: a build compiles
    /// the root package at least.
    private struct NoPackages: Error {}

    /// The file SwiftPM writes the projects to, in the build directory.
    static let projectsName = "manifest.pif"
    /// What the identifier of a package's project starts with; the project
    /// that builds all of them has another.
    private static let packagePrefix = "PACKAGE:"

    /// Whether `package` can have any: a package in its folder is reached
    /// by a path, from it or from another local package.
    static func arePossible(in package: DescribedPackage) -> Bool {
        package.dependencies.contains { $0.type == DescribedDependency.localType }
    }

    /// The packages the last build in the directory `build` compiled, the
    /// root included; an error when the file is missing, can't be read or
    /// names none.
    static func listed(in build: URL) throws -> [Package] {
        let data = try Data(contentsOf: build.appendingPathComponent(projectsName))
        let packages: [Package] = try JSONDecoder().decode([Entry].self, from: data).compactMap { entry in
            guard entry.contents.guid?.hasPrefix(packagePrefix) == true, let name = entry.contents.projectName,
                let path = entry.contents.projectDirectory else {
                return nil
            }
            return Package(name: name, path: path)
        }
        guard packages.isEmpty == false else {
            throw NoPackages()
        }
        return packages
    }

    /// The names, sorted, of those of `packages` in the folder whose real
    /// path is `root` and not under the build directory, whose real path is
    /// `build`: what `WarningReader` takes for a place in the package.
    static func names(of packages: [Package], root: String, build: String) -> [String] {
        let paths = SourcePaths(root: root, sources: [])
        let inFolder = packages.filter { package in
            package.path.hasPrefix(build + "/") == false && paths.packagePath(of: package.path, in: nil) != nil
        }
        return Set(inFolder.map(\.name)).sorted(by: NFC.precedes)
    }
}
