//
//  CouplingPackage.swift
//  SwiftStatsCoreTests
//
//  A package on disk for one measure by the syntax coupling properties
//  (M7b, design §9.4): a drafted package's targets (`SyntaxModuleDraft`) or
//  hand-written ones, or one corpus file as the only file of a library target `Lib` (a test
//  target `LibTests` when a component of its path is `Tests`), written to a
//  temporary directory with the targets SwiftPM would describe and the
//  package's module names. The property calls `PackageScanner.measure`
//  itself, in its own body, over `targets` or a reordering of them, and
//  removes the package once measured. Nothing runs SwiftPM.
//

import Foundation
@testable import SwiftStatsCore

/// A temporary package and the targets a scan measures in it.
struct CouplingPackage {
    /// The package on disk.
    let package: TemporaryPackage
    /// Its targets, as `TargetResolver` orders them.
    let targets: [TargetSummary]
    /// Its module names.
    let names: ModuleNames

    /// The package root.
    var root: URL {
        package.root
    }

    /// The package of `draft`, with today's names.
    init(_ draft: SyntaxModuleDraft) throws {
        try self.init(draft, names: .standard)
    }

    /// The package of `draft`, its slots, targets and C99 names spelled
    /// from `names`.
    init(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) throws {
        try self.init(files: draft.files(names: names), described: draft.describedTargets(names: names))
    }

    /// The package whose only file holds `bytes` as they are (a byte
    /// order mark and CR LF line ends kept), named `path`'s last
    /// component, in a library target `Lib`, or a test target `LibTests`
    /// when a component of `path` is `Tests`.
    init(single bytes: [UInt8], path: String) throws {
        let name = path.split(separator: "/").last.map(String.init) ?? "File.swift"
        let isTest = path.split(separator: "/").contains("Tests")
        let target = isTest ? "LibTests" : "Lib"
        let folder = isTest ? "Tests/\(target)" : "Sources/\(target)"
        let described = DescribedTarget(
            name: target,
            type: isTest ? "test" : "library",
            moduleType: "SwiftTarget",
            path: folder,
            sources: [name]
        )
        try self.init(files: [target: [(name: name, source: "")]], described: [described])
        try Data(bytes).write(to: root.appendingPathComponent("\(folder)/\(name)"))
    }

    /// The package of `files`, by target name, each a file name under its
    /// target's path and its text, described as `described` (a drafted
    /// package's, or a hand-written one's in the examples).
    init(files: [String: [(name: String, source: String)]], described: [DescribedTarget]) throws {
        var written: [String: String] = [:]
        for target in described {
            for (name, source) in files[target.name] ?? [] {
                written["\(target.path)/\(name)"] = source
            }
        }
        package = try TemporaryPackage(written, targets: described)
        targets = TargetResolver.resolve(DescribedPackage(name: "Probe", targets: package.targets))
        names = ModuleNames(targets: package.targets)
    }

    /// The targets reordered by `keys`: targets, and each target's files,
    /// sorted by the key at their place (taken round `keys`), ties kept in
    /// place; the files' paths unchanged.
    func reordered(by keys: [Int]) -> [TargetSummary] {
        let shuffled = { (count: Int, offset: Int) -> [Int] in
            Array(0..<count).sorted { lhs, rhs in
                let left = keys.isEmpty ? 0 : keys[(lhs + offset) % keys.count]
                let right = keys.isEmpty ? 0 : keys[(rhs + offset) % keys.count]
                return left == right ? lhs < rhs : left < right
            }
        }
        return shuffled(targets.count, 0).enumerated().map { position, place in
            let target = targets[place]
            let files = shuffled(target.files.count, position + 1).map { target.files[$0] }
            return TargetSummary(
                name: target.name,
                type: target.type,
                isTest: target.isTest,
                path: target.path,
                files: files,
                dependencies: target.dependencies
            )
        }
    }

    /// Removes the package.
    func remove() {
        package.remove()
    }
}
