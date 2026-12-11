//
//  MetricDirection.swift
//  SwiftStatsCore
//
//  Which way is better for each metric (PRD §6.6): lower for sizes,
//  complexity, nesting, parameters, findings (the compiler's warnings
//  among them), unchecked law pairs, clones, unmapped coverage entries,
//  unlinked public functions, mutants left unkilled (a roll-up's
//  survived, no-coverage, timed-out and not-covered counts, a record's
//  unkilled count) or unmapped, USR disagreements, USR type cycles and the
//  types in them, unused declarations, dead records and the line ratio's
//  dead lines; higher for tests, assertions, documentation, the test line
//  ratio, coverage percentages (a roll-up's or a record's), linked public
//  functions and mutation scores (a roll-up's, a record's, and a record's
//  function score); neutral for counts, kills and scored mutants among
//  them, records with a USR and those without one by reason (an inactive
//  `#if` branch isn't worse), module edges, declarations without a line
//  count, and type-check times, which depend on the machine and its load
//  (M7, design §10.3). From M7b (design §8.1–§8.3), a record's headline
//  fan-out, its five parameter kinds and its mutable global, mutable
//  static and singleton references are better lower, its implicit-member
//  and chained fan-out, distinct base names, macro expansions and global
//  and static references neutral; a type's NOM, weighted methods (both),
//  LCOM4, `ceTotal` and cycle membership are better lower, its
//  `caWithinModule`, `ceFamily`, NOA and unresolved names neutral; and the
//  `coupling.*` roll-ups' fan-out, WMC and `ce` sizes, mutable-state
//  users, types with LCOM4 above 1, syntax cycles and the types in them
//  are better lower, every other `coupling.*` figure neutral (module Ce,
//  Ca and instability describe structure, not a score).
//

/// Whether a metric going up is good, bad or neither.
public enum MetricDirection: String, Codable, Hashable, Sendable {
    /// Higher is better.
    case higherIsBetter = "higher-is-better"
    /// Lower is better.
    case lowerIsBetter = "lower-is-better"
    /// Neither.
    case neutral

    /// Path parts of a distribution field: the field and its statistic.
    private static let distributionDepth = 2
    /// Distribution fields that measure size rather than count.
    private static let sizeFields: Set<String> = ["total", "min", "median", "p90", "max"]
    /// Roll-up fields whose distribution sizes are better lower.
    private static let lowerDistributions: Set<String> = [
        "functionLength", "parameterCount", "maxNesting", "cognitive", "decisionCount",
        "swiftLintCompatible", "typeBodyLength", "typeMemberCount", "fileLength"
    ]
    /// Path parts of a `coupling.*` distribution field: `coupling`, the
    /// field and its statistic.
    private static let couplingDistributionDepth = 3
    /// `coupling.*` distributions whose sizes are better lower (M7b).
    private static let lowerCouplingDistributions: Set<String> = ["fanOut", "wmc", "ce"]
    /// Paths, or path prefixes ending in a dot, that are better lower.
    private static let lowerPaths = [
        "findings.", "findingKinds.", "api.overExposed", "tests.xctestWithoutAssertions",
        "tests.swiftTestingWithoutAssertions", "tests.parameterizedUnknownCases",
        "strippedLines", "parameterCount", "cognitive", "decisionCount", "swiftLintCompatible", "maxNesting",
        "laws.state.notRun", "clones.", "coverage.unmapped", "coverage.publicFunctions.unlinked",
        "mutation.survived", "mutation.noCoverage", "mutation.timedOut", "mutation.notCovered", "mutation.unmapped",
        "mutation.unkilled",
        "index.disagreements", "index.typeCycles", "index.typesInCycles",
        "deadCode.unused.", "deadCode.records", "deadCode.productionRecords", "tests.lineRatio.deadLines",
        "fanOut", "defaultedParameters", "variadicParameters", "inoutParameters", "closureParameters",
        "escapingClosureParameters", "mutableGlobalRefs", "mutableStaticRefs", "singletonRefs",
        "nom", "wmcCognitive", "wmcDecisions", "lcom4", "ceTotal", "inCycle",
        "coupling.mutableGlobalUsers", "coupling.mutableStaticUsers", "coupling.singletonUsers",
        "coupling.lcom4AboveOne", "coupling.typeCycles", "coupling.typesInCycles"
    ]
    /// Paths, or path prefixes ending in a dot, that are better higher.
    private static let higherPaths = [
        "tests.tests.", "tests.parameterizedCases", "tests.lineRatio.testLines", "tests.lineRatio.testLinesByKind.",
        "documentedFunctions",
        "api.documentedPublicDeclarations",
        "coverage.lines.percent", "coverage.regions.percent", "coverage.publicFunctions.linked",
        "mutation.score.percent", "mutation.functionScore.percent"
    ]

    /// The direction of the metric at `path`, a roll-up path or a function metric.
    public static func of(_ path: String) -> Self {
        let parts = path.split(separator: ".").map(String.init)
        if parts.count == distributionDepth, lowerDistributions.contains(parts[0]) {
            return sizeFields.contains(parts[1]) ? .lowerIsBetter : .neutral
        }
        if parts.count == couplingDistributionDepth, parts[0] == "coupling",
           lowerCouplingDistributions.contains(parts[1]) {
            return sizeFields.contains(parts.last ?? "") ? .lowerIsBetter : .neutral
        }
        if path.hasPrefix("tests.assertionsPerTest.") {
            return sizeFields.contains(parts.last ?? "") ? .higherIsBetter : .neutral
        }
        if lowerPaths.contains(where: { matches(path, $0) }) {
            return .lowerIsBetter
        }
        if higherPaths.contains(where: { matches(path, $0) }) {
            return .higherIsBetter
        }
        return .neutral
    }

    /// Whether `path` is `pattern`, or starts with it when it ends in a dot.
    private static func matches(_ path: String, _ pattern: String) -> Bool {
        pattern.hasSuffix(".") ? path.hasPrefix(pattern) : path == pattern
    }
}
