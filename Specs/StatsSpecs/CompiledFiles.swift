import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's Swift files in a temporary folder, and the index the Swift
/// compiler writes as it compiles them. Xcode's selected compiler is used,
/// with no package manager, so a scenario takes about a second.
struct CompiledFiles {
    /// The folder's real path, which holds the files at their paths.
    let root: URL
    /// The package the files make.
    private let package: DescribedPackage

    /// Where the modules and the index store go.
    private var build: URL {
        root.appendingPathComponent(".build")
    }

    /// The index store.
    private var store: URL {
        build.appendingPathComponent(BuildSession.storeDirectory)
    }

    /// `files`, the sources of `package`, written to a new folder.
    init(package: DescribedPackage, files: [StatsWorld.SwiftFile]) throws {
        self.package = package
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = URL(fileURLWithPath: IndexStoreReader.realPath(folder.path))
        for file in files {
            let url = root.appendingPathComponent(file.path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(file.source.utf8).write(to: url)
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

    /// Compiles every module, in the package's order, with `options`; the
    /// toolchain's `usr`.
    private func compile(_ options: [String] = []) throws -> URL {
        let compiler = URL(fileURLWithPath: try Self.xcrun(["-f", "swiftc"], in: root))
        let usr = compiler.deletingLastPathComponent().deletingLastPathComponent()
        let platform = try Self.xcrun(["--show-sdk-platform-path"], in: root)
        let modules = build.appendingPathComponent("modules")
        try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
        for target in package.targets {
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
                ] + options + target.sources.map { root.appendingPathComponent($0).path },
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
        let run = IndexAdapter.run(products: products, scan: scan, opening: IndexStoreReader.open)
        guard let report = run.report else {
            throw StepFailure("The index doesn't read: \(run.timed.result.status.reason ?? "no reason given")")
        }
        return report
    }

    /// Removes the folder.
    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
