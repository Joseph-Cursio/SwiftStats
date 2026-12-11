//
//  CouplingFixtureTests.swift
//  SwiftStatsCoreTests
//
//  The Coupling fixture's recordings (M7b, design §9.1 "Recordings"), made
//  by `Scripts/record-coupling-fixture.sh`: their shapes, their freshness
//  against the fixture they were made from, and their placeholders.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The Coupling fixture's recordings (M7b, design §9.1): each decodes with
/// the shape its readers expect, the dump is as fresh as the fixture it was
/// made from (so editing the fixture without re-recording fails here), and
/// the placeholders round-trip.
@Suite("Coupling fixture recordings")
struct CouplingFixtureTests {
    /// The fixture.
    private static let fixture = RecordedFixture.coupling
    /// Every recording.
    private static let recordings = ["build.stderr", "build.stdout", "describe.json", "reader.json", "toolchain.txt"]
    /// The top-level keys of `index-check.py dump`'s JSON.
    private static let dumpKeys: Set<String> = ["root", "store", "library", "units", "records", "files"]
    /// Paths shaped as the recording script's: the scratch inside the root,
    /// the toolchain inside the developer folder.
    private static let paths = IndexFixture.Paths(
        root: "/fixture-run/work/Coupling",
        build: "/fixture-run/work/Coupling/.swiftstats/index-build",
        dependency: "/fixture-run/work/CouplingDep",
        toolchain: "/fixture-run/Developer/Toolchains/Test.xctoolchain",
        temporary: "/fixture-run/temporary",
        developer: "/fixture-run/Developer"
    )
    /// The placeholders the recordings may hold: the Coupling fixture has no
    /// dependency, so no `@DEP@`.
    private static let placeholders = [
        IndexFixture.rootToken, IndexFixture.buildToken, IndexFixture.toolchainToken,
        IndexFixture.parentToken, IndexFixture.temporaryToken, IndexFixture.developerToken
    ]

    /// The JSON object in `data`.
    private static func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// The hex SHA-256 of each Swift source and manifest of the fixture, by
    /// path in it, leaving out `Recorded/` and build folders.
    private static func sourceHashes() throws -> [String: String] {
        let root = fixture.directory
        let entries = try #require(FileManager.default.enumerator(atPath: root.path))
        var hashes: [String: String] = [:]
        while let path = entries.nextObject() as? String {
            let name = URL(fileURLWithPath: path).lastPathComponent
            if [".build", ".swiftstats", ".swiftpm"].contains(name) || path == "Recorded" {
                entries.skipDescendants()
                continue
            }
            guard path.hasSuffix(".swift"), entries.fileAttributes?[.type] as? FileAttributeType == .typeRegular else {
                continue
            }
            hashes[path] = ContentHash.sha256(try Data(contentsOf: root.appendingPathComponent(path)))
        }
        return hashes
    }

    @Test("the dump holds the reader's keys and names its store and library by placeholder")
    func dumpShape() throws {
        let dump = try Self.object(Self.fixture.data("reader.json"))
        let library = try #require(dump["library"] as? [String: Any])

        #expect(Set(dump.keys) == Self.dumpKeys)
        #expect(dump["root"] as? String == IndexFixture.rootToken)
        #expect(dump["store"] as? String == IndexFixture.buildToken + "/out")
        #expect(library["path"] as? String == IndexFixture.toolchainToken + "/usr/lib/libIndexStore.dylib")
    }

