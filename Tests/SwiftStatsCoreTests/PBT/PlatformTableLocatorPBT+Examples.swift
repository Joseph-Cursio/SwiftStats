//
//  PlatformTableLocatorPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the platform table search's property, each calling
//  its check: a good table in the second directory behind bad files in the
//  first, and two directories where nothing decodes. Then the meta-tests,
//  which feed two planted defects' results to that check: the flat place
//  tried before the Swift Build one, and a warning that leaves out the
//  files that didn't decode.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The search's named examples and planted defects.
extension PlatformTableLocatorPBT {
    /// Writes `directories` in a new temporary directory, gives them to
    /// `body` with their layout, and removes them.
    private static func withLayout(
        _ directories: [[LocatorLayoutGen.Place]],
        body: (LocatorLayoutGen.Layout, [URL]) throws -> Void
    ) throws {
        let root = try SnapshotHarness.temporaryDirectory("PlatformTablePBT")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = LocatorLayoutGen.Layout(directories: directories)
        try body(layout, try layout.write(under: root))
    }

    @Test("a table in the second directory is read past two files of the first that don't decode")
    func secondDirectoryValid() throws {
        try Self.withLayout([[.empty, .folder], [.absent, .good]]) { layout, directories in
            let located = PlatformTableLocator.locate(.candidates(directories))

            #expect(Self.checkSearch(located, of: layout, in: directories))
            #expect(located.sdkVersion == "place 3")
            #expect(located.file == directories[1].appendingPathComponent(LocatorLayoutGen.files[1]))
        }
    }

    @Test("when no table decodes the table is the missing one, and the warning names each bad file in order")
    func allUndecodable() throws {
        try Self.withLayout([[.missingKey, .notJSON], [.wrongType, .absent]]) { layout, directories in
            let located = PlatformTableLocator.locate(.candidates(directories))
            let bad = [
                directories[0].appendingPathComponent(LocatorLayoutGen.files[0]).path,
                directories[0].appendingPathComponent(LocatorLayoutGen.files[1]).path,
                directories[1].appendingPathComponent(LocatorLayoutGen.files[0]).path
            ]

            #expect(Self.checkSearch(located, of: layout, in: directories))
            #expect(located.sdkVersion == "missing")
            #expect(located.warnings.first?.message.contains(
                "(looked in \(directories[0].path), \(directories[1].path); "
                    + "couldn't decode \(bad.joined(separator: ", ")))"
            ) == true)
        }
    }

    @Test("a planted defect's result fails the search's law: the flat place tried first")
    func flatFirstDefectDetected() throws {
        try Self.withLayout([[.good, .good]]) { layout, directories in
            let planted = PlatformTableLocator.Located(
                table: LocatorLayoutGen.table(at: 1),
                file: directories[0].appendingPathComponent(LocatorLayoutGen.files[1]),
                warnings: []
            )

            PlantedDefect.expectDetected("the flat place tried first", sourceLocation: #_sourceLocation) {
                Self.checkSearch(planted, of: layout, in: directories)
            }
        }
    }

    @Test("a planted defect's result fails the search's law: the files that didn't decode not named")
    func badFilesUnnamedDefectDetected() throws {
        try Self.withLayout([[.empty, .absent], [.absent, .folder]]) { layout, directories in
            let planted = PlatformTableLocator.Located(
                table: PlatformTableLocator.missing,
                file: nil,
                warnings: [PlatformTableLocator.missingWarning(looked: directories, undecodable: [])]
            )

            PlantedDefect.expectDetected("bad files not named", sourceLocation: #_sourceLocation) {
                Self.checkSearch(planted, of: layout, in: directories)
            }
        }
    }
}
