//
//  SyntaxWalkTests.swift
//  SwiftStatsCoreTests
//
//  The one SwiftCodeMetrics walk (M7b, design §1.3, §9.2; step 2b):
//  SwiftCodeMetrics' own module and package analyses, encoded with sorted
//  keys, are the same bytes whatever order the targets and their files
//  come in, whether the file passes run on every core or one after
//  another, and whether the package pass reads slim or full module
//  analyses; each file's record count, from its file pass, places the
//  module pass's records; each module pass is given the scan's platform
//  table, its target's test flag and SwiftLint's ignores_case_statements;
//  SwiftCodeMetrics is given C99 names; and a module pass that reordered
//  its records leaves the module with the file passes' records and a
//  warning.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The syntax walk.
@Suite("Syntax walk")
struct SyntaxWalkTests {
    /// The two fixtures the walk is checked on.
    static let fixtures: [String] = ["AllKinds", "Coupling"]

    /// The fixture named `name`'s walk inputs.
    private static func inputs(_ name: String) throws -> SyntaxWalkHarness.Inputs {
        name == "Coupling" ? try SyntaxWalkHarness.coupling() : try SyntaxWalkHarness.allKinds()
    }

    /// Each module's analysis and the package analysis, each encoded with
    /// sorted keys, with the module's target name.
    private static func encoded(_ syntax: PackageSyntax) throws -> [Data] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let modules = try syntax.modules.map { module in
            Data(module.module.utf8) + (try encoder.encode(module.analysis))
        }
        return modules + [try encoder.encode(syntax.package)]
    }

    @Test("the analyses are the same bytes whatever order the targets and their files come in", arguments: fixtures)
    func orderFree(fixture: String) throws {
        let inputs = try Self.inputs(fixture)
        let expected = try Self.encoded(inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable))
        let reversed = inputs.reordered { $0.reversed() }
        let rotated = inputs.reordered { Array($0.dropFirst()) + $0.prefix(1) }

        #expect(reversed.targets.map(\.name) != inputs.targets.map(\.name))
        #expect(try Self.encoded(reversed.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)) == expected)
        #expect(try Self.encoded(rotated.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)) == expected)
    }

    @Test("the analyses are the same bytes with the file passes run in parallel or one by one", arguments: fixtures)
    func parallelIsSerial(fixture: String) throws {
        let inputs = try Self.inputs(fixture)
        let parallel = try Self.encoded(inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable))
        let serial = try Self.encoded(inputs.walk(.serial, table: SyntaxWalkHarness.fixtureTable))

        #expect(parallel == serial)
    }

    @Test("the package pass over slim module analyses equals the one over the full analyses", arguments: fixtures)
    func slimPackagePass(fixture: String) throws {
        let syntax = try Self.inputs(fixture).walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let full = SwiftCodeMetrics.analyzePackage(syntax.modules.map(\.analysis))

        #expect(syntax.modules.allSatisfy { $0.analysis.functions.isEmpty == false || $0.files.isEmpty })
        #expect(try encoder.encode(syntax.package) == encoder.encode(full))
    }

    @Test(
        "targets in code point order, files in NFC order, each file's records counted from its file pass",
        arguments: fixtures
    )
    func perFileCounts(fixture: String) throws {
        let inputs = try Self.inputs(fixture)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let options = SyntaxWalk.options(ignoresCaseStatements: false)
        let filesByTarget = Dictionary(uniqueKeysWithValues: zip(inputs.targets.map(\.name), inputs.parsedByTarget))

        #expect(syntax.modules.map(\.module) == inputs.targets.map(\.name).sorted { CodePointOrder.precedes($0, $1) })
        #expect(syntax.warnings.isEmpty)
        for module in syntax.modules {
            let parsed = filesByTarget[module.module] ?? []
            #expect(module.files.map(\.path) == parsed.map(\.path).sorted(by: NFC.precedes))
            #expect(module.files.first?.records.lowerBound ?? 0 == 0)
            let adjacent = zip(module.files, module.files.dropFirst())
            #expect(adjacent.allSatisfy { $0.records.upperBound == $1.records.lowerBound })
            #expect(module.files.map(\.records.count).reduce(0, +) == module.analysis.functions.count)
            #expect(module.hasCoupling)
            for file in module.files {
                let tree = try #require(parsed.first { $0.path == file.path }).tree
                let filePass = SwiftCodeMetrics.analyzeFile(
                    SourceFileInput(path: file.path, tree: tree),
                    module: module.c99,
                    options: options
                )
                #expect(file.records.count == filePass.functions.count, "\(file.path)")
                #expect(module.analysis.functions[file.records].map(\.lines) == filePass.functions.map(\.lines))
            }
        }
    }

    @Test("each module pass is given the scan's platform table and its target's test flag", arguments: fixtures)
    func tableAndTestFlag(fixture: String) throws {
        let inputs = try Self.inputs(fixture)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let testTargets = Set(inputs.targets.filter(\.isTest).map(\.name))
        let packageFlags = Dictionary(uniqueKeysWithValues: syntax.package.modules.map { ($0.module, $0.isTest) })

        #expect(testTargets == [fixture == "Coupling" ? "CouplingCoreTests" : "AllKindsTests"])
        #expect(syntax.modules.map(\.module).sorted() == inputs.targets.map(\.name).sorted())
        #expect(syntax.package.version.platformTable == "fixture")
        for module in syntax.modules {
            #expect(module.analysis.version.platformTable == "fixture", "\(module.module)")
            #expect(module.isTest == testTargets.contains(module.module), "\(module.module)")
            #expect(module.analysis.isTest == module.isTest, "\(module.module)")
            #expect(packageFlags[module.c99] == module.isTest, "\(module.module)")
        }
    }

    @Test("SwiftLint's ignores_case_statements reaches every pass, and takes each case's point off")
    func ignoresCaseStatements() throws {
        let inputs = SyntaxWalkHarness.single(SyntaxWalkHarness.switchSource)
        let table = PlatformTableLocator.locate(SyntaxWalkHarness.fixtureTable).table
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        let records = CollectorHarness.collect(SyntaxWalkHarness.switchSource)
        let scores = try [false, true].map { ignores in
            let syntax = SyntaxWalk.run(
                Array(zip(inputs.targets, inputs.parsedByTarget)),
                names: inputs.names,
                options: SyntaxWalk.options(ignoresCaseStatements: ignores),
                table: table,
                fileConcurrency: .parallel
            )
            let module = try #require(syntax.modules.first)
            #expect(module.analysis.options.complexity.swiftLintIgnoresCaseStatements == ignores)
            return try #require(SyntaxRecordJoin.join(records, syntax: syntax, files: files).records.first?.complexity)
        }

        #expect(scores.map(\.swiftLintCompatible) == [4, 0])
        #expect(scores[0].decisionCount == scores[1].decisionCount)
        #expect(scores[0].cognitive == scores[1].cognitive)
    }

    @Test("SwiftCodeMetrics is given C99 names, so an import of a dashed target is a package edge")
    func c99NamesIn() throws {
        let syntax = try SyntaxWalkHarness.coupling().walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let base = try #require(syntax.modules.first { $0.module == "coupling-base" })
        let core = try #require(syntax.modules.first { $0.module == "CouplingCore" })
        let coreCoupling = try #require(syntax.package.modules.first { $0.module == "CouplingCore" })
        let baseCoupling = try #require(syntax.package.modules.first { $0.module == "coupling_base" })

        #expect(base.c99 == "coupling_base")
        #expect(base.analysis.module == "coupling_base")
        #expect(core.analysis.imports.contains { $0.module == "coupling_base" && $0.isExported })
        #expect(coreCoupling.cePackage == 1)
        #expect(baseCoupling.caDirect == 1)
        #expect(syntax.package.modules.map(\.module).contains("coupling-base") == false)
    }

    @Test("a module pass that reordered its records leaves the file passes' records, no coupling and a warning")
    func reorderedRecords() throws {
        let inputs = try SyntaxWalkHarness.coupling()
        let index = try #require(inputs.targets.firstIndex { $0.name == "CouplingCore" })
        let target = inputs.targets[index]
        let options = SyntaxWalk.options(ignoresCaseStatements: false)
        let table = PlatformTableLocator.locate(SyntaxWalkHarness.fixtureTable).table
        let filePasses = inputs.parsedByTarget[index].map { file in
            SwiftCodeMetrics.analyzeFile(
                SourceFileInput(path: file.path, tree: file.tree),
                module: "CouplingCore",
                options: options
            )
        }
        let analysis = SwiftCodeMetrics.analyzeModule(
            name: "CouplingCore",
            isTest: false,
            files: filePasses,
            options: options,
            platformTable: table
        )
        var reordered = analysis
        reordered.functions.reverse()

        let kept = SyntaxWalk.moduleSyntax(
            target: target,
            c99: "CouplingCore",
            filePasses: filePasses,
            analysis: analysis
        )
        let fallen = SyntaxWalk.moduleSyntax(
            target: target,
            c99: "CouplingCore",
            filePasses: filePasses,
            analysis: reordered
        )

        #expect(kept.hasCoupling)
        #expect(kept.analysis == analysis)
        #expect(fallen.hasCoupling == false)
        #expect(fallen.analysis.functions == filePasses.flatMap(\.functions))
        #expect(fallen.analysis.functions.allSatisfy { $0.couplingStatus != .computed })
        #expect(fallen.files == kept.files)
        #expect(fallen.analysis.types == analysis.types)
        #expect(SyntaxWalk.warnings(of: [kept]).isEmpty)
        let message = "SwiftCodeMetrics' module pass reordered the records of CouplingCore; its coupling isn't joined"
        #expect(SyntaxWalk.warnings(of: [kept, fallen, kept]) == [ScanWarning(file: nil, message: message)])
    }

    @Test("the order check needs as many records, each at its file-pass record's place")
    func orderCheck() {
        #expect(SyntaxWalk.keepsOrder(filePasses: [[1, 2], [], [3]], modulePass: [1, 2, 3]))
        #expect(SyntaxWalk.keepsOrder(filePasses: [[Int]](), modulePass: []))
        #expect(SyntaxWalk.keepsOrder(filePasses: [[1, 2], [3]], modulePass: [1, 3, 2]) == false)
        #expect(SyntaxWalk.keepsOrder(filePasses: [[1, 2], [3]], modulePass: [1, 2]) == false)
        #expect(SyntaxWalk.keepsOrder(filePasses: [[1], [2]], modulePass: [1, 2, 3]) == false)
    }
}
