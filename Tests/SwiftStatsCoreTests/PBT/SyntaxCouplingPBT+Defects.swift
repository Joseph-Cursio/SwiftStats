//
//  SyntaxCouplingPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the syntax coupling
//  checks (M7b, design §9.4, D15): `ceTotal` without its concrete class,
//  an edge left unstored, an in-edge source counted twice; the cycle
//  numbering's tie-break reversed, a cycle's members reversed, a 2-cycle
//  left out; types listed in walk order; an edge keyed by its
//  first-reference line, a type path holding its declaration line; a
//  parameter count off by one; chained calls dropped from the receivers,
//  a base name counted per call. Each check must fail on its defect.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// `value` with its JSON object changed by `change`, decoded back.
    static func edited<Value: Codable>(_ value: Value, _ change: (inout [String: Any]) -> Void) throws -> Value {
        let data = try JSONEncoder().encode(value)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&object)
        return try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: object))
    }

    /// `report` with `types`, `typeEdges` and `typeCycles` replacing its
    /// own.
    static func replacing(
        _ report: SyntaxCouplingReport,
        types: [SyntaxTypeValues],
        typeEdges: [SyntaxTypeEdge],
        typeCycles: [SyntaxCouplingReport.TypeCycle]
    ) -> SyntaxCouplingReport {
        SyntaxCouplingReport(
            types: types,
            typeEdges: typeEdges,
            typeCycles: typeCycles,
            moduleEdges: report.moduleEdges,
            unresolvedExtensions: report.unresolvedExtensions,
            crossCheck: report.crossCheck
        )
    }

    /// `report` with `types` replacing its own.
    static func replacing(_ report: SyntaxCouplingReport, types: [SyntaxTypeValues]) -> SyntaxCouplingReport {
        replacing(report, types: types, typeEdges: report.typeEdges, typeCycles: report.typeCycles)
    }

    /// `report` with `typeEdges` replacing its own.
    static func replacing(_ report: SyntaxCouplingReport, typeEdges: [SyntaxTypeEdge]) -> SyntaxCouplingReport {
        replacing(report, types: report.types, typeEdges: typeEdges, typeCycles: report.typeCycles)
    }

    /// `report` with `typeCycles` replacing its own.
    static func replacing(
        _ report: SyntaxCouplingReport,
        typeCycles: [SyntaxCouplingReport.TypeCycle]
    ) -> SyntaxCouplingReport {
        replacing(report, types: report.types, typeEdges: report.typeEdges, typeCycles: typeCycles)
    }

    /// `built` with `report` replacing its block.
    static func replacing(
        _ built: SyntaxCouplingBuilder.Built,
        report: SyntaxCouplingReport
    ) -> SyntaxCouplingBuilder.Built {
        SyntaxCouplingBuilder.Built(report: report, moduleValues: built.moduleValues, warnings: built.warnings)
    }

    /// `report`'s types, each changed by `change` where `when` holds.
    static func editedTypes(
        _ report: SyntaxCouplingReport,
        when: (SyntaxTypeValues) -> Bool,
        change: @escaping (inout [String: Any]) -> Void
    ) throws -> [SyntaxTypeValues] {
        try report.types.map { type in when(type) ? try edited(type, change) : type }
    }

    /// `fanOut` with `receivers`, and `distinct` base names when given.
    static func fanOut(
        _ fanOut: FunctionCoupling.FanOut,
        receivers: CallReceivers,
        distinct: Int?
    ) -> FunctionCoupling.FanOut {
        FunctionCoupling.FanOut(
            headline: fanOut.headline,
            implicitMember: fanOut.implicitMember,
            chained: fanOut.chained,
            distinctBaseNames: distinct ?? fanOut.distinctBaseNames,
            macroExpansions: fanOut.macroExpansions,
            byReceiver: receivers
        )
    }

    /// `fanOut` with its chained calls dropped from its receivers.
    static func droppingChain(_ fanOut: FunctionCoupling.FanOut) -> FunctionCoupling.FanOut {
        let counts = fanOut.byReceiver
        let dropped = CallReceivers(
            onSelf: counts.onSelf,
            onSuper: counts.onSuper,
            type: counts.type,
            free: counts.free,
            implicit: counts.implicit,
            implicitMember: counts.implicitMember,
            chain: 0,
            unknown: counts.unknown
        )
        return Self.fanOut(fanOut, receivers: dropped, distinct: nil)
    }

    /// Adds `line` to every type edge's JSON under a key no position
    /// field is, as a defect keying edges by their first line would.
    static func keyingEdgeLines(_ object: Any) -> Any {
        guard var members = object as? [String: Any], let edges = members["typeEdges"] as? [[String: Any]] else {
            return object
        }
        members["typeEdges"] = edges.map { edge in edge.merging(["firstLine": edge["line"] ?? 0]) { $1 } }
        return members
    }

    /// Adds each type's line to its path, as a defect holding the line in
    /// the identity would.
    static func pathingTypeLines(_ object: Any) -> Any {
        guard var members = object as? [String: Any], let types = members["types"] as? [[String: Any]] else {
            return object
        }
        members["types"] = types.map { type in
            type.merging(["typePath": "\(type["typePath"] ?? ""):\(type["line"] ?? 0)"]) { $1 }
        }
        return members
    }

    @Test("a planted defect's block fails ceIsTheEdgeCount's laws")
    func edgeDefectsDetected() throws {
        let measured = try Self.measuredSource(Self.edgeSource)
        let built = measured.coupling
        let report = built.report
        let concreteDropped = try Self.editedTypes(report, when: { $0.ceConcrete > 0 }, change: { type in
            type["ceTotal"] = ((type["ceTotal"] as? Int) ?? 0) - ((type["ceConcrete"] as? Int) ?? 0)
        })
        let doubled = try Self.editedTypes(report, when: { $0.caWithinModule > 0 }, change: { type in
            type["caWithinModule"] = ((type["caWithinModule"] as? Int) ?? 0) + 1
        })
        let unstored = Self.replacing(report, typeEdges: report.typeEdges.dropLast())

        #expect(Self.checkEdgeCounts(built))
        PlantedDefect.expectDetected("ceTotal without its concrete class", sourceLocation: #_sourceLocation) {
            Self.checkEdgeCounts(Self.replacing(built, report: Self.replacing(report, types: concreteDropped)))
        }
        PlantedDefect.expectDetected("an edge left unstored", sourceLocation: #_sourceLocation) {
            Self.checkEdgeCounts(Self.replacing(built, report: unstored))
        }
        PlantedDefect.expectDetected("an in-edge source counted twice", sourceLocation: #_sourceLocation) {
            Self.checkEdgeCounts(Self.replacing(built, report: Self.replacing(report, types: doubled)))
        }
    }

    @Test("a planted defect's cycles fail cyclesAreSCCs' laws")
    func cycleDefectsDetected() throws {
        let report = try Self.measuredSource(Self.cycleSource).coupling.report
        let cycles = report.typeCycles
        let tieReversed = cycles
            .sorted { lhs, rhs in
                lhs.members.count == rhs.members.count
                    ? Self.identityPrecedes(rhs.members[0], lhs.members[0])
                    : lhs.members.count > rhs.members.count
            }
            .enumerated()
            .map { place, cycle in SyntaxCouplingReport.TypeCycle(number: place + 1, members: cycle.members) }
        let membersReversed = cycles.map { cycle in
            SyntaxCouplingReport.TypeCycle(number: cycle.number, members: cycle.members.reversed())
        }

        #expect(Self.checkCycles(report))
        PlantedDefect.expectDetected("the numbering's tie-break reversed", sourceLocation: #_sourceLocation) {
            Self.checkCycles(Self.replacing(report, typeCycles: tieReversed))
        }
        PlantedDefect.expectDetected("a cycle's members reversed", sourceLocation: #_sourceLocation) {
            Self.checkCycles(Self.replacing(report, typeCycles: membersReversed))
        }
        PlantedDefect.expectDetected("a 2-cycle left out", sourceLocation: #_sourceLocation) {
            Self.checkCycles(Self.replacing(report, typeCycles: Array(cycles.dropLast())))
        }
    }

    @Test("a planted defect's walk order fails walkIsOrderFree's law")
    func orderDefectDetected() throws {
        let built = try Self.measuredSource(Self.cycleSource).coupling
        let reversedTypes = Self.replacing(built.report, types: built.report.types.reversed())
        let walkOrder = Self.replacing(built, report: reversedTypes)

        #expect(Self.checkOrderFree(original: Self.json(built), permuted: Self.json(built)))
        PlantedDefect.expectDetected("types listed in walk order", sourceLocation: #_sourceLocation) {
            Self.checkOrderFree(original: Self.json(built), permuted: Self.json(walkOrder))
        }
    }

    @Test("a planted defect's positions fail triviaLeavesCouplingAlone's law")
    func triviaDefectsDetected() throws {
        let source = try FunctionIdentityPBT.corpusSource(Self.cycleSource)
        let edits = [FunctionIdentityPBT.edit(.blankLines, 0, amount: 2, span: 1, variant: 0)]
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)
        let before = try Self.measuredFile(source.bytes, path: "Sources/Lib/File.swift")
        let after = try Self.measuredFile(trivia.edited, path: "Sources/Lib/File.swift")

        #expect(Self.checkTrivia(before: Self.triviaView(before), after: Self.triviaView(after)))
        PlantedDefect.expectDetected("an edge keyed by its first-reference line", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(
                before: Self.triviaView(before, adjust: Self.keyingEdgeLines),
                after: Self.triviaView(after, adjust: Self.keyingEdgeLines)
            )
        }
        PlantedDefect.expectDetected("a type path holding its declaration line", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(
                before: Self.triviaView(before, adjust: Self.pathingTypeLines),
                after: Self.triviaView(after, adjust: Self.pathingTypeLines)
            )
        }
    }

    @Test("a planted defect's counts fail the corpus walks' laws")
    func corpusDefectsDetected() throws {
        let receivers = try Self.measuredAlone("Coupling/Sources/CouplingCore/Receivers.swift")
        let parameters = try Self.measuredAlone("Coupling/Sources/CouplingCore/Parameters.swift")
        let pairs = Self.parameterPairs(parameters.measured, inputs: parameters.inputs)
        let fanOuts = Self.fanOuts(receivers.measured.records)
        let chainDropped = fanOuts.map { entry in (key: entry.key, fanOut: Self.droppingChain(entry.fanOut)) }
        let perCall = fanOuts.map { entry in
            let fanOut = entry.fanOut
            let counted = Self.fanOut(fanOut, receivers: fanOut.byReceiver, distinct: fanOut.headline + 1)
            return (key: entry.key, fanOut: counted)
        }
        let offByOne = pairs.map { ParameterPair(key: $0.key, library: $0.library.map { $0 + 1 }, own: $0.own) }

        PlantedDefect.expectDetected("a parameter count off by one", sourceLocation: #_sourceLocation) {
            Self.checkParameterCounts(offByOne)
        }
        PlantedDefect.expectDetected("chained calls dropped from the receivers", sourceLocation: #_sourceLocation) {
            Self.checkReceivers(chainDropped)
        }
        PlantedDefect.expectDetected("a base name counted per call", sourceLocation: #_sourceLocation) {
            Self.checkReceivers(perCall)
        }
    }
}
