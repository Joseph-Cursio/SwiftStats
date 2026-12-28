//
//  DifferentialExportTests+CrossCheck.swift
//  SwiftStatsCoreTests
//
//  The exporter's mode `crosscheck`; its format is in
//  `DifferentialExportTests`' header. Each case is drawn cross-check facts,
//  written by `ReportWriter` into a scan report, whose `crossCheck` is then
//  the product's of the facts it reads back, as a scan's is
//  (`ScanReport.with(index:status:)`).
//
//  Which facts, at scale 1, by the generator that draws them:
//  - 1,300 of `CrossCheckFactsGen`: 700 of `drawn`, whose two sides are
//    always compared; 350 of `withRun`, the only one with an index that
//    didn't run or holds nothing; and 250 of `withReading`, the only one with
//    `parentKey` chains cut short or closed into a loop.
//  - 700 of `CrossCheckWorldGen`, 175 of each family group.
//  - 300 of `FixtureSubset`: the Coupling fixture's facts, from one scan,
//    with some types left out on both sides.
//
//  The product and the checker each read from the records' USRs which local
//  types of one name are told apart (design §3.5). `withReading`, the worlds
//  and the fixture have such types, and the first two also have ones that
//  aren't told apart. `drawn` and `withRun` have no function whose USR a local
//  type's begins with, so theirs go by M7's three parts alone.
//
//  That is 300 more than the other modes' 2,000. About 200 of `withRun`'s and
//  `withReading`'s cases give a reason that the sides aren't compared and no
//  item, and the checker drops about 15 more, one in 24 of `withRun`'s, since
//  it takes a report with no `index` run for a broken one. So about 2,085 are
//  left with both sides compared, with a standard deviation of 11: under
//  2,000 is seven of those away.
//
//  No case has a module pair with two `conditions`, so nothing here compares
//  the order they are listed in.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension DifferentialExportTests {
    /// One generator of facts, and how many cases it draws.
    struct FactsSource {
        /// The generator's name, as a case gives it.
        let generator: String
        /// The cases it draws at scale 1.
        let cases: Int
        /// Draws one case's facts, and the USRs of its function records.
        let draw: (inout Xoshiro) throws -> (facts: CrossCheckFacts, usrs: [IndexRecordUSR])
    }

    /// The cases `CrossCheckFactsGen.drawn` draws.
    private static let drawnCases = 700
    /// The cases `CrossCheckFactsGen.withRun` draws.
    private static let runCases = 350
    /// The cases `CrossCheckFactsGen.withReading` draws.
    private static let readingCases = 250
    /// The cases each family group of `CrossCheckWorldGen` draws.
    private static let worldCases = 175
    /// The cases `FixtureSubset` draws.
    private static let subsetCases = 300

    /// `CrossCheckFactsGen`'s and `CrossCheckWorldGen`'s generators.
    private static var generated: [FactsSource] {
        let limit = DifferentialExport.attempts
        return [
            FactsSource(generator: "CrossCheckFactsGen.drawn", cases: drawnCases) { random in
                (try CrossCheckFactsGen.drawn.run(using: &random, limit: limit).facts, [])
            },
            FactsSource(generator: "CrossCheckFactsGen.withRun", cases: runCases) { random in
                (try CrossCheckFactsGen.withRun.run(using: &random, limit: limit).facts, [])
            },
            FactsSource(generator: "CrossCheckFactsGen.withReading", cases: readingCases) { random in
                let drawn = try CrossCheckFactsGen.withReading.run(using: &random, limit: limit)
                return (drawn.facts, drawn.functions.usrs)
            },
            FactsSource(generator: "CrossCheckWorldGen.moduleCases", cases: worldCases) { random in
                parts(try CrossCheckWorldGen.moduleCases.run(using: &random, limit: limit).planting.world)
            },
            FactsSource(generator: "CrossCheckWorldGen.edgeCases", cases: worldCases) { random in
                parts(try CrossCheckWorldGen.edgeCases.run(using: &random, limit: limit).planting.world)
            },
            FactsSource(generator: "CrossCheckWorldGen.cycleCases", cases: worldCases) { random in
                parts(try CrossCheckWorldGen.cycleCases.run(using: &random, limit: limit).planting.world)
            },
            FactsSource(generator: "CrossCheckWorldGen.localCases", cases: worldCases) { random in
                parts(try CrossCheckWorldGen.localCases.run(using: &random, limit: limit).planting.world)
            }
        ]
    }

    /// The facts and the USRs of `world`.
    private static func parts(_ world: CrossCheckWorld) -> (facts: CrossCheckFacts, usrs: [IndexRecordUSR]) {
        (world.facts, world.functionUSRs)
    }

    /// Subsets of the facts of `report`, the Coupling fixture's, with the USRs
    /// its scan stored for every function. A subset's syntax
    /// cycles come in a `Set`'s order, so they are sorted here, by their first
    /// members: a seed then gives the same report in every process.
    private static func subsets(of report: ScanReport) -> FactsSource {
        let fixture = CrossCheckFacts(report: report)
        let keys = CrossCheckPBT.keys(fixture)
        return FactsSource(generator: "FixtureSubset.drawn", cases: subsetCases) { random in
            let subset = try FixtureSubset.drawn.run(using: &random, limit: DifferentialExport.attempts)
            var facts = CrossCheckPBT.subset(fixture, dropping: subset.dropped(from: keys))
            facts.syntaxCycles.sort { SyntaxCouplingPBT.identityPrecedes($0[0], $1[0]) }
            return (facts, report.index?.records ?? [])
        }
    }

    /// The report holding `facts` and the function records' `usrs`, with the
    /// product's cross-check of what it reads there.
    private static func checkedReport(of facts: CrossCheckFacts, usrs: [IndexRecordUSR]) throws -> ScanReport {
        var report = try ReportWriter.report(of: facts, usrs: usrs)
        let block = CrossCheck.make(CrossCheckFacts(report: report))
        report.syntaxCoupling = report.syntaxCoupling?.with(crossCheck: block)
        return report
    }

    @Test("facts are written as scan reports holding the product's cross-check of them")
    func crossCheck() async throws {
        let sources = Self.generated + [Self.subsets(of: try await CrossCheckPBT.fixtureReport())]
        let folder = try DifferentialExport.prepare(Self.crossCheckMode)
        let cases = folder.appendingPathComponent(Self.caseFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: cases, withIntermediateDirectories: true)
        let seed = try DifferentialExport.seed(fallback: Self.crossCheckSeed)
        let count = sources.reduce(0) { $0 + PBTBudget.runs($1.cases) }
        var random = seed
        var index: [String] = []
        for source in sources {
            for _ in 0..<PBTBudget.runs(source.cases) {
                let identifier = DifferentialExport.identifier(index.count + 1, of: count)
                let caseSeed = random.currentSeed
                let (facts, usrs) = try source.draw(&random)
                let report = try Self.checkedReport(of: facts, usrs: usrs)
                let path = Self.caseFolder + "/" + identifier + ".json"
                try ScanReportEncoder.encode(report).write(to: folder.appendingPathComponent(path))
                index.append(try DifferentialExport.line([
                    "id": identifier,
                    "seed": caseSeed,
                    "generator": source.generator,
                    "report": path
                ]))
            }
        }
        try DifferentialExport.writeCases(index, in: folder)
        try DifferentialExport.writeManifest(
            mode: Self.crossCheckMode,
            seed: seed,
            cases: count,
            generator: "each case's own",
            in: folder
        )
    }
}
