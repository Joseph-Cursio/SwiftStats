//
//  CrossCheckCausesTests+Facts.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckWorld.facts`: what a world gives the cross-check to read,
//  worked by hand. The cross-check isn't called.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckCausesTests {
    /// The facts of the sample with the entry `name` planted at `site`.
    private static func facts(_ name: String, at site: String) -> CrossCheckFacts {
        let world = CrossCheckWorld.sample
        return (cause(name).map { $0.planted(in: world, at: Example(name, site, []).planted) } ?? world).facts
    }

    /// The names of the type records around the local type of `facts`, the
    /// widest first.
    private static func recordsAroundLocal(_ facts: CrossCheckFacts) -> [String] {
        guard let local = facts.typeRecords.first(where: { $0.name == "Local" }) else {
            return []
        }
        return facts.typeRecords.filter { record in
            record.file == local.file && record != local && record.range.contains(local.range)
        }
        .map { ($0.isExtension ? "extension " : "") + $0.name }
    }

    /// The sample's facts: both sides' cycle, the values, the masks and the
    /// rows of its quiet container.
    @Test("the sample's facts hold its cycle, values, masks and quiet container")
    func sampleIsWrittenAsFacts() {
        let facts = CrossCheckWorld.sample.facts
        #expect(facts.syntaxCycles.map { $0.map(\.typePath) } == [["Day", "Night"]])
        #expect(facts.indexTypes.filter { $0.cycle == 1 }.map(\.typePath) == ["Day", "Night"])
        #expect(facts.indexTypes.allSatisfy { $0.cycle == nil || $0.cycle == 1 })
        #expect(facts.indexTypes.contains { $0.module == "Gen" } == false)
        #expect(facts.moduleValues["Ext"]?.instability == 0.5)
        #expect(facts.moduleValues["Gen"]?.instability == nil)
        #expect(facts.typeEdges.map(\.mask.names) == Array(
            repeating: ["edge", "sameTarget", "ownerTarget", "typeMention", "sitePlain"],
            count: 5
        ) + [["otherTarget", "typeMention", "sitePlain"]])
    }

    /// The masks of rows placed abroad and between nested types.
    @Test("a row's mask says whether the code is at home or abroad, and whether its types are nested")
    func masksSayWhereTheCodeIs() {
        let abroad = Self.facts("foreignExtension", at: "Core/Desk > Ext/Cup")
        #expect(abroad.typeEdges.last?.mask.names == [
            "edge", "sameTarget", "foreignTarget", "typeMention", "siteForeignPlain"
        ])
        let home = Self.facts("foreignExtensionAtHome", at: "Core/Desk > Core/Lamp")
        #expect(home.typeEdges.last?.mask.names == [
            "edge", "otherTarget", "foreignTarget", "typeMention", "siteForeignPlain"
        ])
        let both = Self.facts("siblingsNamedAbroad", at: "Core/Outer.Left > Core/Outer.Right")
        #expect(both.typeEdges.last?.mask.names == [
            "edge", "sameTarget", "otherTarget", "ownerTarget", "foreignTarget", "typeMention", "sitePlain",
            "siteForeignPlain"
        ])
        let nested = Self.facts("nestedReferrer", at: "Core/Outer > Core/Outer.Left")
        #expect(nested.typeEdges.last?.mask.names == [
            "sameTarget", "ownerTarget", "nested", "typeMention", "sitePlain"
        ])
    }

    /// A local type's record lies in the record its entry is about.
    @Test("a local type's record lies in the record its entry is about")
    func localTypesLieWhereTheyAreDeclared() {
        let desk = "Core/Desk > Core/Lamp"
        let unused = "unused > Core/Lamp"
        #expect(Self.recordsAroundLocal(Self.facts("localInMethod", at: desk)) == ["Desk"])
        #expect(Self.recordsAroundLocal(Self.facts("localInExtension", at: desk)) == ["extension Desk"])
        #expect(Self.recordsAroundLocal(Self.facts("localInFreeFunction", at: unused)).isEmpty)
        #expect(Self.recordsAroundLocal(Self.facts("localInExtensionAbroad", at: "Ext/Cup > Core/Lamp")) == [
            "extension Cup"
        ])
        #expect(Self.recordsAroundLocal(Self.facts("localInExtensionOfPrivateType", at: unused)) == [
            "extension Quill"
        ])
        #expect(Self.recordsAroundLocal(Self.facts("localInLineTwin", at: unused)) == ["Two", "Two.Pair"])
        #expect(Self.recordsAroundLocal(Self.facts("localOnTwoTypesRecord", at: unused)) == ["Quill"])
    }

    /// A nested function's record names its parent and no type of its own.
    @Test("a nested function's record names its parent and no type of its own")
    func nestedFunctionNamesItsParent() {
        let functions = Self.facts("localInNestedFunction", at: "Core/Desk > Core/Lamp").functionTypes
        #expect(functions["Core::Desk.func run0()"]?.typePath == "Desk")
        #expect(functions["Core::func inner1()"]?.typePath == nil)
        #expect(functions["Core::func inner1()"]?.parentKey == "Core::Desk.func run0()")
    }

    /// A row's file is of the target its code is in, whatever target the
    /// referenced type is of; of references at home and abroad, the first's
    /// in name order.
    @Test("a row's first reference lies in a file of the referring code's target")
    func rowsLieWhereTheCodeIs() {
        let files = [
            ("crossModuleUse", "App/Crate > Core/Desk", "Sources/App/Crate.swift"),
            ("foreignExtension", "Core/Desk > Ext/Cup", "Sources/Ext/Desk+Group.swift"),
            ("siblingsNamedAbroad", "Core/Outer.Left > Core/Outer.Right", "Sources/Core/Outer.swift"),
            ("freeFunction", "trace > Core/Lamp", "Sources/Core/Free.swift")
        ]
        for (entry, site, file) in files {
            #expect(Self.facts(entry, at: site).typeEdges.last?.file == file, "\(entry)")
        }
    }

    /// A type nested in an extension that spells its type with the module's
    /// name: the record has the spelling, and the type its own path.
    @Test("a type nested in a respelled extension has a record named as the extension is spelled")
    func respelledExtensionNamesItsRecords() {
        let facts = Self.facts("typeInConditionalExtension", at: "unused > Core/Lamp")
        let records = facts.typeRecords.filter(\.hasIfConfig)
        #expect(records.map(\.name) == ["Core.Frame", "Core.Frame.Nail"])
        #expect(records.map(\.isExtension) == [true, false])
        #expect(facts.syntaxTypes.contains { $0.identity.typePath == "Frame.Nail" && $0.line == 1 })
        let line = facts.typeRecords.filter { $0.file == records.first?.file }
        #expect(line.map(\.name) == ["Mate", "Core.Frame", "Core.Frame.Nail"])
        #expect(line.allSatisfy { $0.range.start.line == 1 && $0.range.end.line == 1 })
        #expect(facts.indexTypes.contains { $0.typePath.hasSuffix("Nail") } == false)
    }

    /// `localMissedByIndex` holds as long as M7 has no edge of the two types,
    /// so no other cause that gives one is planted there after it.
    @Test("no cause is planted on an edge that another says M7 lacks")
    func missedEdgeStaysMissed() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let world = CrossCheckCauses.localMissedByIndex.planted(in: .sample, at: site)
        let places: [CrossCheckSite.Place] = [.owner, .slot]
        for place in places {
            #expect(site.holds(place, in: .sample))
            #expect(site.holds(place, in: world) == false)
        }
        let turned = CrossCheckSite(from: site.into, into: site.from, end: .into)
        #expect(turned.holds(.owner, in: world))
    }

    /// An item reads back as the slot it was predicted at.
    @Test("an item reads back as the slot it was predicted at")
    func slotReadsAnItem() {
        let pair = CrossCheckItem.IndexPair(
            fromModule: "Core", toModule: "Ext", edgeKind: "package", references: 1, files: 1
        )
        let slot = CrossCheckSlot(of: CrossCheckItem(kind: .reexport, detail: .indexPair(pair)))
        #expect(slot == CrossCheckSlot(.modulePairs, .index, ["Core", "Ext"]))
    }
}
