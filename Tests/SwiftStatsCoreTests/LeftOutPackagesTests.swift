import Foundation
@testable import SwiftStatsCore
import Testing

/// Which local packages a scan says it left out, and how much they hold
/// (PRD §7.14, issue 178).
@Suite("Packages left out of a scan")
struct LeftOutPackagesTests {
    @Test("packages in the folder are found through others, wherever those are, once each; the rest aren't")
    func reached() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Packages/B", "../Beside"])
        try layout.add("root/Packages/B", lines: 3, dependingOn: ["../A", "../.."])
        try layout.add("root/Packages/A", lines: 5, dependingOn: ["../B"])
        try layout.add("Beside", lines: 1, dependingOn: ["../root/Packages/C"])
        try layout.add("root/Packages/C", lines: 7, dependingOn: [])
        try layout.add("root/Packages/Unused", lines: 1, dependingOn: [])

        #expect(try layout.leftOut(configuration: "") == [
            LeftOutLayout.record("Packages/A", lines: 5), LeftOutLayout.record("Packages/B", lines: 3),
            LeftOutLayout.record("Packages/C", lines: 7)
        ])
    }

    @Test("without a dependency by a path, SwiftPM isn't asked and nothing is left out")
    func noLocalDependency() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: [])
        try layout.add("root/Packages/Unused", lines: 1, dependingOn: [])

        #expect(try layout.leftOut(configuration: "").isEmpty)
    }

    @Test("a folder that is missing, has no manifest or can't be described is named, its size unknown")
    func unreadable() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Missing", "Empty", "Broken"])
        try FileManager.default.createDirectory(
            at: layout.root.appendingPathComponent("Empty"),
            withIntermediateDirectories: true
        )
        // SwiftPM would describe the package around an empty folder.
        let around = LeftOutLayout.target("root", ["root.swift"], type: "library")
        layout.describe("root/Empty", name: "Root", targets: [around], dependingOn: [])
        try layout.write("root/Broken/Package.swift", lines: 1)

        let unknown = ["Broken", "Empty", "Missing"].map { name in
            LeftOutPackage(name: name, path: name, files: nil, lines: nil, testFiles: nil)
        }
        #expect(try layout.leftOut(configuration: "") == unknown)
        #expect(try layout.leftOut(configuration: "excluded: ['Broken/**', 'Empty/**']\n") == [unknown[2]])
    }

    @Test("""
        test files are counted apart; a file that is excluded, isn't UTF-8 or is scanned through a link isn't \
        counted, and neither is a package without any other
        """)
    func counting() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Kit", "Vendor", "Linked"])
        try layout.add("root/Kit", lines: 1, dependingOn: [])
        try layout.write("root/Kit/Sources/Kit/Two.swift", lines: 4)
        try Data("// No newline at the end".utf8)
            .write(to: layout.root.appendingPathComponent("Kit/Sources/Kit/Three.swift"))
        try Data([0xFF, 0x0A]).write(to: layout.root.appendingPathComponent("Kit/Sources/Kit/Latin.swift"))
        try layout.write("root/Kit/Sources/Kit/Made.generated.swift", lines: 9)
        try layout.write("root/Kit/Tests/KitTests/KitTests.swift", lines: 6)
        let sources = ["Kit.swift", "Two.swift", "Three.swift", "Latin.swift", "Made.generated.swift"]
        layout.describe(
            "root/Kit",
            name: "Toolkit",
            targets: [
                LeftOutLayout.target("Kit", sources, type: "library"),
                LeftOutLayout.target("KitTests", ["KitTests.swift"], type: "test")
            ],
            dependingOn: []
        )
        try layout.add("root/Vendor", lines: 1, dependingOn: [])
        try layout.add("root/Linked", lines: 1, dependingOn: [])
        try FileManager.default.createSymbolicLink(
            at: layout.root.appendingPathComponent("Sources/root/Linked.swift"),
            withDestinationURL: layout.root.appendingPathComponent("Linked/Sources/Linked/Linked.swift")
        )
        layout.describe(
            "root",
            name: "root",
            targets: [LeftOutLayout.target("root", ["root.swift", "Linked.swift"], type: "library")],
            dependingOn: ["Kit", "Vendor", "Linked"]
        )

        #expect(try layout.leftOut(configuration: "excluded: ['Vendor/**', '**/*.generated.swift']\n") == [
            LeftOutPackage(name: "Toolkit", path: "Kit", files: 3, lines: 6, testFiles: 1)
        ])
    }

    @Test("excluded: names a folder in either spelling of its accents", arguments: ["B\u{FC}cher", "Bu\u{308}cher"])
    func spelling(_ glob: String) throws {
        for folder in ["B\u{FC}cher", "Bu\u{308}cher"] {
            var layout = try LeftOutLayout()
            defer { layout.remove() }
            try layout.add("root", lines: 1, dependingOn: [folder, "Lost"])
            try layout.add("root/\(folder)", lines: 1, dependingOn: [])

            #expect(try layout.leftOut(configuration: "").count == 2)
            #expect(try layout.leftOut(configuration: "excluded: ['\(glob)/**', 'Lost/**']\n").isEmpty)
        }
    }

    @Test("the search ends before the build could start, so a scan stopped there leaves no SwiftPM running")
    func refused() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Kit"])
        try layout.add("root/Kit", lines: 1, dependingOn: [])
        let ended = layout.folder.appendingPathComponent("ended")
        var endedFirst: [Bool] = []
        let saving = IndexSaving { _, _ in
            endedFirst.append(FileManager.default.fileExists(atPath: ended.path))
            throw ScanError.notAPackage("stopped")
        }

        #expect(throws: ScanError.notAPackage("stopped")) {
            _ = try layout.scanner(slowOver: "root/Kit", ended: ended)
                .saving(nil, index: saving)
                .scan(packageAt: layout.root, tiers: RequestedTiers(index: true))
        }
        #expect(endedFirst == [true])
    }

    @Test("a folder that is a link counts by where it leads: outside, it isn't in the folder")
    func links() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Out", "In"])
        try layout.add("Elsewhere", lines: 1, dependingOn: [])
        try layout.add("root/Packages/Kit", lines: 2, dependingOn: [])
        for (name, target) in [("Out", "Elsewhere"), ("In", "root/Packages/Kit")] {
            try FileManager.default.createSymbolicLink(
                at: layout.root.appendingPathComponent(name),
                withDestinationURL: layout.folder.appendingPathComponent(target)
            )
        }

        #expect(try layout.leftOut(configuration: "") == [LeftOutLayout.record("Packages/Kit", lines: 2)])
    }

    @Test("SwiftPM's own description names the coverage fixture's nested package")
    func swiftPM() throws {
        let root = MutationFixture.coverageDirectory
        let describer = SwiftPMPackageDescriber()
        let package = try describer.describePackage(at: root)
        let found = LeftOutPackages(root: root, configuration: try .parse("", path: "c.yml"), describer: describer)
            .find(from: package, scanned: TargetResolver.resolve(package))

        #expect(found == [LeftOutPackage(name: "Helper", path: "Nested/Helper", files: 1, lines: 4, testFiles: 0)])
    }

    @Test("a scan's report holds them, its JSON too, and keeps them when results are carried into it")
    func report() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 1, dependingOn: ["Kit"])
        try layout.add("root/Kit", lines: 3, dependingOn: [])

        let report = try layout.scan()
        let status = try #require(report.collectors.first)
        let carried = report.with(history: nil, status: status)
        let decoded = try JSONDecoder().decode(ScanReport.self, from: ScanReportEncoder.encode(report))

        #expect(report.leftOutPackages == [LeftOutLayout.record("Kit", lines: 3)])
        #expect(carried.leftOutPackages == report.leftOutPackages)
        #expect(decoded == report)
    }
}
