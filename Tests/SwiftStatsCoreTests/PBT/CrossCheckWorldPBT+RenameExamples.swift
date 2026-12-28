//
//  CrossCheckWorldPBT+RenameExamples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the property that renames a planted world (M7b PBT round
//  2).
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    @Test("a cycle across renamed modules keeps its kind and side, and so do its edges and referrers")
    func renamedCrossModuleCycle() {
        let facts = Self.crossModuleWorld.facts
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(Self.sampleMap.facts(facts))
        let (zoe, echo, japan) = ("Zo\u{EB}", "Zo\u{EB}/E\u{301}cho", "\u{65E5}\u{672C}")

        #expect(Self.itemLines(renamed) == [
            "cycles index \(zoe)/Beta > \(zoe)/Gamma > \(echo) > \(japan)/Partner: crossModuleCycle",
            "edges index \(zoe)/Gamma > \(japan)/Partner: crossModule",
            "edges index \(japan)/Partner > \(echo): crossModule",
            "edges syntax \(japan)/Gamma+ > \(japan)/Partner: extensionPlacement",
            "referrers index \(japan)/Partner > \(zoe)/Gamma: crossModule",
            "referrers syntax \(japan)/Partner > \(japan)/Gamma+: extensionPlacement"
        ])
        let isRight = Self.checkRename(block, renamed, by: Self.sampleMap)
        #expect(isRight)
    }

    @Test("a renamed private type keeps its file, and a local type in its extension still belongs to it")
    func renamedPrivateOwner() {
        let site = CrossCheckSite(from: "unused", into: "Core/Lamp", end: .into)
        let facts = CrossCheckCauses.localInExtensionOfPrivateType.planted(in: .sample, at: site).facts
        let map = CrossCheckRenameMap(names: ["Core": "Mu", "Quill": "Nib", "Lamp": "Aa"])
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(map.facts(facts))
        let owner = "Mu/Nib@Sources/Core/Nib.swift"
        let local = "Mu/Local in Mu::Nib.value @ Sources/Core/Nib.swift"

        #expect(Self.itemLines(renamed) == [
            "edges index \(owner) > Mu/Aa: localTypePlacement",
            "edges syntax \(local) > Mu/Aa: localTypePlacement",
            "referrers index Mu/Aa > \(owner): localTypePlacement",
            "referrers syntax Mu/Aa > \(local): localTypePlacement"
        ])
        let isRight = Self.checkRename(block, renamed, by: map)
        #expect(isRight)
    }

    /// `Lam` begins `Lamp`, but is no component of it, so the two types are of
    /// two families as `Desk` and `Lamp` were.
    @Test("an edge between two types, one name beginning the other, is no nesting family's")
    func renamedNearFamilies() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let facts = CrossCheckCauses.inferredMember.planted(in: .sample, at: site).facts
        let map = CrossCheckRenameMap(names: ["Desk": "Lam"])
        let renamed = CrossCheck.make(map.facts(facts))

        #expect(Self.itemLines(renamed) == [
            "edges index Core/Lam > Core/Lamp: inferredReceiver",
            "referrers index Core/Lamp > Core/Lam: inferredReceiver"
        ])
        let isRight = Self.checkRename(CrossCheck.make(facts), renamed, by: map)
        #expect(isRight)
    }

    @Test("an edge between two types whose names differ in case alone is no nesting family's")
    func renamedFamiliesApartInCase() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let facts = CrossCheckCauses.inferredMember.planted(in: .sample, at: site).facts
        let map = CrossCheckRenameMap(names: ["Desk": "LAMP"])
        let renamed = CrossCheck.make(map.facts(facts))

        #expect(Self.itemLines(renamed) == [
            "edges index Core/LAMP > Core/Lamp: inferredReceiver",
            "referrers index Core/Lamp > Core/LAMP: inferredReceiver"
        ])
        let isRight = Self.checkRename(CrossCheck.make(facts), renamed, by: map)
        #expect(isRight)
    }

    /// Two of the three modules left out begin with an underscore. The one
    /// imported here does too, and is compared.
    @Test("an import of a module with a leading underscore is compared, not left out")
    func renamedUnderscoreImport() {
        let site = CrossCheckSite(from: "Core", into: "Argon", end: .into)
        let facts = CrossCheckCauses.strayImport.planted(in: .sample, at: site).facts
        let map = CrossCheckRenameMap(names: ["Argon": "_Argon"])
        let renamed = CrossCheck.make(map.facts(facts))

        #expect(Self.itemLines(renamed) == [
            "modulePairs syntax Core > _Argon: unclassified", "moduleValues both Core > ceAll: unclassified"
        ])
        let isRight = Self.checkRename(CrossCheck.make(facts), renamed, by: map)
        #expect(isRight)
    }

    /// `Nail`'s record is named `Core.Frame.Nail`, so it is found by its last
    /// name, on a line that `Mate` starts. The two new names agree up to
    /// their first scalar past ASCII, where neither has anything.
    @Test("a type found by its last name on a line of two keeps its record under a name past ASCII")
    func renamedPastASCIIOnOneLine() {
        let site = CrossCheckSite(from: "unused", into: "Core/Lamp", end: .into)
        let facts = CrossCheckCauses.typeInConditionalExtension.planted(in: .sample, at: site).facts
        let map = CrossCheckRenameMap(names: ["Nail": "\u{C9}l", "Mate": "\u{65E5}\u{672C}"])
        let renamed = CrossCheck.make(map.facts(facts))

        #expect(Self.itemLines(renamed) == [
            "edges syntax Core/Frame.\u{C9}l > Core/Lamp: buildConfiguration",
            "referrers syntax Core/Lamp > Core/Frame.\u{C9}l: buildConfiguration"
        ])
        let isRight = Self.checkRename(CrossCheck.make(facts), renamed, by: map)
        #expect(isRight)
    }

    /// `Des` has the alias of `Lamp`, and `Desk`, which it begins and doesn't
    /// enclose, a plain edge to `Lamp` that the index lacks.
    @Test("a type whose name begins with an alias's type's isn't nested in it")
    func renamedAliasBesideNearName() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let stray = CrossCheckCauses.straySyntaxEdge.planted(in: .sample, at: site)
        let facts = CrossCheckCauses.aliasOfEnclosingType.planted(in: stray, at: site).facts
        let map = CrossCheckRenameMap(names: ["Sender": "Des"])
        let renamed = CrossCheck.make(map.facts(facts))

        #expect(Self.itemLines(renamed) == [
            "edges syntax Core/Des.Part > Core/Lamp: typealiasExpansion",
            "edges syntax Core/Desk > Core/Lamp: unclassified",
            "referrers syntax Core/Lamp > Core/Des.Part: typealiasExpansion",
            "referrers syntax Core/Lamp > Core/Desk: unclassified"
        ])
        let isRight = Self.checkRename(CrossCheck.make(facts), renamed, by: map)
        #expect(isRight)
    }
}
