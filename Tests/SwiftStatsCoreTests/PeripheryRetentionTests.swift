//
//  PeripheryRetentionTests.swift
//  SwiftStatsCoreTests
//
//  More of the `periphery` collector's runs (M7, design §5.2 as built,
//  reviews C14 and C15), on a copy of the Index fixture scanned against its
//  recorded build and dump with a fake outskirts, as `PeripheryAdapterTests`
//  scans it: a package target a library-product target re-exports is
//  retained, with the index and without it; so are the modules of a local
//  package on disk, which aren't stored among the library modules; results
//  that call most of the package unused are doubted; and a run stopped by
//  a signal fails the collector, keeping nothing. Serialized, each scan on a thread
//  of its own, as the index collector's tests are.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Re-exported targets and local packages' modules retained, doubted
/// results, and a run stopped by a signal.
@Suite("Periphery collector: retention and signals", .serialized)
struct PeripheryRetentionTests {
    /// The periphery collector's tests, whose helpers these use.
    private typealias Shared = PeripheryAdapterTests

    /// A recorded store whose dependency's units have their main files in
    /// `folder` instead of where the recording has them.
    private struct MovedDependency: IndexStoreSource {
        /// The recording.
        let recorded: any IndexStoreSource
        /// The dependency's folder.
        let folder: String

        /// The recording's.
        func unitNames() throws -> [String] {
            try recorded.unitNames()
        }

        /// The recording's, moved when it is the dependency's.
        func unit(named name: String) throws -> IndexUnitFact {
            let unit = try recorded.unit(named: name)
            guard unit.module == "IndexDepKit", let file = unit.mainFile.split(separator: "/").last else {
                return unit
            }
            return IndexUnitFact(
                name: unit.name,
                module: unit.module,
                mainFile: folder + "/" + file,
                target: unit.target,
                isSystem: unit.isSystem,
                modified: unit.modified,
                records: unit.records,
                moduleDependencies: unit.moduleDependencies
            )
        }

        /// The recording's.
        func record(named name: String) throws -> IndexRecordFact {
            try recorded.record(named: name)
        }
    }

