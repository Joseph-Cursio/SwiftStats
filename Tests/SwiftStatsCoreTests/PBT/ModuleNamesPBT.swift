import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of `ModuleNames`, the two names of each package target (M7b
/// design §1.2; M7b PBT round 2), over lists of targets most of
/// which share C99 names (`ModuleNameListGen`), compared with a reference
/// written from the design (`ModuleNameModel`). Every text is compared by
/// its scalars, since `==` takes two spellings of one text as equal.
/// Examples are in `+Examples` with the planted defects' meta-tests.
@Suite("Module names: properties", .tags(.pbt))
struct ModuleNamesPBT {
    /// What was answered for a list.
    struct Reading {
        /// The warnings.
        var warnings: [ScanWarning]
        /// The C99 name of each of `askedTargets`.
        var modules: [String]
        /// The target of each of `askedModules`.
        var targets: [String]
    }

    /// The base runs. The rarest required class, warnings that code points
    /// order otherwise, comes in 198 of `ModuleNameListGenTests`' 1,000
    /// lists. With the margin of a half that asks for
    /// ln(10^-6) / ln(1 - 0.198 / 1.5), 98 runs. A run costs under a
    /// millisecond, so there are three times as many.
    static let nameRuns = 300

    /// Two names no list has: one whose C99 name is another, and one that
    /// starts with a digit.
    static let strangers = ["x-y", "9z"]

    /// The target names asked for: every name a list can have, given or
    /// not, and two it can't.
    static let askedTargets = ModuleNameListGen.names + strangers

    /// The module names asked for: every C99 name a list can have, shared
    /// or a target's own, the targets' names, and one of no target.
    static let askedModules = ModuleNameListGen.sharedModules + ModuleNameListGen.names
        + ModuleNameListGen.names.indices.map { "own\($0)" } + ["Foundation"]

    /// The first text of `found` that isn't, by its scalars, the one of
    /// `expected` there, or how many there are; nil when all are the same.
    static func firstDifference(_ found: [String], _ expected: [String]) -> String? {
        guard found.count == expected.count else {
            return "\(found.count) texts, not \(expected.count)"
        }
        return zip(found, expected).first { ModuleNameModel.isSame($0, $1) == false }
            .map { "\"\($0)\", not \"\($1)\"" }
    }

    /// Whether `reading`, the answers for `drawn`, is the reference's.
    /// Records an issue for each law that fails.
    static func checkNames(_ reading: Reading, of drawn: ModuleNameListGen.Drawn) -> Bool {
        let model = ModuleNameModel(drawn.targets)
        let modules = askedTargets.map { model.c99(of: $0) ?? C99Identifier.moduleName(of: $0) }
        let differences = [
            ("warns otherwise", firstDifference(reading.warnings.map(\.message), model.messages)),
            ("gives a target another C99 name", firstDifference(reading.modules, modules)),
            (
                "gives a module another target",
                firstDifference(reading.targets, askedModules.map(model.target(of:)))
            )
        ]
        return FunctionIdentityPBT.holds(
            differences.map { law, difference in (difference == nil, "\(law): \(difference ?? "")") }
                + [(reading.warnings.allSatisfy { $0.file == nil }, "gives a warning a file")],
            subject: "naming the modules"
        )
    }

    /// Invariant: a target's C99 name is the one it was given, and a name
    /// no target has gets the one SwiftPM's rule gives; a C99 name stands
    /// for the target that has it, of several the one whose name is least
    /// by its scalars, and a module nobody has stays as it is; each later
    /// target of a clash gives one warning with no file, naming the keeper,
    /// and the warnings are in form C order, scalars breaking ties.
    /// Why it holds: M7b design §1.2 ("makes the scan warn (`targets <a>
    /// and <b> share the C99 name <c99>; coupling uses <a>`) and keep the
    /// first target in `CodePointOrder`"), and §3.7 for the order.
    /// Why it might not: forced bound, a list's names are apart as
    /// `String`s, as `swift package describe` asks; assumed bound, C99
    /// names equal as `String`s are spelled alike.
    /// Oracle: reference (`ModuleNameModel`, written from the design's
    /// words by an author who had not read `ModuleNames`); shares:
    /// `C99Identifier.moduleName(of:)`, so the C99 name of a target nobody
    /// has is the product against the product, and Foundation's form C;
    /// planted defects: the first target given kept, and a message naming
    /// the target before it (meta-tests), the keeper by form C, the last
    /// target kept, warnings unsorted, and warnings by code points alone.
    /// Tier: Strict (stop-ship).
    @Test(
        "a C99 name stands for the least of its targets by code points, and each other one is warned about in order",
        .timeLimit(PBTBudget.timeLimit)
    )
    func namesFollowTheClashRule() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.nameRuns), input: ModuleNameListGen.drawn) { drawn in
            PBTTrace.note(drawn)
            ModuleNameListGen.labels(of: drawn).forEach(tally.fire)
            let names = ModuleNames(targets: drawn.described)
            let reading = Reading(
                warnings: names.warnings,
                modules: Self.askedTargets.map { names.c99(of: $0) },
                targets: Self.askedModules.map { names.target(of: $0) }
            )
            if Self.checkNames(reading, of: drawn) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(ModuleNameListGen.labels, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
