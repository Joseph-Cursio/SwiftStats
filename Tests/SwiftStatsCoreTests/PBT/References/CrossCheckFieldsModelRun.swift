//
//  CrossCheckFieldsModelRun.swift
//  SwiftStatsCoreTests
//
//  One run of `CrossCheckFieldsModel` (M7b PBT round 2, design §4.1): the
//  facts, with what every family looks up in them, and an endpoint by the
//  M7b design's §6.6. Each family's items are in an extension: `+Modules`
//  has the pairs, the values and the test modules, `+Types` the edges and
//  the referrers, `+Cycles` the cycles.
//

/// The facts, with what every family looks up in them.
struct CrossCheckFieldsModelRun {
    /// The facts.
    let facts: CrossCheckReference.Facts
    /// The syntax types that hold each key.
    let syntaxHolders: [CrossCheckReference.Key: [CrossCheckReference.Identity]]
    /// The USRs that hold each key.
    let usrs: [CrossCheckReference.Key: Set<[UInt8]>]
    /// Each key as an endpoint writes it (design erratum E14).
    let spellings: [CrossCheckReference.Key: CrossCheckReference.Key]
    /// The test targets' names.
    let testTargets: Set<String>
    /// The syntax edges between production types (§6.2.3).
    let productionEdges: [CrossCheckReference.SyntaxEdge]

    /// Reads `facts`.
    init(facts: CrossCheckReference.Facts) {
        self.facts = facts
        syntaxHolders = Dictionary(grouping: facts.syntaxTypes.map(\.identity), by: \.key)
        usrs = Dictionary(grouping: facts.indexTypes, by: \.key).mapValues { Set($0.map { Array($0.usr.utf8) }) }
        spellings = CrossCheckReference.spellings(facts)
        let tests = Set(facts.targets.filter(\.isTest).map(\.name))
        testTargets = tests
        productionEdges = facts.syntaxEdges.filter { edge in
            tests.contains(edge.source.key.module) == false && tests.contains(edge.target.key.module) == false
        }
    }

    /// The endpoint of `key`, in the key's one spelling: `localTo` when
    /// exactly one syntax type holds it and that type is local, `sharedBy`
    /// when several syntax types or several USRs do (§6.6).
    func endpoint(_ key: CrossCheckReference.Key) -> CrossCheckFieldsModel.Endpoint {
        let holders = syntaxHolders[key] ?? []
        let alone = holders.count == 1 ? holders.first?.localTo : nil
        let most = max(holders.count, usrs[key]?.count ?? 0)
        let spelled = spellings[key] ?? key
        return CrossCheckFieldsModel.Endpoint(
            module: spelled.module,
            typePath: spelled.typePath,
            typeFile: spelled.typeFile,
            kindClass: key.isGroup ? "extensionGroup" : "nominal",
            localTo: alone.flatMap { $0.isEmpty ? nil : $0 },
            sharedBy: most > 1 ? most : nil
        )
    }
}
