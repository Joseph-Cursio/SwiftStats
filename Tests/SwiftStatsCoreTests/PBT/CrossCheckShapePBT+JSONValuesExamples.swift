//
//  CrossCheckShapePBT+JSONValuesExamples.swift
//  SwiftStatsCoreTests
//
//  What each field of the cross-check's JSON holds (M7b, design §6.6): a
//  JSON text written by hand, with an item of every family and side and
//  both forms of an index referrer, where no two fields of one kind hold one
//  value, so that two exchanged show. The block it reads as is compared with
//  values written out here, which puts the table of names in
//  `CrossCheckShapePBT+JSONValues` to the test as well as the product. Then
//  the planted defects: fields written under each other's names.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// A compared block's JSON, written by hand from §6.6. No facts give
    /// it: it is for the names only.
    private static let statedValues = """
        {
          "notCompared": null,
          "agreements": [{"family": "modulePairs", "count": 3}, {"family": "cycles", "count": 4}],
          "excluded": {"selfPairs": 1, "implicitModulePairs": 2},
          "items": [
            {"family": "modulePairs", "kind": "reexport", "side": "index",
             "fromModule": "Core", "toModule": "Kit", "edgeKind": "package", "references": 11, "files": 12},
            {"family": "modulePairs", "kind": "systemModule", "side": "syntax",
             "fromModule": "Ext", "toModule": "Darwin", "facts": 24, "conditionalFacts": 23, "exportedFacts": 22,
             "conditions": ["DEBUG", "os(macOS)"], "files": 21},
            {"family": "moduleValues", "kind": "pluginTarget", "side": null,
             "module": "Plug", "value": "caDirect", "syntax": 31, "index": 32,
             "explainedBy": [{"fromModule": "Near", "toModule": "Far", "side": "syntax"}]},
            {"family": "edges", "kind": "qualifierReference", "side": "index",
             "from": {"module": "M1", "typePath": "User", "typeFile": "", "kindClass": "nominal", "sharedBy": 2},
             "to": {"module": "M2", "typePath": "Used", "typeFile": "Used.swift", "kindClass": "nominal"},
             "rows": 41, "mask": ["edge", "member"], "file": "Edge.swift", "line": 42, "column": 43},
            {"family": "edges", "kind": "typealiasExpansion", "side": "syntax",
             "from": {"module": "M3", "typePath": "Inner", "typeFile": "", "kindClass": "nominal",
                      "localTo": "M3.run()"},
             "to": {"module": "M4", "typePath": "Outer", "typeFile": "", "kindClass": "nominal"},
             "kinds": ["inheritance", "signature"], "targetClass": "protocol", "aliasOnly": true,
             "references": 51, "file": "Alias.swift", "line": 52},
            {"family": "referrers", "kind": "crossModule", "side": "index",
             "from": {"module": "M5", "typePath": "Owner", "typeFile": "", "kindClass": "nominal"},
             "to": {"module": "M6", "typePath": "Owned", "typeFile": "", "kindClass": "nominal"},
             "mask": ["sameTarget"], "file": "Owner.swift", "line": 61, "column": 62},
            {"family": "referrers", "kind": "ownerlessReferrer", "side": "index",
             "fromContainer": "M7.free()",
             "to": {"module": "M8", "typePath": "Named", "typeFile": "", "kindClass": "nominal"},
             "mask": ["ownerTarget"], "file": "Free.swift", "line": 71, "column": 72},
            {"family": "referrers", "kind": "extensionPlacement", "side": "syntax",
             "from": {"module": "M9", "typePath": "Array", "typeFile": "", "kindClass": "extensionGroup"},
             "to": {"module": "M10", "typePath": "Element", "typeFile": "", "kindClass": "nominal"}},
            {"family": "cycles", "kind": "crossModuleCycle", "side": "index",
             "members": [{"module": "M11", "typePath": "Round", "typeFile": "", "kindClass": "nominal"}],
             "overlapping": [[{"module": "M12", "typePath": "Over", "typeFile": "", "kindClass": "nominal"}]]},
            {"family": "testModules", "kind": "testScope", "side": "syntax", "module": "CoreTests", "syntaxEdges": 81}
          ]
        }
        """

    /// `statedValues`, read as an object.
    private static func statedObject() throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(statedValues.utf8)) as? [String: Any])
    }

    /// `statedValues`, read as a block.
    private static func statedBlock() throws -> CrossCheckReport {
        try JSONDecoder().decode(CrossCheckReport.self, from: Data(statedValues.utf8))
    }

    @Test("a JSON text with an item of every form reads as a block that is written field for field as the text")
    func writtenValuesJSON() throws {
        let block = try Self.statedBlock()
        let (written, stated) = (try CrossCheckTests.object(block), try Self.statedObject())

        #expect(Self.checkEmpty(Self.valueFailures(written, of: block)))
        for (name, value) in stated {
            #expect(written[name] as? NSObject == value as? NSObject, "\(name)")
        }
    }

    @Test("a module pair's, a module value's and a test target's fields are read from the names the design gives them")
    func moduleNamesJSON() throws {
        let block = try Self.statedBlock()
        let details = block.items.map(\.detail)
        guard case .indexPair(let used) = details[0], case .syntaxPair(let imported) = details[1],
              case .moduleValue(let value) = details[2], case .testModule(let tests) = details[9] else {
            Issue.record("the items are of other forms")
            return
        }

        #expect(block.excluded?.selfPairs == 1 && block.excluded?.implicitModulePairs == 2)
        #expect(used.fromModule == "Core" && used.toModule == "Kit")
        #expect(used.references == 11 && used.files == 12)
        #expect(imported.fromModule == "Ext" && imported.toModule == "Darwin" && imported.facts == 24)
        #expect(imported.conditionalFacts == 23 && imported.exportedFacts == 22 && imported.files == 21)
        #expect(value.module == "Plug" && value.value == "caDirect" && value.syntax == 31 && value.index == 32)
        #expect(value.explainedBy.map(\.fromModule) == ["Near"] && value.explainedBy.map(\.toModule) == ["Far"])
        #expect(tests.module == "CoreTests" && tests.syntaxEdges == 81)
    }

    @Test("an edge's, a referrer's and a cycle's fields are read from the names the design gives them")
    func typeNamesJSON() throws {
        let details = try Self.statedBlock().items.map(\.detail)
        guard case .indexEdge(let indexed) = details[3], case .syntaxEdge(let spelled) = details[4],
              case .indexReferrer(let owner) = details[5], case .indexReferrer(let container) = details[6],
              case .syntaxReferrer(let group) = details[7], case .cycle(let cycle, .index) = details[8] else {
            Issue.record("the items are of other forms")
            return
        }

        #expect(indexed.source.parts == ["M1", "User", "", "nominal", ""] && indexed.source.sharedBy == 2)
        #expect(indexed.target.parts == ["M2", "Used", "Used.swift", "nominal", ""])
        #expect(indexed.rows == 41 && indexed.line == 42 && indexed.column == 43)
        #expect(spelled.source.parts == ["M3", "Inner", "", "nominal", "M3.run()"] && spelled.target.module == "M4")
        #expect(spelled.targetClass == "protocol" && spelled.file == "Alias.swift")
        #expect(spelled.references == 51 && spelled.line == 52)
        #expect(owner.source?.module == "M5" && owner.target.module == "M6")
        #expect(owner.file == "Owner.swift" && owner.line == 61 && owner.column == 62)
        #expect(container.fromContainer == "M7.free()" && container.file == "Free.swift")
        #expect(container.source == nil && container.target.module == "M8")
        #expect(group.source.parts == ["M9", "Array", "", "extensionGroup", ""] && group.target.module == "M10")
        #expect(cycle.members.map(\.module) == ["M11"] && cycle.overlapping.map { $0.map(\.module) } == [["M12"]])
    }

    @Test("planted defects' JSON fails the values' check: two fields of one kind written under each other's names")
    func exchangedFieldsDetected() throws {
        let block = try Self.statedBlock()
        let written = try Self.statedObject()
        let items = try #require(written["items"] as? [[String: Any]])
        var pairs = written
        pairs["excluded"] = ["selfPairs": 2, "implicitModulePairs": 1]
        var planted = [("the pairs left out", pairs)]
        for (first, second) in [("from", "to"), ("line", "references"), ("syntax", "index")] {
            var edited = written
            edited["items"] = items.map { item in
                guard let one = item[first], let other = item[second] else {
                    return item
                }
                return item.merging([first: other, second: one]) { $1 }
            }
            planted.append(("\(first) and \(second)", edited))
        }

        #expect(Self.checkEmpty(Self.valueFailures(written, of: block)))
        for (fields, object) in planted {
            PlantedDefect.expectDetected("\(fields) exchanged", sourceLocation: #_sourceLocation) {
                Self.checkEmpty(Self.valueFailures(object, of: block))
            }
        }
    }
}