    @Test("""
        the dump reads as a recorded index source: 26 units, one per file of the built targets and one for \
        the generated test entry point, none of the plugin's
        """)
    func dumpReads() throws {
        let source = try RecordedIndexSource(recording: Self.fixture.data("reader.json"), restoring: [:])
        let modules = Set(source.units.values.map(\.module))
        let generated = source.units.values.filter { $0.mainFile.hasPrefix(IndexFixture.buildToken) }

        #expect(source.units.count == 26)
        #expect(source.units.values.filter { $0.mainFile.hasPrefix(IndexFixture.rootToken + "/") }.count == 25)
        #expect(generated.map(\.mainFile) == [
            IndexFixture.buildToken + "/out/Intermediates.noindex/CouplingFixture.build/Debug/"
                + "CouplingCoreTests-p.build/DerivedSources/test_entry_point.swift"
        ])
        #expect(generated.map(\.module) == ["CouplingCoreTests"])
        #expect(modules == [
            "CouplingCore", "CouplingCoreTests", "CouplingExt", "CouplingUI", "coupling_base", "coupling_tool"
        ])
        #expect(source.units.values.contains { $0.mainFile.contains("/Plugins/") } == false)
    }

    @Test("the describe decodes as the T1 describe, with the seven targets, the plugin's among them")
    func describeShape() throws {
        let data = try Self.fixture.data("describe.json")
        let package = try JSONDecoder().decode(DescribedPackage.self, from: data)
        let targets = Dictionary(uniqueKeysWithValues: package.targets.map { ($0.name, "\($0.type) \($0.c99name)") })

        #expect(try Self.object(data)["path"] as? String == IndexFixture.rootToken)
        #expect(package.name == Self.fixture.manifestName)
        #expect(targets == [
            "CouplingCore": "library CouplingCore", "coupling-base": "library coupling_base",
            "CouplingUI": "library CouplingUI", "CouplingExt": "library CouplingExt",
            "coupling-tool": "executable coupling_tool", "CouplingPlugin": "plugin CouplingPlugin",
            "CouplingCoreTests": "test CouplingCoreTests"
        ])
    }

    @Test("the text recordings hold the toolchain and the build's output")
    func textShape() throws {
        let toolchain = try Self.fixture.text("toolchain.txt").split(separator: "\n")
        let stderr = try Self.fixture.text("build.stderr")

        #expect(toolchain.count == 2)
        #expect(toolchain.first?.hasPrefix("toolchain: ") == true)
        #expect(toolchain.last == ".swift-version: absent")
        #expect(stderr.contains("ms\t\(IndexFixture.rootToken)/Sources/CouplingCore/"))
        #expect(try Self.fixture.text("build.stdout").isEmpty == false)
    }

    @Test("the dump records the BOM file's line 1 with the BOM's three bytes counted in its columns")
    func bomColumns() throws {
        let source = try RecordedIndexSource(recording: Self.fixture.data("reader.json"), restoring: [:])
        let record = try #require(source.records.values.first { $0.file.hasSuffix("/Sources/CouplingCore/Bom.swift") })
        let lineOne = record.occurrences.filter { $0.line == 1 }.map { "\($0.column) \($0.name)" }

        #expect(Set(lineOne).isSuperset(of: [
            "11 BOMType", "26 lineOne()", "39 Shop", "44 Item", "51 Shop", "56 Item", "78 BOMType", "87 Equatable"
        ]))
    }

    @Test("the dump hashes the Coupling fixture's files as they are")
    func readerFresh() throws {
        let files = try JSONDecoder().decode(IndexFixture.DumpFiles.self, from: Self.fixture.data("reader.json")).files
        let prefix = IndexFixture.rootToken + "/"
        var recorded: [String: String] = [:]
        for file in files {
            #expect(file.path.hasPrefix(prefix), "\(file.path) isn't under the root")
            recorded[String(file.path.dropFirst(prefix.count))] = file.sha256
        }

        #expect(recorded == (try Self.sourceHashes()), "re-record with \(Self.fixture.script)")
    }

    @Test("restoring a run's paths and redacting them again gives every recording back")
    func placeholdersRoundTrip() throws {
        for name in Self.recordings {
            let text = try Self.fixture.text(name)
            let restored = IndexFixture.restore(text, paths: Self.paths)
            #expect(Self.placeholders.allSatisfy { restored.contains($0) == false }, "\(name)")
            #expect(text.contains(IndexFixture.dependencyToken) == false, "\(name)")
            #expect(IndexFixture.redact(restored, paths: Self.paths) == text, "\(name)")
        }
        let stderr = try Self.fixture.text("build.stderr", restoring: Self.paths)
        #expect(stderr.contains("/fixture-run/Developer/Toolchains/Test.xctoolchain/usr/bin/swift-frontend"))
    }

    @Test("no recording names this machine's paths")
    func nothingPrivate() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let machinePaths = ["/Users/", "/private/", "/var/folders/", "/Applications/", home]

        for name in Self.recordings {
            let text = try Self.fixture.text(name)
            #expect(machinePaths.allSatisfy { text.contains($0) == false }, "\(name)")
        }
    }
}
