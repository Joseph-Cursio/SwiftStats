//
//  PlatformTableLocatorTests.swift
//  SwiftStatsCoreTests
//
//  Finding SwiftCodeMetrics' platform table without its bundle accessor
//  (M7b, design §1.4): each bundle layout found through `.candidates` over
//  temporary directories, the Swift Build layout before the flat one in a
//  directory and the directories in the order given, an unreadable table
//  passed over, a missing table read as `missing` with the exact warning
//  and no trap, a table file that doesn't decode named in that warning, a
//  given file or table, the products folder searched only for a bundle
//  other than the main one, and `.located` finding a real table under
//  `swift test`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Locating the platform table.
@Suite("Platform table locator")
struct PlatformTableLocatorTests {
    /// The Coupling fixture's trimmed table, whose SDK version is `fixture`.
    static let fixtureTable = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/Coupling/PlatformTable.json")

    /// The resource bundle's directory.
    private static let bundle = "SwiftCodeMetrics_SwiftCodeMetrics.bundle"
    /// The Swift Build layout's table file, under a candidate directory.
    private static let swiftBuildLayout = bundle + "/Contents/Resources/PlatformTable.json"
    /// The native build system's flat layout's table file, under a
    /// candidate directory.
    private static let flatLayout = bundle + "/PlatformTable.json"

