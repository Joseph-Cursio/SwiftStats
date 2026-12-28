//
//  ReportWriterTests+LocalTypes.swift
//  SwiftStatsCoreTests
//
//  `ReportWriter`'s USRs of local types, checked by hand: a `typeEdge` row
//  names one of its key's, and the key says of which function (M7b, design
//  §3.5).
//

@testable import SwiftStatsCore
import Testing

extension ReportWriterTests {
    /// The USRs that the `typeEdge` rows of `report` name of the types
    /// `locals`, by row and end.
    static func localEnds(of report: ScanReport, among locals: CrossCheckFacts.LocalTypes) -> [String] {
        report.index?.edgeLists?.typeEdges.flatMap { edge in
            [edge.source?.usr, edge.target.usr].enumerated().compactMap { place, usr in
                usr.flatMap { locals.byUSR[SpelledName($0)] == nil ? nil : "\(edge.ordinal) \(place) \($0)" }
            }
        } ?? []
    }

    @Test("a row names the USR of its key's type in its own function, and a record holds the USRs given for it")
    func localEnds() throws {
        let functions = ["Core.make()", "Core.make() / inner()"]
        let locals = functions.map { CrossCheckSamples.local("Core", "Collector", in: $0) }
        let usrs = ["s:make.inner.Collector", "s:make.Collector", "s:elsewhere.Collector"]
        var facts = Self.handFacts()
        facts.syntaxTypes = locals.map(CrossCheckSamples.syntaxType)
        facts.indexTypes = usrs.map { CrossCheckSamples.indexType(locals[0], usr: $0, cycle: nil) }
        facts.tellApart([
            SpelledName(usrs[0]): locals[1], SpelledName(usrs[1]): locals[0]
        ])
        facts.typeEdges = ([""] + functions).map { function in
            var target = CrossCheckSamples.key(locals[0])
            target.localTo = function
            return CrossCheckFacts.TypeEdge(
                target: target,
                source: target,
                container: nil,
                mask: [.edge],
                file: nil,
                line: nil,
                column: nil
            )
        }
        let given = [IndexRecordUSR.naming(functions[1], usr: "s:make.subscript", accessor: "s:make.inner.")]
        let report = try ReportWriter.report(of: facts, usrs: given)
        let rows = report.index?.edgeLists?.typeEdges ?? []

        #expect(rows.map(\.target.usr) == [usrs[2], usrs[1], usrs[0]])
        #expect(rows.map { $0.source?.usr } == [usrs[2], usrs[1], usrs[0]])
        #expect(Self.parts(of: report)["record USRs"] == [
            "Core.make() / inner(): s:make.subscript s:make.inner.", "Core.make(): s:record:Core.make() -"
        ])
    }
}
