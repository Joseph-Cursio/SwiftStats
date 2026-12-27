import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's Swift files in a temporary folder, and the index the Swift
/// compiler writes as it compiles them. Xcode's selected compiler is used,
/// with no package manager, so a scenario takes about a second.
struct CompiledFiles {
    /// The package's folder, by its real path, which the files' paths are
    /// from. It is in the temporary folder, so that a file of a package
    /// around it, `../Sources/Kit/Kit.swift`, is in that too.
    let root: URL
    /// The package the files make.
    private let package: DescribedPackage
    /// The modules of the local packages it depends on, compiled first.
    private let dependencies: [DescribedTarget]

    /// Where the modules and the index store go.
    private var build: URL {
        root.appendingPathComponent(".build")
    }

    /// The index store.
    private var store: URL {
        build.appendingPathComponent(BuildSession.storeDirectory)
    }

    /// `files`, the sources of `package` and of `dependencies`, written to
    /// a new folder.
    init(
        package: DescribedPackage,
        files: [StatsWorld.SwiftFile],
        dependencies: [DescribedTarget]
    ) throws {
        self.package = package
        self.dependencies = dependencies
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
            .appendingPathComponent("package")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = URL(fileURLWithPath: IndexStoreReader.realPath(folder.path))
        for file in files {
            let url = root.appendingPathComponent(file.path).standardizedFileURL
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if let link = file.link {
                let destination = root.appendingPathComponent(link).standardizedFileURL
                try FileManager.default.createSymbolicLink(at: url, withDestinationURL: destination)
            } else {
                try Data(file.source.utf8).write(to: url)
            }
        }
    }

    /// What `xcrun` prints for `arguments`, without its last line break.
    private static func xcrun(_ arguments: [String], in directory: URL) throws -> String {
        do {
            let output = try ProcessRunner.run(executable: "/usr/bin/xcrun", arguments: arguments, in: directory)
            return (String(bytes: output, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            throw StepFailure("The files don't compile, or there is no Xcode to compile them with: \(error)")
        }
    }

    /// Writes the build's list of the packages it compiles: this one, and
    /// those in `folders`, by path from its folder.
    func list(packagesIn folders: [String]) throws {
        let packages: [[String: Any]] = ([""] + folders).map { folder in
            let path = root.appendingPathComponent(folder).standardizedFileURL.path
            let project = ["guid": "PACKAGE:" + path, "projectName": path, "projectDirectory": path]
            return ["type": "project", "contents": project]
        }
        try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: packages)
            .write(to: build.appendingPathComponent(NestedPackages.projectsName))
    }

    /// Compiles every module, in the package's order, with `options`; the
    /// toolchain's `usr`.
    private func compile(_ options: [String] = []) throws -> URL {
        let compiler = URL(fileURLWithPath: try Self.xcrun(["-f", "swiftc"], in: root))
        let usr = compiler.deletingLastPathComponent().deletingLastPathComponent()
        let platform = try Self.xcrun(["--show-sdk-platform-path"], in: root)
        let modules = build.appendingPathComponent("modules")
        try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
        for target in dependencies + package.targets {
            // Each module's objects go to a folder of its own, since two
            // modules' files can share a name.
            let objects = build.appendingPathComponent(target.name)
            try FileManager.default.createDirectory(at: objects, withIntermediateDirectories: true)
            _ = try Self.xcrun(
                [
                    "swiftc", "-c", "-parse-as-library", "-module-name", target.name,
                    "-emit-module", "-emit-module-path", modules.path + "/\(target.name).swiftmodule",
                    "-I", modules.path, "-index-store-path", store.path,
                    "-F", platform + "/Developer/Library/Frameworks", "-I", platform + "/Developer/usr/lib",
                    "-plugin-path", usr.path + "/lib/swift/host/plugins/testing"
                ] + options + target.sources.map { root.appendingPathComponent($0).standardizedFileURL.path },
                in: objects
            )
        }
        return usr
    }

    /// Compiles the files, and reads the index as `scan --coverage` does.
    func index() throws -> IndexSnapshot {
        let usr = try compile()
        let filter = try UnitFilter(root: root.path, scratch: build.path, package: package)
        let library = usr.appendingPathComponent("lib/libIndexStore.dylib")
        return try IndexWalk.walk(try IndexStoreReader.open(store: store, library: library), filter: filter)
    }

    /// Compiles the files, which `measured` and `targets` are measured from,
    /// and gives what the `index` collector of `scan --index` does.
    func indexReport(of measured: ScanMeasurements, targets: [TargetSummary]) throws -> IndexReport {
        let run = try indexRun(of: measured, targets: targets)
        guard let report = run.report else {
            throw StepFailure("The index doesn't read: \(run.timed.result.status.reason ?? "no reason given")")
        }
        return report
    }

    /// The same, as the collector's whole run.
    func indexRun(of measured: ScanMeasurements, targets: [TargetSummary]) throws -> IndexAdapter.Run {
        let usr = try compile(["-index-include-locals"])
        let toolchain = try SwiftToolchain(
            swift: usr.appendingPathComponent("bin/swift"),
            runtimeResources: usr.appendingPathComponent("lib/swift"),
            command: CoverageCommand(root: root, build: build, toolchain: nil, lock: nil)
        )
        let products = BuildSession.Products(
            toolchain: toolchain,
            scratch: build,
            package: package,
            modules: Dictionary(uniqueKeysWithValues: package.targets.map { ($0.c99name, $0.name) }),
            changedFiles: [],
            hashes: [:],
            notes: [],
            storeFailure: nil
        )
        let scan = IndexAdapter.Scan(
            root: root,
            records: measured.records.sorted(by: PackageScanner.recordOrder),
            types: measured.types,
            files: measured.files,
            targets: targets,
            topLevelLines: measured.topLevelLines,
            fileScopedTypes: measured.fileScopedTypes,
            warnings: measured.warnings,
            parsed: PackageScanner.parsedByPath(measured.parsed),
            macroArguments: measured.macroArguments
        )
        return IndexAdapter.run(products: products, scan: scan, opening: IndexStoreReader.open)
    }

    /// Removes the temporary folder.
    func remove() {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }
}
