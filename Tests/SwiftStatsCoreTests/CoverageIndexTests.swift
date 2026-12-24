//
//  CoverageIndexTests.swift
//  SwiftStatsCoreTests
//
//  Reading the coverage build's index (issue 57): what the run keeps of
//  it, and why it keeps nothing when it doesn't read, on the Links
//  fixture's recorded index and a toolchain of empty files.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The coverage run's reading of the index its build wrote.
@Suite("Coverage index")
struct CoverageIndexTests {
    /// The store the build leaves, from the build directory.
    private static let units = "out/v5/units"
    /// The library, from the toolchain's directory.
    private static let library = "usr/lib/libIndexStore.dylib"

    /// What reading the index gives for a copy of the Links fixture whose
    /// build directory and toolchain hold a store and a library unless
    /// `missing` names them, `source` made from the recorded index.
    private static func read(
        missing: Set<String>,
        source: @escaping @Sendable (RecordedIndexSource) throws -> any IndexStoreSource
    ) throws -> CoverageIndex {
        let fixture = try BuildFixture(.links)
        defer { fixture.remove() }
        let build = URL(fileURLWithPath: fixture.build)
        let toolchain = fixture.package.root.appendingPathComponent("Toolchain")
        for folder in [build, toolchain.appendingPathComponent("usr/lib")] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        if missing.contains(units) == false {
            try FileManager.default.createDirectory(
                at: build.appendingPathComponent(units),
                withIntermediateDirectories: true
            )
        }
        if missing.contains(library) == false {
            try Data().write(to: toolchain.appendingPathComponent(library))
        }
        let recorded = try LinksFixture.source(for: fixture)
        return CoverageIndex.read(
            command: CoverageCommand(root: fixture.package.root, build: build, toolchain: toolchain, lock: nil),
            library: toolchain.appendingPathComponent(library),
            package: try JSONDecoder().decode(
                DescribedPackage.self,
                from: RecordedFixture.links.data("describe.json")
            )
        ) { _, _ in try source(recorded) }
    }

    @Test("an index that reads is kept whole, and the run says its tests are linked by it")
    func reads() throws {
        let index = try Self.read(missing: [], source: \.self)

        #expect(index.snapshot?.readUnits.count == 14)
        #expect(index.options == ["links: " + CoverageIndexLinks.rule])
    }

    @Test("""
        one that doesn't read leaves the reason, without an absolute path, and the run says its tests are linked by \
        names
        """)
    func unread() throws {
        let noLibrary = try Self.read(missing: [Self.library], source: \.self)
        let noStore = try Self.read(missing: [Self.units], source: \.self)
        let empty = try Self.read(missing: []) { _ in RecordedIndexSource(units: [], records: []) }
        let refused = try Self.read(missing: []) { recorded in
            CountingIndexSource(recorded, failing: Set(recorded.unitNames()))
        }

        #expect(noLibrary.options == [
            "index: the toolchain has no libIndexStore.dylib (<package>/Toolchain/usr/lib)",
            "links: " + CoverageTestLinks.rule
        ])
        #expect(noStore.options.first == "index: the build wrote no index store at <build>/out")
        #expect(empty.options.first == "index: " + IndexAdapter.noUnitsReason)
        #expect(refused.options.first?.hasPrefix("index: ") == true)
        #expect([noLibrary, noStore, empty, refused].allSatisfy { $0.snapshot == nil && $0.options.count == 2 })
    }
}
