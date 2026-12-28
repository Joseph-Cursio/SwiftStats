//
//  ReportWriter+Shell.swift
//  SwiftStatsCoreTests
//
//  Parts of the report that hold no cross-check fact, filled in: the
//  versions, no law check, Sitrep's counts of no file, and roll-ups of
//  nothing but their coupling.
//

@testable import SwiftStatsCore

extension ReportWriter {
    /// The versions behind the figures. The coupling definition is set, as
    /// in every report that has a `syntaxCoupling` block.
    static let metrics = MetricsInfo(
        library: "fixture",
        complexityDefinition: "complexity-1",
        swiftLintReference: "fixture",
        swiftLintIgnoresCaseStatements: false,
        couplingDefinition: "coupling-4",
        platformTable: "missing",
        swiftSyntax: "fixture"
    )
    /// The law checks: none.
    static let laws = LawReport(
        checks: [],
        unresolvedCalls: 0,
        ambiguousNames: [],
        testOnlyConformances: 0,
        kitDependency: false
    )
    /// Sitrep's counts of no file.
    static let sitrep = SitrepReport(
        scanStats: SitrepScanStats(
            scannedFiles: 0,
            totalLinesOfCode: 0,
            totalStrippedLinesOfCode: 0,
            longestFile: nil,
            longestType: nil,
            uiKitLinesOfCode: 0,
            swiftUILinesOfCode: 0
        ),
        objects: SitrepObjects(structs: 0, classes: 0, enums: 0, protocols: 0, extensions: 0),
        imports: [],
        inheritances: []
    )

    /// The roll-up of `name` over nothing, with `coupling`.
    static func rollup(_ scope: RollupScope, _ name: String, coupling: CouplingRollup?) -> Rollup {
        let nothing = Distribution([])
        var rollup = Rollup(
            scope: scope,
            name: name,
            files: 0,
            functions: [:],
            documentedFunctions: 0,
            asyncFunctions: 0,
            types: [:],
            functionLength: nothing,
            parameterCount: nothing,
            maxNesting: nothing,
            cognitive: nothing,
            decisionCount: nothing,
            swiftLintCompatible: nothing,
            typeBodyLength: nothing,
            typeMemberCount: nothing,
            fileLength: nothing,
            findings: [:],
            findingKinds: [:],
            api: APISurface([], overExposed: nil),
            tests: TestSummary(
                tests: [:],
                generatedTests: 0,
                helpers: 0,
                parameterizedCases: 0,
                parameterizedUnknownCases: 0,
                assertionsPerTest: nothing,
                xctestWithoutAssertions: 0,
                swiftTestingWithoutAssertions: nil,
                lineRatio: LineRatio(
                    testLines: 0,
                    testLinesByKind: [:],
                    productionLines: 0,
                    deadCodeExcluded: false,
                    deadLines: nil
                )
            ),
            effects: nil,
            laws: nil,
            properties: nil,
            clones: nil
        )
        rollup.coupling = coupling
        return rollup
    }
}
