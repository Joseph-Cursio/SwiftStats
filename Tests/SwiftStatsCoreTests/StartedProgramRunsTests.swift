//
//  StartedProgramRunsTests.swift
//  SwiftStatsCoreTests
//
//  Which functions a program the tests started is known to have run (issue
//  182): by the names of their export entries, by their USRs when no test
//  bundle has code for them, and an executable's top-level code by its
//  entry's name or path.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("What started programs ran")
struct StartedProgramRunsTests {
    /// The library file of `library`.
    private static let source = "public func first() -> Int { 1 }\npublic func second() -> Int { 2 }\n"
    /// The names of its functions in a profile, by key.
    private static let names = [
        "Lib::func first() -> Int": "$s3Lib5firstSiyF", "Lib::func second() -> Int": "$s3Lib6secondSiyF"
    ]

    /// `package`'s coverage records by key, from an export of `files` and
    /// `functions`, `@ROOT@` being its real root, when `LibTests` ran
    /// `counts` and the programs it started ran `programs`.
    private static func records(
        of package: CoverageMapperTests.Measured,
        files: String,
        functions: String,
        counts: [String: Int64],
        programs: [String: Int64]
    ) throws -> [String: CoverageRecord] {
        defer { package.package.remove() }
        let mapper = CoverageMapper(
            measured: package.measured,
            targets: package.targets,
            root: package.package.root,
            excluded: [],
            skipPatterns: [],
            index: nil
        )
        var profiles = CoverageMapperTests.profiles(counts)
        profiles.programCounts = Dictionary(uniqueKeysWithValues: programs.map { name, count in
            (name.replacingOccurrences(of: "@ROOT@", with: package.realRoot), count)
        })
        let export = try CoverageMapperTests.export(files: files, functions: functions, root: package.realRoot)
        let records = mapper.report(of: export, profiles: profiles) { _ in [:] }.records
        return Dictionary(uniqueKeysWithValues: records.map { ($0.key, $0) })
    }

    /// The coverage records of a library whose tests ran `counts` and whose
    /// programs ran `programs`, by key.
    private static func library(
        counts: [String: Int64],
        programs: [String: Int64]
    ) throws -> [String: CoverageRecord] {
        let file = #""@ROOT@/Sources/Lib/Lib.swift""#
        let functions = names.sorted { $0.key < $1.key }.enumerated().map { line, function in
            #"{"name":"\#(function.value)","count":\#(counts[function.value] ?? 0),"filenames":[\#(file)],"#
                + #""regions":[[\#(line + 1),28,\#(line + 1),33,\#(counts[function.value] ?? 0),0,0,0]]}"#
        }
        return try records(
            of: CoverageMapperTests.measured(source),
            files: #"{"filename":\#(file),"segments":[]}"#,
            functions: functions.joined(separator: ","),
            counts: counts,
            programs: programs
        )
    }

    /// Two programs with top-level code, `my-tool` and `other`, each with
    /// a function nothing calls.
    private static func twoPrograms() throws -> CoverageMapperTests.Measured {
        let targets = ["my-tool", "other"].map { name in
            DescribedTarget(
                name: name,
                type: "executable",
                moduleType: "SwiftTarget",
                path: "Sources/\(name)",
                sources: ["main.swift"]
            )
        }
        let files = Dictionary(uniqueKeysWithValues: ["my-tool", "other"].map { name in
            ("Sources/\(name)/main.swift", "print(1)\nfunc unused() {}\n")
        })
        return try CoverageMapperTests.measured(TemporaryPackage(files, targets: targets))
    }

    @Test("a function only a started program ran is marked, and its figures and test targets stay the tests' own")
    func marked() throws {
        let records = try Self.library(counts: ["$s3Lib5firstSiyF": 1], programs: ["$s3Lib6secondSiyF": 67])

        let first = try #require(records["Lib::func first() -> Int"])
        let second = try #require(records["Lib::func second() -> Int"])
        #expect(first.testTargets == ["LibTests"] && first.inStartedPrograms == nil)
        #expect(second.inStartedPrograms == .ran)
        #expect(second.testTargets.isEmpty)
        #expect(second.lines == CoverageTally(covered: 0, total: 1))
        #expect(second.regions == CoverageTally(covered: 0, total: 1))
    }

