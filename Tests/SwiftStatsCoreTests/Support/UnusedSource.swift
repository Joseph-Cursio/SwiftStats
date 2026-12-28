//
//  UnusedSource.swift
//  SwiftStatsCoreTests
//
//  One file of a module `Lib`, measured as a scan measures it, and what
//  outskirts would list in it, written by hand: for the tests of the
//  entries left out because of how the source is written (`CodingSupport`,
//  `KeptMarks`). outskirts isn't run.
//

import Foundation
@testable import SwiftStatsCore

/// A measured file and outskirts' entries on it.
struct UnusedSource {
    /// What an entry says of a declaration.
    struct Entry {
        /// The declaration as the source writes it, up to the end of its
        /// name; its first place in the source is the one meant.
        let written: String
        /// outskirts' kind.
        let kind: String
        /// Its name, as outskirts gives it.
        let name: String
        /// Its USR.
        let usr: String
        /// Its hint.
        let hint: String

        /// An unused `kind` written as `written`, named by its last word.
        static func unused(_ kind: String, _ written: String) -> Self {
            let last = written.split(separator: " ").last.map(String.init)
            return Self(written: written, kind: kind, name: last ?? written, usr: "s:3Lib1ayyF", hint: "unused")
        }
    }

    /// The file's path in the package.
    static let file = "Sources/Lib/Lib.swift"

    /// The file's text.
    let source: String
    /// The package, measured.
    let harness: MappingHarness

    /// What a scan gives the mapping.
    private var scan: IndexAdapter.Scan {
        IndexAdapter.Scan(
            root: harness.package.root,
            records: harness.measured.records,
            types: harness.measured.types,
            files: harness.measured.files,
            targets: harness.targets,
            topLevelLines: harness.measured.topLevelLines,
            fileScopedTypes: harness.measured.fileScopedTypes,
            warnings: harness.measured.warnings
        )
    }

    /// The package whose one file is `source`.
    init(_ source: String) throws {
        self.source = source
        harness = try MappingHarness(try TemporaryPackage([Self.file: source]))
    }

    /// The classes of `entries` in `source`, whose package is removed again.
    static func classes(_ entries: [Entry], in source: String) throws -> [PeripheryEntryClass] {
        let made = try Self(source)
        defer { made.remove() }
        return try made.entries(entries, changed: false).map(\.entryClass)
    }

    /// `entries` as outskirts' `roots` run gives them, classed; the file
    /// changed during the scan when `changed` says so.
    func entries(_ entries: [Entry], changed: Bool) throws -> [PeripheryEntry] {
        let root = WorkCopyHarness.realPath(harness.package.root)
        let package = DescribedPackage(name: "Probe", targets: harness.package.targets)
        let measured = harness.measured
        let context = PeripheryOutput.Context(
            root: root,
            scratch: root + "/.swiftstats/index-build",
            package: package,
            modules: try BuildSession.moduleMap(of: package),
            files: Dictionary(measured.files.map { ($0.path, $0.module) }) { first, _ in first },
            changedFiles: changed ? [Self.file] : [],
            records: measured.records,
            localUSRs: [],
            types: measured.types,
            markedLines: PackageScanner.parsedByPath(measured.parsed).mapValues(KeptMarks.lines(in:))
        )
        let objects = try entries.map { entry -> [String: Any] in
            [
                "accessibility": "internal", "attributes": [String](), "hints": [entry.hint], "ids": [entry.usr],
                "kind": entry.kind, "location": "\(root)/\(Self.file):\(try place(of: entry))",
                "modifiers": [String](), "modules": ["Lib"], "name": entry.name
            ]
        }
        return try PeripheryOutput.decode(try PeripheryOutputTests.json(objects), run: .roots, context: context)
    }

    /// The report the mapping makes of `entries`.
    func report(_ entries: [Entry]) throws -> DeadCodeReport {
        let classed = try self.entries(entries, changed: false)
        let output = PeripheryOutput(version: "3.28.0", retained: [], entries: classed)
        return DeadCodeMapper(scan: scan, index: nil).report(output)
    }

    /// The line and column of `entry`'s name.
    private func place(of entry: Entry) throws -> String {
        guard let found = source.firstRange(of: entry.written) else {
            throw IndexFixtureScanError(description: "the source doesn't hold \(entry.written)")
        }
        let nameLength = entry.written.split(separator: " ").last?.utf8.count ?? 0
        let before = source[..<found.upperBound].split(separator: "\n", omittingEmptySubsequences: false)
        return "\(before.count):\((before.last?.utf8.count ?? 0) - nameLength + 1)"
    }

    /// Removes the package.
    func remove() {
        harness.remove()
    }
}
