//
//  RollupInput.swift
//  SwiftStatsCore
//
//  Everything a roll-up counts, for the whole scan or narrowed to some
//  modules.
//

/// The scan's facts that roll-ups count.
struct RollupInput {
    /// Function records.
    var records: [FunctionRecord]
    /// Type records.
    var types: [TypeRecord]
    /// File records.
    var files: [FileRecord]
    /// Declarations the API surface counts.
    var declarations: [APIDeclaration]
    /// The test inventory.
    var tests: [TestRecord]
    /// Findings, with the tools that ran; narrowed by file when counted.
    var findings: FindingTally
    /// Whether SwiftEffectInference ran, so production scopes count effects.
    var effectsCollected: Bool
    /// Law checks per production conformance.
    var laws: [LawCheck]
    /// SwiftInferProperties' suggestions; nil when it didn't run. Its
    /// candidates are narrowed by file when counted, like findings.
    var properties: PropertyReport?
    /// SwiftCloneDetector's classes and the lines they cover; nil when it
    /// didn't run. Counted by file, like findings.
    var clones: CloneMapping?
    /// Each target's SwiftCodeMetrics module values, by target name (M7b),
    /// for its module-scope roll-up.
    var moduleCoupling: [String: SyntaxModuleValues] = [:]
    /// The scan's syntax-side coupling (M7b), for the roll-ups' function
    /// and type groups; nil for a scan without it. Narrowed by target:
    /// types and unresolved extensions by their own, edges by their
    /// source's, since edges stay within a module.
    var syntaxCoupling: SyntaxCouplingReport?

    /// These facts for `modules` only.
    func narrowed(to modules: Set<String>) -> Self {
        Self(
            records: records.filter { modules.contains($0.module) },
            types: types.filter { modules.contains($0.module) },
            files: files.filter { modules.contains($0.module) },
            declarations: declarations.filter { modules.contains($0.module) },
            tests: tests.filter { modules.contains($0.module) },
            findings: findings,
            effectsCollected: effectsCollected,
            laws: laws.filter { modules.contains($0.module) },
            properties: properties,
            clones: clones,
            moduleCoupling: moduleCoupling,
            syntaxCoupling: syntaxCoupling.map { syntax in
                SyntaxCouplingReport(
                    types: syntax.types.filter { modules.contains($0.module) },
                    typeEdges: syntax.typeEdges.filter { modules.contains($0.source.module) },
                    typeCycles: syntax.typeCycles,
                    moduleEdges: syntax.moduleEdges.filter { modules.contains($0.fromModule) },
                    unresolvedExtensions: syntax.unresolvedExtensions.filter { modules.contains($0.module) },
                    crossCheck: syntax.crossCheck
                )
            }
        )
    }
}
