//
//  CrossCheckShapePBT+JSONExamples.swift
//  SwiftStatsCoreTests
//
//  Blocks whose JSON the round trip's check is also run on (M7b, design
//  §6.6): the Coupling fixture's, one not compared, one with every value
//  that may be missing, and one whose numbers and texts an encoder could
//  shorten or respell. A container's referrer has a field set of its own,
//  and draws have one too seldom for the property to require it with the
//  margin its other antecedents have, so the first and the third are sure
//  to have one. Then blocks that are refused, and the planted defect.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// Facts whose block has every value the JSON may have to write as null:
    /// a pair whose references aren't counted, edges and referrers with no
    /// place, an edge with no target class, a target with no stored values,
    /// and an instability the index hasn't.
    static func missingValueFacts() -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Core", "Auditor")
        var facts = CrossCheckTests.uncountedFacts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        facts.syntaxEdges = [
            CrossCheckFacts.SyntaxEdge(
                source: ledger,
                target: auditor,
                kinds: ["signature"],
                targetClass: nil,
                aliasOnly: false,
                references: 0,
                conditionalReferences: 0,
                file: nil,
                line: nil
            )
        ]
        facts.typeEdges = [(CrossCheckSamples.key(auditor), nil), (nil, "Core.free()")].map { source, container in
            CrossCheckFacts.TypeEdge(
                target: CrossCheckSamples.key(ledger),
                source: source,
                container: container,
                mask: CrossCheckSamples.plainMention,
                file: nil,
                line: nil,
                column: nil
            )
        }
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0)
        facts.moduleValues["Ext"] = nil
        return facts
    }

    /// Whether the JSON of `block`, made from `facts`, reads back as it and
    /// has §6.6's fields.
    static func checkJSON(of block: CrossCheckReport, _ facts: CrossCheckFacts) -> Bool {
        let copies = Result {
            try BlockCopies(reading: try ScanReportEncoder.encode(block)) { try ScanReportEncoder.encode($0) }
        }
        return checkEmpty(jsonFailures(copies, of: block, CrossCheckFactsGen.reference(facts)))
    }

    /// Whether the JSON `block` with `change` made to its item at `place` is
    /// refused.
    private static func refuses(_ block: [String: Any], at place: Int, _ change: [String: Any]) throws -> Bool {
        var items = try #require(block["items"] as? [[String: Any]])
        items[place].merge(change) { $1 }
        let edited = block.merging(["items": items]) { $1 }
        let written = try JSONSerialization.data(withJSONObject: edited)
        do {
            _ = try JSONDecoder().decode(CrossCheckReport.self, from: written)
            return false
        } catch is DecodingError {
            return true
        }
    }

    @Test("the Coupling fixture's T1 block, with every family and both forms of a referrer, reads back from its JSON")
    func fixtureJSON() async throws {
        let facts = try await CrossCheckPBT.fixtureFacts()
        let block = CrossCheck.make(facts)
        let forms = Set(block.items.compactMap { item in
            guard case .indexReferrer(let referrer) = item.detail else {
                return nil as String?
            }
            return referrer.fromContainer == nil ? "from" : "fromContainer"
        })

        #expect(Self.checkJSON(of: block, facts))
        #expect(Set(block.items.map(\.family)) == Set(CrossCheckFamily.allCases))
        #expect(forms == ["from", "fromContainer"])
    }

    @Test("a block whose index didn't run reads back alike, with its reason, no item and both fixed lists")
    func needsIndexJSON() throws {
        var facts = CrossCheckSamples.facts()
        facts.indexRun = CrossCheckFactsGen.IndexRun.skipped.applied(to: facts).indexRun
        let block = CrossCheck.make(facts)
        let written = try CrossCheckTests.object(block)

        #expect(Self.checkJSON(of: block, facts))
        #expect(written["notCompared"] as? [String: String] == [
            "reason": "needsIndex", "text": "needs index: skipped, not requested; scan --index runs it"
        ])
        #expect((written["items"] as? [Any])?.isEmpty == true && written["excluded"] is NSNull)
    }

    @Test("every value an item may lack is written as null, in both forms of a referrer too, and reads back")
    func missingValuesJSON() throws {
        let facts = Self.missingValueFacts()
        let block = CrossCheck.make(facts)

        #expect(Self.checkJSON(of: block, facts))
        #expect(Self.nullFields(try CrossCheckTests.object(block)) == [
            "modulePairs index references",
            "moduleValues - side", "moduleValues - syntax", "moduleValues - index",
            "edges index file", "edges index line", "edges index column",
            "edges syntax file", "edges syntax line", "edges syntax targetClass",
            "referrers index file", "referrers index line", "referrers index column"
        ])
    }

    @Test("a value that two decimals can't hold is written whole on both sides, and a text as it is spelled")
    func exactNumbersJSON() throws {
        let spelled = CrossCheckSamples.nominal("Core", "Cafe\u{301}")
        var facts = CrossCheckSamples.facts()
        facts.addSyntax(spelled)
        facts.addBoth(CrossCheckSamples.nominal("Core", "Ledger"))
        facts.syntaxEdges = [CrossCheckSamples.edge(spelled, CrossCheckSamples.nominal("Core", "Ledger"))]
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 2, cePackage: 2, caDirect: 1, caTests: 0)
        facts.moduleEdges = [("Core", "Ext"), ("Ext", "Core"), ("Plug", "Core")].map { source, target in
            IndexModuleEdge(fromModule: source, toModule: target, kind: .package, references: 1, files: 1)
        }
        let block = CrossCheck.make(facts)
        let written = try CrossCheckTests.object(block)
        let items = try #require(written["items"] as? [[String: Any]])
        let ratios = items.filter { $0["value"] as? String == "instability" }
        let ratio = try #require(ratios.first { $0["module"] as? String == "Core" })
        let paths = items.compactMap { ($0["from"] as? [String: Any])?["typePath"] as? String }

        #expect(Self.checkJSON(of: block, facts))
        #expect(ratio["syntax"] as? Double == 2.0 / 3 && ratio["index"] as? Double == 1.0 / 3)
        #expect(paths.contains { $0.unicodeScalars.elementsEqual("Cafe\u{301}".unicodeScalars) })
    }

    @Test("a block is refused for an item of a family, kind or side that no item has, and reads unedited")
    func unknownNamesInItems() throws {
        let block = try CrossCheckTests.object(CrossCheck.make(CrossCheckTests.uncountedFacts()))
        let items = try #require(block["items"] as? [[String: Any]])
        let pair = try #require(items.firstIndex { $0["family"] as? String == "modulePairs" })

        #expect(try Self.refuses(block, at: pair, [:]) == false)
        for (field, name) in [("family", "ModulePairs"), ("kind", "CrossModule"), ("side", "neither")] {
            #expect(try Self.refuses(block, at: pair, [field: name]), "\(field) \(name)")
        }
    }

    @Test("a block is refused for an item on a side its family has none on, whole but for its side")
    func sidesAFamilyLacks() async throws {
        let block = try CrossCheckTests.object(CrossCheck.make(try await CrossCheckPBT.fixtureFacts()))
        let items = try #require(block["items"] as? [[String: Any]])
        var forms: Set<String> = []

        #expect(try Self.refuses(block, at: 0, [:]) == false)
        for (place, item) in items.enumerated() {
            let family = try #require(item["family"] as? String)
            // One item of each form: the edit changes nothing but its side.
            guard forms.insert("\(family) \(item["side"] as? String ?? "-")").inserted else {
                continue
            }
            for side in CrossCheckShape.sideList where CrossCheckShape.itemForms(family: family, side: side).isEmpty {
                let change: [String: Any] = ["side": side as Any? ?? NSNull()]
                #expect(try Self.refuses(block, at: place, change), "\(family) on \(side ?? "no side")")
            }
        }
        #expect(forms.isSuperset(of: [
            "modulePairs index", "modulePairs syntax", "moduleValues -", "edges index", "edges syntax",
            "referrers index", "referrers syntax", "cycles index", "testModules syntax"
        ]))
    }

    @Test("a planted defect's JSON fails the fields' check: an encoder that leaves an item's null fields out")
    func omittedNullDetected() throws {
        let facts = Self.missingValueFacts()
        let block = CrossCheck.make(facts)
        let reference = CrossCheckFactsGen.reference(facts)
        let encode = { (report: CrossCheckReport) in
            var object = try CrossCheckTests.object(report)
            object["items"] = (object["items"] as? [[String: Any]])?.map { item in
                item.filter { $0.value is NSNull == false }
            }
            return try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
        }
        let planted = Result { try BlockCopies(reading: try encode(block), encode: encode) }
        let copies = try planted.get()

        #expect(Self.checkJSON(of: block, facts))
        // The round trip alone doesn't see it: a missing field reads as nil.
        #expect(copies.readBack == block && copies.rewritten == copies.written)
        PlantedDefect.expectDetected("an item's null fields left out", sourceLocation: #_sourceLocation) {
            Self.checkEmpty(Self.jsonFailures(planted, of: block, reference))
        }
    }
}
