//
//  SyntaxWalkHarness.swift
//  SwiftStatsCoreTests
//
//  The inputs of the syntax walk (M7b, design §1.3, step 2b) for the
//  AllKinds and Coupling fixtures, read in place, and for one source text:
//  each target's files parsed as a scan parses them, and the package's
//  module names. The Coupling fixture is described by its recorded
//  `describe.json`, which gives `coupling-base` the C99 name
//  `coupling_base`; AllKinds by its targets as its manifest declares them,
//  with the files on disk. Nothing runs SwiftPM.
//

import Foundation
import SwiftParser
@testable import SwiftStatsCore

/// Walk inputs for tests.
enum SyntaxWalkHarness {
    /// A package's walk inputs.
    struct Inputs {
        /// The package root.
        let root: URL
        /// The scanned targets, as `TargetResolver` orders them.
        let targets: [TargetSummary]
        /// Each target's parsed files, at the target's place.
        let parsedByTarget: [[ParsedFile]]
        /// The package's module names.
        let names: ModuleNames

        /// The targets with their parsed files reordered as `reorder` says,
        /// target by target and within each target.
        func reordered(_ reorder: ([Int]) -> [Int]) -> Self {
            let order = reorder(Array(targets.indices))
            return Self(
                root: root,
                targets: order.map { targets[$0] },
                parsedByTarget: order.map { index in
                    let files = parsedByTarget[index]
                    return reorder(Array(files.indices)).map { files[$0] }
                },
                names: names
            )
        }

        /// SwiftStats' measurements of the package, as a scan measures it
        /// with `table`.
        func measured(table: PlatformTableSource) -> ScanMeasurements {
            PackageScanner.measure(
                targets,
                root: root,
                configuration: SwiftStatsConfiguration(),
                moduleNames: names,
                platformTable: table
            )
        }

        /// The walk over the package, its file passes run as `concurrency`
        /// says, with `table`.
        func walk(_ concurrency: SyntaxWalk.FileConcurrency, table: PlatformTableSource) -> PackageSyntax {
            SyntaxWalk.run(
                Array(zip(targets, parsedByTarget)),
                names: names,
                options: SyntaxWalk.options(ignoresCaseStatements: false),
                table: PlatformTableLocator.locate(table).table,
                fileConcurrency: concurrency
            )
        }
    }

    /// `Tests/Fixtures`.
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    /// The Coupling fixture's trimmed platform table.
    static let fixtureTable = PlatformTableSource.file(
        fixtures.appendingPathComponent("Coupling/PlatformTable.json")
    )

    /// A function whose switch has three cases and a default, each of
    /// which scores a point toward SwiftLint's cyclomatic complexity unless
    /// `ignores_case_statements` is set.
    static let switchSource = """
    func pick(_ value: Int) -> Int {
        switch value {
        case 0: return 1
        case 1: return 2
        case 2: return 3
        default: return 0
        }
    }

    """

    /// The Coupling fixture, described by its recorded description.
    static func coupling() throws -> Inputs {
        let package = try JSONDecoder().decode(
            DescribedPackage.self,
            from: try RecordedFixture.coupling.data("describe.json")
        )
        return try inputs(package, root: RecordedFixture.coupling.directory)
    }

    /// The AllKinds fixture, its targets as its manifest declares them.
    static func allKinds() throws -> Inputs {
        let root = fixtures.appendingPathComponent("AllKinds")
        let describer = TreeDescriber(name: "AllKinds", targets: [
            DescribedTarget(name: "AllKinds", type: "library", moduleType: "", path: "Sources/AllKinds", sources: []),
            DescribedTarget(name: "Tool", type: "executable", moduleType: "", path: "Sources/Tool", sources: []),
            DescribedTarget(
                name: "AllKindsTests",
                type: "test",
                moduleType: "",
                path: "Tests/AllKindsTests",
                sources: []
            )
        ])
        return try inputs(describer.describePackage(at: root), root: root)
    }

    /// `source` as the one file of a library target `Lib`.
    static func single(_ source: String) -> Inputs {
        let path = "Sources/Lib/File.swift"
        let file = ParsedFile(
            path: path,
            source: source,
            tree: Parser.parse(source: source),
            hasByteOrderMark: false,
            sha256: ContentHash.sha256(Data(source.utf8))
        )
        let target = TargetSummary(name: "Lib", type: "library", isTest: false, path: "Sources/Lib", files: [path])
        let described = DescribedTarget(name: "Lib", type: "library", moduleType: "", path: "Sources/Lib", sources: [])
        return Inputs(
            root: URL(fileURLWithPath: "/nonexistent"),
            targets: [target],
            parsedByTarget: [[file]],
            names: ModuleNames(targets: [described])
        )
    }

    /// `package`'s walk inputs, its files read under `root`.
    private static func inputs(_ package: DescribedPackage, root: URL) throws -> Inputs {
        let targets = TargetResolver.resolve(package)
        let parsedByTarget = try targets.map { target in
            try target.files.map { path in
                let data = try Data(contentsOf: root.appendingPathComponent(path))
                guard let parsed = SourceDecoding.parsedFile(data, path: path) else {
                    throw CocoaError(.fileReadInapplicableStringEncoding)
                }
                return parsed
            }
        }
        return Inputs(
            root: root,
            targets: targets,
            parsedByTarget: parsedByTarget,
            names: ModuleNames(targets: package.targets)
        )
    }
}