    @Test("one both ran is marked too, one a program entered 0 times isn't, and without a program none is")
    func otherCounts() throws {
        let both = try Self.library(
            counts: ["$s3Lib5firstSiyF": 1],
            programs: ["$s3Lib5firstSiyF": 2, "$s3Lib6secondSiyF": 0]
        )
        let none = try Self.library(counts: ["$s3Lib5firstSiyF": 1], programs: [:])

        #expect(both["Lib::func first() -> Int"]?.inStartedPrograms == .ran)
        #expect(both["Lib::func second() -> Int"]?.inStartedPrograms == nil)
        #expect(none.count == 2 && none.values.allSatisfy { $0.inStartedPrograms == nil })
    }

    @Test(
        "the top-level code of a program no test bundle links is known by its module's entry, or its file's",
        arguments: [
            "my_tool_main", "@ROOT@/Sources/my-tool/main.swift:main", "@ROOT@/Sources/my-tool/main.swift;async_Main"
        ]
    )
    func topLevelCode(entry: String) throws {
        let records = try Self.records(
            of: Self.twoPrograms(),
            files: "",
            functions: "",
            counts: [:],
            programs: [entry: 1, "other_main": 0]
        )

        #expect(records.values.filter { $0.inStartedPrograms == .ran }.map(\.key)
            == ["my-tool::<top-level code> @ Sources/my-tool/main.swift"])
        #expect(records.values.allSatisfy { $0.reason == CoverageMapper.notLinked })
    }

    @Test("an entry named main with no path says nothing of which program ran")
    func plainMain() throws {
        let records = try Self.records(
            of: Self.twoPrograms(),
            files: "",
            functions: "",
            counts: [:],
            programs: ["main": 1, "/elsewhere/main.swift:main": 1]
        )

        #expect(records.count == 4 && records.values.allSatisfy { $0.inStartedPrograms == nil })
    }

    @Test("a USR gives the name in a profile, an initialiser's and a deinitialiser's both of theirs, a C one none")
    func names() {
        let given = { StartedProgramRuns.names(of: SpelledName($0)) }

        #expect(given("s:4Tool3runyyF") == ["$s4Tool3runyyF"])
        #expect(given("s:4Tool3BoxCACycfc") == ["$s4Tool3BoxCACycfc", "$s4Tool3BoxCACycfC"])
        #expect(given("s:4Tool3BoxCfd") == ["$s4Tool3BoxCfd", "$s4Tool3BoxCfD"])
        #expect(given("c:@M@Tool@objc(cs)Box(im)run").isEmpty)
    }

    @Test(
        """
        a function no test bundle has code for is found by the USR the coverage build's index gives it, a shorthand \
        subscript by its getter's
        """,
        arguments: ["Kit::func pad(by: Int)", "Kit::Event::subscript(_: Int) -> Int"]
    )
    func symbols(key: String) throws {
        let links = try LinksFixture()
        defer { links.fixture.remove() }
        let graph = CoverageIndexLinks(
            snapshot: links.snapshot,
            measured: links.fixture.measured,
            targets: links.fixture.targets,
            root: links.fixture.package.root,
            skipPatterns: []
        )
        let name = try #require(graph.symbols[key]?.last.map(StartedProgramRuns.names)?.first)
        var profiles = CoverageMapperTests.profiles([:])
        profiles.programCounts = [name: 3]
        let mapper = CoverageMapper(
            measured: links.fixture.measured,
            targets: links.fixture.targets,
            root: links.fixture.package.root,
            excluded: [],
            skipPatterns: [],
            index: links.snapshot
        )

        let empty = try CoverageMapperTests.export(files: "", functions: "", root: "")
        let records = mapper.report(of: empty, profiles: profiles) { _ in [:] }.records

        #expect(records.filter { $0.inStartedPrograms == .ran }.map(\.key) == [key])
        #expect(records.first { $0.key == key }?.reason == CoverageMapper.notLinked)
    }
}
