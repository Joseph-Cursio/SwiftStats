import PropertyBased
@testable import SwiftStatsCore
import Testing

/// How the cross-check's facts are read from a scan report (M7b design
/// §6.1, §6.8): facts drawn by `CrossCheckFactsGen.withReading` are written
/// into a report by `ReportWriter`, which knows where each belongs from the
/// design alone, and read back. The facts are compared list by list, in
/// order, and the texts that name a type or a container by their bytes too,
/// since two spellings of one name are equal `String`s. Which local types
/// are compared by their functions too (§3.5) is judged by what the draw's
/// decisions say of each, and not by facts the product had a part in.
@Suite("Cross-check: facts read from a report", .tags(.pbt))
struct CrossCheckReadingPBT {
    /// The base runs: the rarest required antecedent, a chain of
    /// `parentKey`s cut short, comes in 249 of `CrossCheckReadingGenTests`'
    /// 1,000 draws, so 200 runs miss it with chance `(1 - 0.249)^200`,
    /// about 1.4 × 10⁻²⁵ (design D14's 10⁻⁶, which asks for 49, and 77 with
    /// a margin of a half).
    static let readingRuns = 200

    /// What of the list `name` in `read` isn't as in `expected`: how many
    /// there are, or else the first entry that differs.
    private static func difference<Entry: Equatable>(
        _ name: String,
        _ read: [Entry],
        _ expected: [Entry]
    ) -> [String] {
        guard read != expected else {
            return []
        }
        guard let place = zip(read, expected).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset else {
            return ["\(name): \(read.count) read, not \(expected.count)"]
        }
        return [PBTTrace.ascii("\(name) \(place): read \(read[place]), not \(expected[place])")]
    }

    /// The texts of `facts` that name a type, a container or a record, as
    /// bytes.
    private static func spellings(_ facts: CrossCheckFacts) -> [[UInt8]] {
        let identities = facts.syntaxTypes.map(\.identity) + facts.syntaxEdges.flatMap { [$0.source, $0.target] }
            + facts.syntaxCycles.flatMap(\.self)
        let keys = facts.typeEdges.flatMap { [$0.target] + ($0.source.map { [$0] } ?? []) }
        let texts = identities.flatMap { [$0.module, $0.typePath, $0.typeFile, $0.localTo] }
            + keys.flatMap { [$0.module, $0.typePath, $0.typeFile, $0.localTo] }
            + facts.typeEdges.compactMap(\.container)
            + facts.indexTypes.flatMap { [$0.module, $0.typePath, $0.typeFile ?? "", $0.usr] }
            + facts.typeRecords.flatMap { [$0.module, $0.name, $0.file] }
            + facts.functionTypes.sorted { $0.key < $1.key }.flatMap { [$0.key, $0.value.typePath ?? ""] }
        return texts.map { Array($0.utf8) }
    }

    /// What in `read` isn't as in `expected`, one text per list or value.
    static func readingFailures(_ read: CrossCheckFacts, _ expected: CrossCheckFacts) -> [String] {
        let modules = Set(read.moduleValues.keys).union(expected.moduleValues.keys).sorted()
        let functions = Set(read.functionTypes.keys).union(expected.functionTypes.keys).sorted()
        let failures = [
            difference("the schema", [read.schemaVersion], [expected.schemaVersion]),
            difference("the index run", [read.indexRun], [expected.indexRun]),
            difference("target", read.targets, expected.targets),
            difference("syntax type", read.syntaxTypes, expected.syntaxTypes),
            difference("syntax edge", read.syntaxEdges, expected.syntaxEdges),
            difference("syntax cycle", read.syntaxCycles, expected.syntaxCycles),
            difference("syntax pair", read.syntaxPairs, expected.syntaxPairs),
            difference(
                "module values",
                modules.map { read.moduleValues[$0] },
                modules.map { expected.moduleValues[$0] }
            ),
            difference("index type", read.indexTypes, expected.indexTypes),
            difference("type edge", read.typeEdges, expected.typeEdges),
            difference("system module", read.systemModules, expected.systemModules),
            difference("module edge", read.moduleEdges, expected.moduleEdges),
            difference("type record", read.typeRecords, expected.typeRecords),
            difference(
                "function record",
                functions.map { read.functionTypes[$0] },
                functions.map { expected.functionTypes[$0] }
            )
        ]
        .flatMap(\.self)
        guard failures.isEmpty else {
            return failures
        }
        return spellings(read) == spellings(expected) ? [] : ["a name is read in another spelling"]
    }

