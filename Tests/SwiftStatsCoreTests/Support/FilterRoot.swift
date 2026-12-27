//
//  FilterRoot.swift
//  SwiftStatsCoreTests
//
//  A package root on disk for the unit filter's tests on paths, with units
//  that name its files.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A temporary package root holding empty files, which each test
/// removes.
struct FilterRoot {
    /// A store of units that wrote no record.
    struct UnitsOnly: IndexStoreSource {
        /// The units.
        let units: [IndexUnitFact]

        /// The units' names, as given.
        func unitNames() -> [String] {
            units.map(\.name)
        }

        /// The unit named `name`.
        func unit(named name: String) throws -> IndexUnitFact {
            try #require(units.first { $0.name == name })
        }

        /// No record: no unit names one.
        func record(named name: String) throws -> IndexRecordFact {
            throw ScanError.commandFailed("record", 1, name)
        }
    }

    /// The root's real path.
    let path: String

    /// The scratch folder's real path.
    var build: String {
        path + "/.swiftstats/index-build"
    }

    /// A fresh root holding an empty file at each of `files` (paths
    /// in the package).
    init(files: [String]) throws {
        let manager = FileManager.default
        let url = manager.temporaryDirectory.appendingPathComponent("FilterRoot-\(UUID().uuidString)")
        try manager.createDirectory(at: url, withIntermediateDirectories: true)
        path = WorkCopyHarness.realPath(url)
        for file in files {
            let fileURL = URL(fileURLWithPath: path).appendingPathComponent(file)
            try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: fileURL)
        }
    }

    /// Deletes the root.
    func remove() {
        try? FileManager.default.removeItem(atPath: path)
    }

    /// Writes an empty file for each of `units` in the scratch folder's
    /// store; the folder they are in.
    func store(_ units: [IndexUnitFact]) throws -> String {
        let store = build + "/" + BuildSession.storeDirectory + "/" + BuildSession.unitsPath
        try FileManager.default.createDirectory(atPath: store, withIntermediateDirectories: true)
        for unit in units {
            try Data().write(to: URL(fileURLWithPath: store + "/" + unit.name))
        }
        return store
    }

    /// A filter for the root with `package`.
    func filter(_ package: DescribedPackage) throws -> UnitFilter {
        try UnitFilter(root: path, scratch: build, package: package)
    }

    /// A unit named `name` of `module` whose main file is `file` (a
    /// path in the package).
    func unit(_ name: String, module: String, file: String) -> IndexUnitFact {
        IndexUnitFact(
            name: name,
            module: module,
            mainFile: path + "/" + file,
            target: "arm64-apple-macos14.0",
            isSystem: false,
            modified: IndexUnitFact.ModificationDate(seconds: 1, nanoseconds: 0),
            records: [],
            moduleDependencies: []
        )
    }
}