    @Test("""
        a package target a library-product target re-exports with @_exported import is retained too, by C99 name, \
        and stored among the library modules; with the index disabled the collector finds it the same way
        """)
    func reexportedModules() async throws {
        var scan = try IndexFixtureScan()
        scan.prepare = { fixture in
            // Appended, so the recorded index's positions still hold.
            let file = fixture.package.root.appendingPathComponent("Sources/IndexCore/Dependency.swift")
            let text = try String(contentsOf: file, encoding: .utf8)
            try (text + "\n@_exported import index_support\n").write(to: file, atomically: true, encoding: .utf8)
        }
        let retained = ["IndexCore", "index_kit", "index_support"]
        let targets = ["IndexCore", "index-kit", "index-support"]
        try await Shared.scanning(try FakePeriphery.recorded(), with: scan) { fixture, outcome, fake in
            let build = fixture.paths.build
            #expect(fake.arguments(of: .production) == Shared.arguments(.production, build: build, retained: retained))
            #expect(outcome.statuses["periphery"]?.options == Shared.options(
                retained: retained,
                targets: targets.joined(separator: ", ")
            ))
            #expect(outcome.report.index?.libraryModules == targets)
        }

        scan.extra = "  index:\n    enabled: false\n"
        try await Shared.scanning(try FakePeriphery.recorded(), with: scan) { fixture, outcome, fake in
            #expect(outcome.statuses["index"]?.reason == "disabled by collectors.index.enabled")
            let build = fixture.paths.build
            #expect(fake.arguments(of: .roots) == Shared.arguments(.roots, build: build, retained: retained))
            let option = PeripheryCommand.retainOption(targets: targets, dependencies: [])
            #expect(outcome.statuses["periphery"]?.options.contains(option) == true)
        }
    }

    @Test("""
        a module of a local package whose files exist is retained too, by C99 name, with the index and without it; \
        the option names it apart, and it isn't stored among the library modules
        """)
    func localPackages() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("IndexDep-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["DepKit.swift", "Payload.swift"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        let path = IndexStoreReader.realPath(folder.path)
        var scan = try IndexFixtureScan()
        scan.source = { MovedDependency(recorded: $0, folder: path) }
        let retained = ["IndexCore", "IndexDepKit", "index_kit"]
        let option = PeripheryCommand.retainOption(targets: ["IndexCore", "index-kit"], dependencies: ["IndexDepKit"])
        for extra in ["", "  index:\n    enabled: false\n"] {
            scan.extra = extra
            try await Shared.scanning(try FakePeriphery.recorded(), with: scan) { fixture, outcome, fake in
                let build = fixture.paths.build
                for run in PeripheryCommand.Run.ordered {
                    #expect(fake.arguments(of: run) == Shared.arguments(run, build: build, retained: retained))
                }
                #expect(outcome.statuses["periphery"]?.options.contains(option) == true)
                if extra.isEmpty {
                    #expect(outcome.report.index?.libraryModules == ["IndexCore", "index-kit"])
                }
            }
        }
    }

    @Test("""
        results whose roots run calls more than half of the production functions unused are kept, with a note in the \
        collector's reason and a warning, and the report of an earlier scan, which has neither, says so; the \
        production run, which finds what only tests use too, adds none
        """)
    func doubtedResults() async throws {
        var scenario = try FakePeriphery.recorded()
        let golden = try String(
            contentsOf: IndexFixture.fixtures.appendingPathComponent("IndexUSRs.golden.txt"),
            encoding: .utf8
        )
        // Each line is a record's key and its USRs, tabs between.
        let entries = golden.split(separator: "\n").compactMap { line -> String? in
            let usr = line.split(separator: "\t")[1]
            return usr == "-" ? nil : """
                {"accessibility": "internal", "attributes": [], "hints": ["unused"], "ids": ["\(usr)"],
                 "kind": "function.free", "location": "@ROOT@/Sources/IndexCore/Types.swift:1:1", "modifiers": [],
                 "modules": ["IndexCore"], "name": "unused"}
                """
        }
        scenario.outputs[.roots] = "[" + entries.joined(separator: ",") + "]"
        try await Shared.scanning(scenario, with: try IndexFixtureScan()) { _, outcome, _ in
            let report = try #require(outcome.report.deadCode)
            let production = Set(outcome.report.records.filter { $0.role == .production }.map(\.key))
            let unused = Set(report.records.filter { $0.run == .roots }.map(\.key)).intersection(production)
            #expect(unused.count * 2 > production.count)
            let note = "\(unused.count) of \(production.count) production functions read as unused, so the dead-code "
                + "results are probably wrong: something that isn't scanned may use them"
            #expect(outcome.statuses["periphery"]?.state == .ran)
            #expect(outcome.statuses["periphery"]?.reason == note)
            #expect(outcome.report.warnings.contains(ScanWarning(file: nil, message: "periphery: " + note)))

            // The status says it. An earlier scan's doesn't, so the report does.
            let earlier = CollectorStatus(name: "periphery", state: .ran, version: "3.28.0", reason: nil, options: [])
            let lines = MarkdownDeadCode.render(outcome.report.with(deadCode: report, status: earlier), runs: [])
            #expect(Array(lines.prefix(4)) == ["Status: ran.", "", "**Probably wrong:** \(note).", ""])
            #expect(MarkdownDeadCode.render(outcome.report, runs: []).contains { $0.contains("Probably") } == false)

            // Nor when the status says it with other counts, as one from
            // when generated files were counted does.
            let counted = CollectorStatus(
                name: "periphery",
                state: .ran,
                version: "3.28.0",
                reason: "80 of 100 production functions read as unused, so \(DeadCodeReport.doubtClaim): something",
                options: []
            )
            let once = MarkdownDeadCode.render(outcome.report.with(deadCode: report, status: counted), runs: [])
            #expect(once.contains { $0.contains("Probably") } == false)
        }

        scenario.outputs[.production] = scenario.outputs[.roots]
        scenario.outputs[.roots] = "[]"
        try await Shared.scanning(scenario, with: try IndexFixtureScan()) { _, outcome, _ in
            #expect(outcome.statuses["periphery"]?.state == .ran)
            #expect(outcome.statuses["periphery"]?.reason == nil)
        }
    }

    @Test("""
        a production run stopped by a signal after writing its output fails the collector, saying which signal \
        with its standard error, and keeps no dead-code results from either run
        """)
    func signalledRun() async throws {
        var killed = try FakePeriphery.recorded()
        killed.errors[.production] = FakePeriphery.xcodeWarning + "\nfatal error: out of memory\n"
        killed.signals[.production] = SIGTERM
        try await Shared.scanning(killed, with: try IndexFixtureScan()) { _, outcome, fake in
            let periphery = try #require(outcome.statuses["periphery"])
            #expect(periphery.state == .failed)
            #expect(periphery.reason
                == "outskirts scan (production) was stopped by signal 15: `fatal error: out of memory`")
            #expect(fake.calls == ["version", "roots", "production"])
            #expect(outcome.report.deadCode == nil)
            #expect(outcome.statuses["index"]?.state == .ran)
        }
    }
}
