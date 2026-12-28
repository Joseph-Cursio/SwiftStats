import Foundation
@testable import SwiftStatsCore
import Testing

/// How the installed SwiftLint names a listed file, by where the package
/// has it.
extension SwiftLintIncludedTests {
    /// How a target's files are laid out, and the list that has them linted.
    struct Layout: CustomTestStringConvertible, Sendable {
        let testDescription: String
        /// Where the file with the force cast is.
        let file: String
        /// A link and what it leads to, both from the package's folder.
        var link: (from: String, to: String)?
        /// The target's folder, and its files in it.
        var target = (path: "Sources/Lib", files: ["Store.swift"])
        let configuration: String
        /// The files the findings are in.
        let found: [String]
    }

    private static let layouts = [
        Layout(
            testDescription: "a target's folder is a link",
            file: "Real/Store.swift",
            link: ("Sources/Lib", "Real"),
            configuration: "included: [Real]",
            found: ["Sources/Lib/Store.swift"]
        ),
        Layout(
            testDescription: "the same, when SwiftLint follows links",
            file: "Real/Store.swift",
            link: ("Sources/Lib", "Real"),
            configuration: "{included: [Sources], excluded: [Other]}",
            found: ["Sources/Lib/Store.swift"]
        ),
        Layout(
            testDescription: "a target's file is a link, when SwiftLint follows links",
            file: "Shared/Store.swift",
            link: ("Sources/Lib/Store.swift", "Shared/Store.swift"),
            configuration: "{included: [Sources], excluded: [Other]}",
            found: ["Sources/Lib/Store.swift"]
        ),
        Layout(
            testDescription: "a file is listed beside its folder",
            file: "Sources/Lib/Store.swift",
            configuration: "included: [Sources, Sources/Lib/Store.swift]",
            found: ["Sources/Lib/Store.swift"]
        ),
        Layout(
            testDescription: "a root target's file isn't listed, and the listed folder is clean",
            file: "Store.swift",
            target: ("", ["Store.swift", "Clean/Clean.swift"]),
            configuration: "included: [Clean]",
            found: []
        )
    ]

    @Test(
        "SwiftLint's names for a target's files are the target's, each file's findings once",
        .enabled(if: SwiftLintRunner.binary != nil, "needs swiftlint"),
        arguments: layouts
    )
    func namesFiles(_ layout: Layout) throws {
        let binary = try #require(SwiftLintRunner.binary)
        let target = DescribedTarget(
            name: "Lib",
            type: "library",
            moduleType: "SwiftTarget",
            path: layout.target.path,
            sources: layout.target.files
        )
        let package = try TemporaryPackage([
            layout.file: Self.source,
            "Clean/Clean.swift": "func clean() {}\n",
            ".swiftlint.yml": "only_rules: [force_cast]\nparent_config: lists.yml\n",
            "lists.yml": layout.configuration
        ], targets: [target])
        defer { package.remove() }
        if let link = layout.link {
            let place = package.root.appendingPathComponent(link.from)
            try FileManager.default.createDirectory(
                at: place.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileManager.default.createSymbolicLink(
                at: place,
                withDestinationURL: package.root.appendingPathComponent(link.to)
            )
        }

        let found = try Self.scan(package, with: binary)

        #expect(found.status.options.contains(SwiftLintAdapter.includedOption), "\(found.status)")
        #expect(found.files == layout.found)
    }
}
