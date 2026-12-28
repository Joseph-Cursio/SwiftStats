//
//  CrossCheckCausesTests+Modules.swift
//  SwiftStatsCoreTests
//
//  Family group (a)'s entries, worked by hand on `CrossCheckWorld.sample`.
//  Its values before a cause, on both sides:
//
//  | Target | `ceAll` | `cePackage` | `caDirect` | `caTests` | `instability` |
//  |---|---|---|---|---|---|
//  | `Core` | 1 | 0 | 2 | 1 | 0 |
//  | `Ext` | 1 | 1 | 1 | 0 | 1/2 |
//  | `App` | 3 | 2 | 0 | 0 | 1 |
//  | `CoreTests` | 1 | 1 | 0 | 0 | 1 |
//  | `Gen` | 0 | 0 | 0 | 0 | none |
//

extension CrossCheckCausesTests {
    /// Module pairs, values and test targets.
    static let moduleExamples = [
        // Core: 2/1, 1/0 and 1/3 against 0; Ext: caDirect 2/1, 1/3 against 1/2.
        Example("conditionalImport", "Core > Ext", [
            "modulePairs syntax Core > Ext: buildConfiguration",
            "moduleValues both Core > ceAll: buildConfiguration",
            "moduleValues both Core > cePackage: buildConfiguration",
            "moduleValues both Core > instability: buildConfiguration",
            "moduleValues both Ext > caDirect: buildConfiguration",
            "moduleValues both Ext > instability: buildConfiguration"
        ]),
        // A test target's import feeds `caTests`; 2/2 is 1/1.
        Example("conditionalImport", "CoreTests > Ext", [
            "modulePairs syntax CoreTests > Ext: buildConfiguration",
            "moduleValues both CoreTests > ceAll: buildConfiguration",
            "moduleValues both CoreTests > cePackage: buildConfiguration",
            "moduleValues both Ext > caTests: buildConfiguration"
        ]),
        Example("partlyConditionalImport", "Core > Argon", [
            "modulePairs syntax Core > Argon: unclassified",
            "moduleValues both Core > ceAll: unclassified"
        ]),
        Example("pluginImport", "Gen > PackagePlugin", [
            "modulePairs syntax Gen > PackagePlugin: pluginTarget",
            "moduleValues both Gen > ceAll: pluginTarget"
        ]),
        Example("systemImport", "CoreTests > Testing", [
            "modulePairs syntax CoreTests > Testing: systemModule",
            "moduleValues both CoreTests > ceAll: systemModule"
        ]),
        Example("conditionalSystemImport", "Core > Darwin", [
            "modulePairs syntax Core > Darwin: systemModule",
            "moduleValues both Core > ceAll: systemModule"
        ]),
        Example("toolchainImport", "Core > SwiftShims", [
            "modulePairs syntax Core > SwiftShims: systemModule",
            "moduleValues both Core > ceAll: systemModule"
        ]),
        // Core imports CShim, which is no target of the scan.
        Example("reexportedModule", "App > CShim", [
            "modulePairs index App > CShim: reexport",
            "moduleValues both App > ceAll: reexport"
        ]),
        // Core's own import of Ext is added on both sides.
        Example("reexportedModule", "CoreTests > Ext", [
            "modulePairs index CoreTests > Ext: reexport",
            "moduleValues both CoreTests > ceAll: reexport",
            "moduleValues both CoreTests > cePackage: reexport",
            "moduleValues both Ext > caTests: reexport"
        ]),
        Example("strayImport", "Ext > Argon", [
            "modulePairs syntax Ext > Argon: unclassified",
            "moduleValues both Ext > ceAll: unclassified"
        ]),
        Example("strayModuleEdge", "Core > Ext", [
            "modulePairs index Core > Ext: unclassified",
            "moduleValues both Core > ceAll: unclassified",
            "moduleValues both Core > cePackage: unclassified",
            "moduleValues both Core > instability: unclassified",
            "moduleValues both Ext > caDirect: unclassified",
            "moduleValues both Ext > instability: unclassified"
        ]),
        // 2/3 against 1/2.
        Example("unfedValue", "Ext > cePackage", [
            "moduleValues both Ext > cePackage: unclassified",
            "moduleValues both Ext > instability: unclassified"
        ]),
        // 1 against none.
        Example("unfedValue", "Gen > instability", [
            "moduleValues both Gen > instability: unclassified"
        ]),
        Example("halfFedValue", "Core > Argon", [
            "modulePairs syntax Core > Argon: buildConfiguration",
            "moduleValues both Core > ceAll: unclassified"
        ]),
        Example("valueBesidePair", "Core > Argon", [
            "modulePairs syntax Core > Argon: buildConfiguration",
            "moduleValues both Core > ceAll: buildConfiguration",
            "moduleValues both Core > caTests: unclassified"
        ]),
        Example("testTargetEdges", "CoreTests", ["testModules syntax CoreTests: testScope"])
    ]
}
