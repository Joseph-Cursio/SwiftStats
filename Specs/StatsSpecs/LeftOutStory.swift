import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package that depends on others by a path, in the folders
/// the scenario names. SwiftPM itself reads the manifests, since which
/// packages it says each depends on is the point.
struct LeftOutStory {
    /// A package a scenario writes.
    struct Package {
        /// Its folder, from the scenario's own.
        let folder: String
        /// The packages it depends on, by path from its folder.
        let dependencies: [String]
        /// How many lines its one source file has.
        let lines: Int

        /// Its folder's name, which is its own.
        var name: String {
            LeftOutStory.name(of: folder)
        }

        /// Its manifest, with a library of its name.
        var manifest: String {
            let paths = dependencies.map { ".package(path: \"\($0)\")" }.joined(separator: ", ")
            let products = dependencies.map(LeftOutStory.name(of:)).map { name in
                ".product(name: \"\(name)\", package: \"\(name)\")"
            }
            return """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(
                    name: "\(name)",
                    products: [.library(name: "\(name)", targets: ["\(name)"])],
                    dependencies: [\(paths)],
                    targets: [.target(name: "\(name)", dependencies: [\(products.joined(separator: ", "))])]
                )

                """
        }
    }

    /// What the two commands printed.
    struct Printed {
        /// The lines of `scan` about local packages it left out.
        let notes: [String]
        /// The report's lines before its first section.
        let top: [String]

        /// The cells of the table below the report's note, by column.
        var table: [[String: String]] {
            let rows = top.drop { $0.hasPrefix("**Not in this report:**") == false }
                .filter { $0.hasPrefix("|") }
                .map { row in row.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } }
            guard let header = rows.first else {
                return []
            }
            // The line below the header only draws the table.
            return rows.dropFirst().dropFirst().map { Dictionary(zip(header, $0)) { first, _ in first } }
        }

        /// Reads what `scan` wrote to standard error and the Markdown
        /// `report` wrote.
        init(scan: String, report: String) {
            notes = scan.split(separator: "\n").map(String.init).filter { $0.contains("Not scanned") }
            let lines = report.split(separator: "\n").map(String.init)
            top = Array(lines.prefix { $0.hasPrefix("## ") == false })
        }
    }

    /// The scenario's folder.
    private let folder: URL

    /// A story whose packages are `packages`.
    init(_ packages: [Package]) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        for package in packages {
            let own = folder.appendingPathComponent(package.folder)
            let sources = own.appendingPathComponent("Sources/\(package.name)")
            try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
            try Data(package.manifest.utf8).write(to: own.appendingPathComponent("Package.swift"))
            try Data(String(repeating: "// A line.\n", count: package.lines).utf8)
                .write(to: sources.appendingPathComponent("\(package.name).swift"))
        }
    }

    /// The last part of the path `folder`.
    private static func name(of folder: String) -> String {
        folder.split(separator: "/").last.map(String.init) ?? folder
    }

    /// What `swiftstats scan` and then `swiftstats report` print about the
    /// package in the folder `package`, under the configuration
    /// `configuration`, if there is one. Neither finds any tool but Swift
    /// and git.
    func scan(_ package: String, configuration: String?) throws -> Printed {
        let root = folder.appendingPathComponent(package)
        if let configuration {
            try Data(configuration.utf8).write(to: root.appendingPathComponent(SwiftStatsConfiguration.fileName))
        }
        let scan = try run("scan", in: root).errorText
        let report = try run("report", in: root).output
        return Printed(scan: scan, report: ProcessRunner.text(of: report))
    }

    /// What `swiftstats` with `command` printed in the folder `root`.
    private func run(_ command: String, in root: URL) throws -> ProcessOutput {
        try ProcessRunner.run(
            executable: KilledScanStory.swiftstats().path,
            arguments: [command],
            in: root,
            accepting: [0],
            // As in `KilledScanStory`, a profile isn't left among the tests'.
            environment: [
                "PATH": "/usr/bin:/bin",
                "LLVM_PROFILE_FILE": folder.appendingPathComponent("%p.profraw").path
            ]
        )
    }

    /// Removes the packages.
    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}
