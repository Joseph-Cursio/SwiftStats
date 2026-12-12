//
//  SyntaxDraftPBT+EdgeValueDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the shared checks of
//  `storedEdgesAreTheDraftsReferences` and `valuesFollowTheDraftsEdges`
//  (M7b PBT round 2, R2.2, R2.3; design D15, design-v2 §9): R2.2's
//  `stored_property` and `case_payload` swapped, and a group's edges
//  dropped; R2.3's `ceAll` counting the `_Concurrency` import,
//  conditional facts counted as plain, and `caWithinModule` taken from
//  `ceTotal`. Each defect is a function of what a scan of a hand-built
//  draft stores, giving the planted product's output on its meta-test's
//  draft (checked against it in scratch), and each check must fail on
//  it. The drafts are the named examples' (`aliasDraft`,
//  `noProductionImportDraft`, `conditionalImportDraft`), but for the
//  group's (`twoFileGroupDraft`, in `+Defects`).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// `report` as a builder mapping SwiftCodeMetrics' `stored_property`
    /// to `case_payload` and back would give it (R2.2's planted defect):
    /// each edge's kinds swapped in place.
    static func swappingStoredAndPayload(_ report: SyntaxCouplingReport) throws -> SyntaxCouplingReport {
        let swapped = [
            SyntaxTypeEdge.Kind.storedProperty.rawValue: SyntaxTypeEdge.Kind.casePayload.rawValue,
            SyntaxTypeEdge.Kind.casePayload.rawValue: SyntaxTypeEdge.Kind.storedProperty.rawValue
        ]
        let edges = try report.typeEdges.map { edge in
            try SyntaxCouplingPBT.edited(edge) { object in
                object["kinds"] = ((object["kinds"] as? [String]) ?? []).map { swapped[$0] ?? $0 }
            }
        }
        return SyntaxCouplingPBT.replacing(report, typeEdges: edges)
    }

    /// `report` with every edge from a group left out: on
    /// `twoFileGroupDraft()`, the output of a builder dropping a group's
    /// edges (R2.2's planted defect).
    static func droppingGroupEdges(_ report: SyntaxCouplingReport) -> SyntaxCouplingReport {
        SyntaxCouplingPBT.replacing(report, typeEdges: report.typeEdges.filter { $0.source.kindClass != .group })
    }

    /// `values` as a mapper whose `ceAll` kept each target's import pairs
    /// to `_Concurrency` would give them (R2.3's planted defect), the
    /// pairs read from `pairs`.
    static func countingConcurrency(
        _ values: [String: SyntaxModuleValues],
        pairs: [SyntaxModuleEdge]
    ) -> [String: SyntaxModuleValues] {
        values.reduce(into: [:]) { counted, entry in
            let (target, value) = entry
            counted[target] = SyntaxModuleValues(
                ceAll: value.ceAll + pairs.count { $0.fromModule == target && $0.toModule == "_Concurrency" },
                cePackage: value.cePackage,
                ceWithReexports: value.ceWithReexports,
                caDirect: value.caDirect,
                caWithReexports: value.caWithReexports,
                caTests: value.caTests,
                instability: value.instability,
                importPairs: value.importPairs
            )
        }
    }

    /// `report` as a mapper counting conditional import facts as plain
    /// ones would give it (R2.3's planted defect): each pair with no
    /// conditional fact and no condition.
    static func conditionalAsPlain(_ report: SyntaxCouplingReport) throws -> SyntaxCouplingReport {
        let pairs = try report.moduleEdges.map { pair in
            try SyntaxCouplingPBT.edited(pair) { object in
                object["conditionalFacts"] = 0
                object["conditions"] = [String]()
            }
        }
        return SyntaxCouplingReport(
            types: report.types,
            typeEdges: report.typeEdges,
            typeCycles: report.typeCycles,
            moduleEdges: pairs,
            unresolvedExtensions: report.unresolvedExtensions,
            crossCheck: report.crossCheck
        )
    }

    /// `report` as a builder taking each type's `caWithinModule` from its
    /// `ceTotal` would give it (R2.3's planted defect).
    static func caFromCeTotal(_ report: SyntaxCouplingReport) throws -> SyntaxCouplingReport {
        let types = try report.types.map { type in
            try SyntaxCouplingPBT.edited(type) { $0["caWithinModule"] = type.ceTotal }
        }
        return SyntaxCouplingPBT.replacing(report, types: types)
    }

    @Test("""
        a planted defect's edges fail storedEdgesAreTheDraftsReferences' law: stored_property and case_payload \
        swapped
        """)
    func swappedKindsDefectDetected() throws {
        let draft = Self.aliasDraft()
        let report = try Self.measured(draft).coupling.report
        let planted = try Self.swappingStoredAndPayload(report)

        #expect(Self.checkEdges(of: draft, report: report))
        #expect(planted.typeEdges.map(\.kinds) == [[.casePayload, .typeAlias]])
        PlantedDefect.expectDetected("stored_property and case_payload swapped", sourceLocation: #_sourceLocation) {
            Self.checkEdges(of: draft, report: planted)
        }
    }

    @Test("a planted defect's edges fail storedEdgesAreTheDraftsReferences' law: a group's edges dropped")
    func groupEdgesDefectDetected() throws {
        let draft = Self.twoFileGroupDraft()
        let report = try Self.measured(draft).coupling.report
        let planted = Self.droppingGroupEdges(report)

        #expect(Self.checkEdges(of: draft, report: report))
        #expect(planted.typeEdges.count < report.typeEdges.count)
        PlantedDefect.expectDetected("a group's edges dropped", sourceLocation: #_sourceLocation) {
            Self.checkEdges(of: draft, report: planted)
        }
    }

    @Test("a planted defect's module values fail valuesFollowTheDraftsEdges' law: ceAll keeping _Concurrency")
    func concurrencyDefectDetected() throws {
        let draft = Self.noProductionImportDraft()
        let (report, values) = try Self.modules(of: draft)
        let planted = Self.countingConcurrency(values, pairs: report.moduleEdges)

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(planted["Alpha"]?.ceAll == 2)
        PlantedDefect.expectDetected("ceAll keeping _Concurrency", sourceLocation: #_sourceLocation) {
            Self.checkValues(of: draft, report: report, moduleValues: planted)
        }
    }

    @Test("a planted defect's import pairs fail valuesFollowTheDraftsEdges' law: conditional facts counted as plain")
    func conditionalDefectDetected() throws {
        let draft = Self.conditionalImportDraft()
        let (report, values) = try Self.modules(of: draft)
        let planted = try Self.conditionalAsPlain(report)

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(report.moduleEdges.contains { $0.conditionalFacts > 0 })
        PlantedDefect.expectDetected("conditional facts counted as plain", sourceLocation: #_sourceLocation) {
            Self.checkValues(of: draft, report: planted, moduleValues: values)
        }
    }

    @Test("a planted defect's type values fail valuesFollowTheDraftsEdges' law: caWithinModule taken from ceTotal")
    func caFromCeDefectDetected() throws {
        let draft = Self.aliasDraft()
        let (report, values) = try Self.modules(of: draft)
        let planted = try Self.caFromCeTotal(report)

        #expect(Self.checkValues(of: draft, report: report, moduleValues: values))
        #expect(report.types.contains { $0.caWithinModule != $0.ceTotal })
        PlantedDefect.expectDetected("caWithinModule taken from ceTotal", sourceLocation: #_sourceLocation) {
            Self.checkValues(of: draft, report: planted, moduleValues: values)
        }
    }
}
