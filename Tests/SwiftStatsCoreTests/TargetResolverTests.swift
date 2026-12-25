import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("TargetResolver")
struct TargetResolverTests {
    private static func target(_ name: String, type: String, path: String, sources: [String]) -> DescribedTarget {
        DescribedTarget(name: name, type: type, moduleType: "SwiftTarget", path: path, sources: sources)
    }

    @Test("files are joined to the target path, Swift only, sorted; targets sorted by name")
    func mapping() {
        let package = DescribedPackage(name: "Pkg", targets: [
            Self.target("Lib", type: "library", path: "Sources/Lib", sources: ["B.swift", "A.swift", "shim.c"]),
            Self.target("LibTests", type: "test", path: "Tests/LibTests", sources: ["T.swift"]),
            Self.target("CLib", type: "library", path: "Sources/CLib", sources: ["shim.c"]),
            Self.target("Bin", type: "binary", path: "", sources: [])
        ])

        let targets = TargetResolver.resolve(package)

        #expect(targets.map(\.name) == ["Lib", "LibTests"])
        #expect(targets[0].files == ["Sources/Lib/A.swift", "Sources/Lib/B.swift"])
        #expect(targets[0].isTest == false)
        #expect(targets[1].isTest)
    }

    @Test("a target rooted at the package gives paths with no ./ prefix")
    func rootTarget() {
        let package = DescribedPackage(name: "Pkg", targets: [
            Self.target("Tool", type: "executable", path: ".", sources: ["main.swift", "./Sub/../Util.swift"])
        ])

        let target = TargetResolver.resolve(package)[0]

        #expect(target.path.isEmpty)
        #expect(target.files == ["Util.swift", "main.swift"])
    }

    @Test("SwiftPM's own file choice is used: resources, symlinks, bundles, Sources-based tests; it writes nothing")
    func againstSwiftPM() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TargetResolverTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let files = [
            "Sources/Lib/A.swift",
            "Sources/Lib/Fixtures/Copied.swift",
            "Sources/Lib/Lib.docc/Step.swift",
            "Sources/Lib/Extra.bundle/Kept.swift",
            "Sources/Lib/bundle/AlsoKept.swift",
            "Shared/Linked.swift",
            "Sources/LibTests/T.swift"
        ]
        for file in files {
            let url = root.appendingPathComponent(file)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("let value = 1\n".utf8).write(to: url)
        }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("Sources/Lib/Linked").path,
            withDestinationPath: "../../Shared"
        )
        let manifest = """
        // swift-tools-version: 5.9
        import PackageDescription
        let package = Package(name: "Probe", targets: [
            .target(name: "Lib", resources: [.copy("Fixtures")]),
            .testTarget(name: "LibTests", dependencies: ["Lib"])
        ])
        """
        try Data(manifest.utf8).write(to: root.appendingPathComponent("Package.swift"))

        let before = try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted()
        let scratch = "SwiftStats-\(UUID().uuidString)"
        let described = try SwiftPMPackageDescriber().describePackage(at: root, scratchName: scratch, environment: [:])
        let targets = TargetResolver.resolve(described)

        #expect(targets.map(\.name) == ["Lib", "LibTests"])
        #expect(targets[0].files == [
            "Sources/Lib/A.swift",
            "Sources/Lib/Extra.bundle/Kept.swift",
            "Sources/Lib/Linked/Linked.swift",
            "Sources/Lib/bundle/AlsoKept.swift"
        ])
        #expect(targets[1].files == ["Sources/LibTests/T.swift"])
        // SwiftPM makes a `.build/` where it runs, unless it is given another
        // place, and a lock file named after that place: a scan leaves none.
        let temporary = FileManager.default.temporaryDirectory.path
        let left = try FileManager.default.contentsOfDirectory(atPath: temporary).filter { $0.contains(scratch) }
        #expect(left.isEmpty)
        #expect(try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted() == before)
    }

    @Test("with TMPDIR naming another folder, describing a package leaves no lock file of its own there")
    func otherTemporaryFolder() throws {
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("TargetResolverTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let root = work.appendingPathComponent("Package")
        let temporary = work.appendingPathComponent("tmp")
        for folder in [root, temporary] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let manifest = """
        // swift-tools-version: 5.9
        import PackageDescription
        let package = Package(name: "Probe")
        """
        try Data(manifest.utf8).write(to: root.appendingPathComponent("Package.swift"))
        let scratch = "SwiftStats-\(UUID().uuidString)"

        let described = try SwiftPMPackageDescriber()
            .describePackage(at: root, scratchName: scratch, environment: ["TMPDIR": temporary.path])

        #expect(described.name == "Probe")
        // SwiftPM may leave files of its own there, which aren't SwiftStats' to remove.
        let left = try FileManager.default.contentsOfDirectory(atPath: temporary.path)
        #expect(left.contains { $0.contains(scratch) } == false)
    }

    @Test("SwiftPM's lock is looked for in the first of TMPDIR, TEMP and TMP that is set, when it is a full path")
    func lockFolder() {
        let usual = FileManager.default.temporaryDirectory
        let folder = { (environment: [String: String]) in SwiftPMPackageDescriber.lockFolder(in: environment).path }

        #expect(folder(["TMPDIR": "/one", "TEMP": "/two", "TMP": "/three"]) == "/one")
        #expect(folder(["TEMP": "/two", "TMP": "/three"]) == "/two")
        #expect(folder(["TMP": "/three"]) == "/three")
        #expect(folder(["TMPDIR": "one", "TEMP": "/two"]) == usual.path)
        #expect(folder([:]) == usual.path)
    }

    @Test("path normalisation drops . and empty segments and applies ..")
    func normalisation() {
        #expect(TargetResolver.normalised(".").isEmpty)
        #expect(TargetResolver.normalised("./Sources//Lib/") == "Sources/Lib")
        #expect(TargetResolver.normalised("Sources/Lib/Sub/../A.swift") == "Sources/Lib/A.swift")
    }
}