    /// What in `read`, the local types compared by their functions, isn't as in
    /// `locals`: a text for each USR that is another type, or one more or
    /// fewer, and one when the types without their USRs aren't the same.
    static func localFailures(
        _ read: CrossCheckFacts.LocalTypes,
        _ locals: [SpelledName: SyntaxTypeIdentity]
    ) -> [String] {
        let usrs = Set(read.byUSR.keys).union(locals.keys).sorted { $0.text < $1.text }
        let named = { (identity: SyntaxTypeIdentity?) in
            identity.map { "\($0.module).\($0.typePath) in \($0.localTo)" } ?? "no local type told apart"
        }
        let differing = usrs.filter { read.byUSR[$0] != locals[$0] }.map { usr in
            PBTTrace.ascii("\(usr.text): read as \(named(read.byUSR[usr])), not \(named(locals[usr]))")
        }
        return differing + (read.identities == Set(locals.values) ? [] : ["other local types told apart"])
    }

    /// Whether `read`, the facts read from a report, are `expected`, with the
    /// local types compared by their functions that `locals` states; and
    /// `block`, the cross-check of `read`, compares the two sides exactly
    /// when the schema has M7's results, the index has a type or a module
    /// edge and it ran with an `edges:` rule, as `hasRule` says, or gives the
    /// first reason it doesn't (§6.5).
    /// Records an issue for each thing that isn't so.
    static func checkReading(
        _ read: CrossCheckFacts,
        _ block: CrossCheckReport,
        _ expected: CrossCheckFacts,
        locals: [SpelledName: SyntaxTypeIdentity],
        hasRule: Bool
    ) -> Bool {
        var failures = readingFailures(read, expected) + localFailures(read.localTypes, locals)
        let reason = block.notCompared?.reason
        let hasRows = expected.indexTypes.isEmpty == false || expected.moduleEdges.isEmpty == false
        let ruled: CrossCheckNotCompared.Reason? = hasRule ? nil : .indexPredatesM7b
        let isEarly = expected.schemaVersion < CrossCheckFactsGen.firstWithIndex
        let later: CrossCheckNotCompared.Reason? = hasRows ? ruled : .noIndexRows
        if reason != (isEarly ? .predatesM7 : later) {
            failures.append("the block is \(reason.map { "not compared, \($0.rawValue)" } ?? "compared")")
        }
        for failure in failures {
            Issue.record(Comment(rawValue: failure))
        }
        return failures.isEmpty
    }

    /// Invariant: reading a report gives back the facts written into it:
    /// the schema, the run, targets, both sides' lists in their order, each
    /// target's module values, the type records and every function record's
    /// type and `parentKey`, a chain cut short or closed into a loop as it
    /// is. A USR of a local type is the type of the function whose record's
    /// USR it begins with, the longest there is, when that function has one
    /// type of its name on each side, and no type told apart otherwise; the
    /// ends of the type edges go by the same. The type edges and system
    /// modules are there exactly when the index ran with an `edges:` rule, and
    /// then the two sides are compared, unless the schema is from before M7.
    /// Why it holds: design §6.1 lists where each input is stored, and
    /// `CrossCheckFacts(report:)` takes each from there; §3.5 says which local
    /// types both sides name the function of.
    /// Why it might not: a value may be read from a neighbour that looks
    /// like it (a project's roll-up, another collector's run, another file),
    /// a null may be read as a number, and a loop of `parentKey`s has no
    /// record to stop at, which only a rule that walks them would show. The
    /// function around a local type's own may be taken for it, two types of
    /// one function for one, or an accessor's USR passed over.
    /// Oracle: round trip through `ReportWriter`, written from §6.1, §6.8 and
    /// §5.4, and the draw's own statement of its local types; shares the
    /// design's words and the report's and facts' types; planted defects:
    /// `readingDefectsDetected`.
    /// Tier: Strict (stop-ship).
    @Test(
        "reading a report gives back the facts written into it, the index's two lists exactly when its rule ran",
        .timeLimit(PBTBudget.timeLimit)
    )
    func readingTheReportGivesTheFacts() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(Self.readingRuns),
            input: CrossCheckFactsGen.withReading
        ) { draw in
            PBTTrace.note(draw)
            CrossCheckFactsGen.labels(of: draw).forEach(tally.fire)
            let read = CrossCheckFacts(report: try ReportWriter.report(of: draw.facts, usrs: draw.functions.usrs))
            let block = CrossCheck.make(read)
            let isRight = Self.checkReading(
                read, block, draw.expected, locals: draw.locals, hasRule: draw.options.hasRule
            )
            if isRight == false {
                PBTTrace.firstFailure(draw, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            CrossCheckFactsGen.readingLabels,
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }
}