    /// Writes the fixture table, its SDK version replaced by `version`, to
    /// `layout` under `directory`, returning the file.
    @discardableResult
    private static func write(version: String, layout: String, under directory: URL) throws -> URL {
        let text = try String(contentsOf: fixtureTable, encoding: .utf8)
            .replacingOccurrences(of: "\"sdkVersion\" : \"fixture\"", with: "\"sdkVersion\" : \"\(version)\"")
        let file = directory.appendingPathComponent(layout)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// New empty temporary directories, `count` of them, and a way to
    /// remove them.
    private static func directories(_ count: Int) throws -> (urls: [URL], remove: () -> Void) {
        let root = try SnapshotHarness.temporaryDirectory("PlatformTable")
        let urls = try (0..<count).map { index in
            let url = root.appendingPathComponent("candidate\(index)")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        return (urls, { try? FileManager.default.removeItem(at: root) })
    }

    @Test("the Swift Build layout is found through the candidates")
    func swiftBuildLayout() throws {
        let (urls, remove) = try Self.directories(1)
        defer { remove() }
        let file = try Self.write(version: "swift-build", layout: Self.swiftBuildLayout, under: urls[0])

        let located = PlatformTableLocator.locate(.candidates(urls))

        #expect(located.sdkVersion == "swift-build")
        #expect(located.file == file)
        #expect(located.warnings.isEmpty)
    }

    @Test("the flat layout is found through the candidates")
    func flatLayout() throws {
        let (urls, remove) = try Self.directories(1)
        defer { remove() }
        let file = try Self.write(version: "flat", layout: Self.flatLayout, under: urls[0])

        let located = PlatformTableLocator.locate(.candidates(urls))

        #expect(located.sdkVersion == "flat")
        #expect(located.file == file)
        #expect(located.warnings.isEmpty)
    }

    @Test("in one directory the Swift Build layout comes before the flat one")
    func layoutOrder() throws {
        let (urls, remove) = try Self.directories(1)
        defer { remove() }
        try Self.write(version: "flat", layout: Self.flatLayout, under: urls[0])
        try Self.write(version: "swift-build", layout: Self.swiftBuildLayout, under: urls[0])

        #expect(PlatformTableLocator.locate(.candidates(urls)).sdkVersion == "swift-build")
    }

    @Test("the first directory holding a table wins, in the order given")
    func candidateOrder() throws {
        let (urls, remove) = try Self.directories(3)
        defer { remove() }
        try Self.write(version: "second", layout: Self.flatLayout, under: urls[1])
        try Self.write(version: "third", layout: Self.swiftBuildLayout, under: urls[2])

        #expect(PlatformTableLocator.locate(.candidates(urls)).sdkVersion == "second")
        #expect(PlatformTableLocator.locate(.candidates([urls[2], urls[1], urls[0]])).sdkVersion == "third")
    }

    @Test("a table that doesn't decode is passed over for the next one")
    func undecodableSkipped() throws {
        let (urls, remove) = try Self.directories(2)
        defer { remove() }
        let broken = urls[0].appendingPathComponent(Self.swiftBuildLayout)
        try FileManager.default.createDirectory(
            at: broken.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "{\"sdkVersion\": 1}".write(to: broken, atomically: true, encoding: .utf8)
        try Self.write(version: "flat", layout: Self.flatLayout, under: urls[0])
        try Self.write(version: "later", layout: Self.swiftBuildLayout, under: urls[1])

        #expect(PlatformTableLocator.locate(.candidates(urls)).sdkVersion == "flat")
    }

    @Test("no table gives SwiftCodeMetrics' missing table and the exact warning, with no trap")
    func missing() throws {
        let (urls, remove) = try Self.directories(2)
        defer { remove() }

        let located = PlatformTableLocator.locate(.candidates(urls))

        #expect(located.sdkVersion == "missing")
        #expect(located.table == PlatformTableLocator.missing)
        #expect(located.table.types.isEmpty && located.table.freeFunctions.isEmpty)
        #expect(located.file == nil)
        let expected = "SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in "
            + "\(urls[0].path), \(urls[1].path)): platform types count as external, and coupling records "
            + "\"platform table: missing\", so it doesn't compare with a scan that found the table. Copy "
            + "SwiftCodeMetrics_SwiftCodeMetrics.bundle from the build's products folder beside the binary."
        #expect(located.warnings == [ScanWarning(file: nil, message: expected)])
    }

    @Test("table files that are there but don't decode are named in the missing warning")
    func undecodableNamed() throws {
        let (urls, remove) = try Self.directories(2)
        defer { remove() }
        let broken = urls[1].appendingPathComponent(Self.flatLayout)
        try FileManager.default.createDirectory(
            at: broken.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "{\"sdkVersion\": 1}".write(to: broken, atomically: true, encoding: .utf8)

        let located = PlatformTableLocator.locate(.candidates(urls))
        let given = PlatformTableLocator.locate(.file(broken))

        #expect(located.sdkVersion == "missing")
        let expected = "SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in "
            + "\(urls[0].path), \(urls[1].path); couldn't decode \(broken.path)): platform types count as external, "
            + "and coupling records \"platform table: missing\", so it doesn't compare with a scan that found the "
            + "table. Copy SwiftCodeMetrics_SwiftCodeMetrics.bundle from the build's products folder beside the binary."
        #expect(located.warnings == [ScanWarning(file: nil, message: expected)])
        #expect(given.sdkVersion == "missing")
        #expect(given.warnings == [PlatformTableLocator.missingWarning(looked: [broken], undecodable: [broken])])
        let clause = "(looked in \(broken.path); couldn't decode \(broken.path)):"
        #expect(given.warnings.first?.message.contains(clause) == true)
    }

    @Test("a given file is decoded, and one that doesn't exist gives the missing table and names it")
    func givenFile() throws {
        let (urls, remove) = try Self.directories(1)
        defer { remove() }
        let absent = urls[0].appendingPathComponent("PlatformTable.json")

        let fixture = PlatformTableLocator.locate(.file(Self.fixtureTable))
        let missing = PlatformTableLocator.locate(.file(absent))

        #expect(fixture.sdkVersion == "fixture")
        #expect(fixture.table.types.contains("View") && fixture.table.protocols.contains("View"))
        #expect(fixture.table.freeFunctions == ["print"])
        #expect(fixture.warnings.isEmpty)
        #expect(missing.sdkVersion == "missing")
        #expect(missing.warnings == [PlatformTableLocator.missingWarning(looked: [absent], undecodable: [])])
        #expect(missing.warnings.first?.message.contains("(looked in \(absent.path)):") == true)
    }

    @Test("a given table is used as it is")
    func givenTable() {
        let fixture = PlatformTableLocator.locate(.file(Self.fixtureTable))

        let given = PlatformTableLocator.locate(.table(fixture.table))

        #expect(given.table == fixture.table)
        #expect(given.file == nil)
        #expect(given.warnings.isEmpty)
    }

    @Test("the located search starts in the main bundle's resources and ends in the products folder")
    func locatedCandidates() {
        let directories = PlatformTableLocator.candidateDirectories
        let anchor = Bundle(for: PlatformTableLocator.Anchor.self)

        #expect(directories.first == Bundle.main.resourceURL?.standardizedFileURL)
        #expect(directories.last == anchor.bundleURL.deletingLastPathComponent().standardizedFileURL)
        #expect(Set(directories.map(\.path)).count == directories.count)
    }

    @Test("the products folder is searched for a bundle other than the main one, never for the main one's parent")
    func productsFolderOnlyForAnotherBundle() throws {
        let (urls, remove) = try Self.directories(2)
        defer { remove() }
        let main = try #require(Bundle(url: urls[0]))
        let other = try #require(Bundle(url: urls[1]))
        let parent = urls[0].deletingLastPathComponent().standardizedFileURL

        let alone = PlatformTableLocator.candidateDirectories(main: main, anchor: main)
        let apart = PlatformTableLocator.candidateDirectories(main: main, anchor: other)

        #expect(!alone.contains(parent))
        #expect(alone.contains(urls[0].standardizedFileURL))
        #expect(apart.last == parent)
        #expect(apart.contains(urls[1].standardizedFileURL))
        #expect(Set(apart.map(\.path)).count == apart.count)
    }

    @Test("under swift test the located table is a real one, read from one of the located directories")
    func locatedUnderTests() throws {
        let located = PlatformTableLocator.locate(.located)

        #expect(located.sdkVersion != "missing")
        #expect(located.warnings.isEmpty)
        let file = try #require(located.file)
        #expect(PlatformTableLocator.candidateDirectories.contains { file.path.hasPrefix($0.path + "/") })
    }
}
