//
//  TestOnlyProduction.swift
//  SwiftStatsCore
//
//  Test-only production code (PRD §8, M7, design §8.3, D13): production
//  functions whose only references come from test targets, by the T1
//  build's index. The pool is the production functions outside generated
//  files, each counted out by the first that applies: no USR (W, counted
//  by reason, which the funnel breaks down); public or open in a
//  library-product target (P: a library's API used only by its tests is
//  expected), by target name as the index results list them; in a target
//  only test targets depend on (T, issue 183: such a target is mostly a
//  test helper, whose code only tests should use); a witness or override
//  (V); `@objc` (J: a `c:` USR); an entry point (M: a parameterless
//  `static func main()` in an executable target, the only place SwiftPM
//  builds `@main`, which the records don't keep and the index never
//  references); a deinitializer (D). The rest are candidates (C), listed
//  when tests reference them and no production code does: references
//  within a function's own family don't count, and a property's reads and
//  writes count for its reading and writing accessors (design §4.1). A function inside another, or in top-level
//  code, is in its family, whose code is the only code that can use it,
//  so one with no other reference is counted apart from the functions no
//  other code refers to (issue 67). One in a property's initial value has
//  no such family, unless the property's type is itself in a function:
//  references from that value count. Items score by their
//  distinct test referrers and sort by score, highest first, then
//  subject, file and line; each carries its references and, when the
//  snapshot holds them, its coverage and its mutation results. Types and
//  properties aren't judged. The signal isn't ranked.
//

import Foundation

/// The test-only production code signal.
enum TestOnlyProduction {
    /// Why a function with a USR isn't a candidate: the first that
    /// applies of public API, a target only test targets depend on,
    /// witness, `@objc`, entry point and deinitializer.
    enum Exclusion {
        /// A deinitializer.
        case deinitializer
        /// An entry point of an executable target.
        case entryPoint
        /// An `@objc` declaration.
        case objc
        /// Public or open in a library-product target.
        case publicAPI
        /// In a target only test targets depend on.
        case testOnlyTarget
        /// A witness or override.
        case witness
    }

    /// What the signal decides of a production function.
    enum Verdict: Hashable {
        /// A USR, but counted out by this exclusion.
        case excluded(Exclusion)
        /// A candidate referenced from tests only: listed.
        case listed
        /// A candidate inside another record with no reference from
        /// outside the code around it, whose own don't count.
        case local
        /// A candidate with a production reference.
        case production
        /// Any other candidate with no reference from outside its family.
        case unreferenced
        /// No primary USR, for this reason (none when the index results
        /// list no record of its key).
        case withoutUSR(USRReason?)
    }

    /// A production function with what the signal decides of it.
    struct Judged {
        /// Its row.
        let row: FunctionRow
        /// What the signal decides of it.
        let verdict: Verdict
        /// Its referrers; nil when it has no primary USR.
        let references: IndexReferences?
    }

    /// What judging the pool counted.
    struct Tally: Hashable {
        /// The production functions outside generated files.
        var pool = 0
        /// Of those, the functions without a primary USR.
        var withoutUSR = 0
        /// Those, by reason (none when the index results list no record
        /// of the function's key).
        var withoutUSRByReason: [USRReason?: Int] = [:]
        /// Of those with one, the functions each exclusion counted out.
        var excluded: [Exclusion: Int] = [:]
        /// The candidates listed: referenced from tests only.
        var listed = 0
        /// The candidates with a production reference.
        var production = 0
        /// The candidates inside another record with no reference from
        /// outside the code around them.
        var local = 0
        /// The other candidates with no reference from outside their
        /// family.
        var unreferenced = 0

        /// The functions with a primary USR.
        var withUSR: Int {
            pool - withoutUSR
        }

        /// The candidates: functions with a USR no exclusion counted out.
        var candidates: Int {
            listed + production + local + unreferenced
        }

        /// `verdicts` counted.
        init(_ verdicts: [Verdict]) {
            pool = verdicts.count
            for verdict in verdicts {
                switch verdict {
                case .withoutUSR(let reason):
                    withoutUSR += 1
                    withoutUSRByReason[reason, default: 0] += 1

                case .excluded(let exclusion):
                    excluded[exclusion, default: 0] += 1

                case .listed:
                    listed += 1

                case .local:
                    local += 1

                case .production:
                    production += 1

                case .unreferenced:
                    unreferenced += 1
                }
            }
        }

        /// The functions `exclusion` counted out.
        func count(_ exclusion: Exclusion) -> Int {
            excluded[exclusion] ?? 0
        }

        /// The functions without a primary USR for `reason`.
        func count(_ reason: USRReason?) -> Int {
            withoutUSRByReason[reason] ?? 0
        }
    }

    /// The rule as reports state it, before the funnel.
    static let rule = "production functions whose only references come from test targets (index: calls, reads and "
        + "writes; references within the function's own family don't count, and a property's reads and writes count "
        + "for its reading and writing accessors); public API of library-product modules, code in targets only test "
        + "targets depend on, witnesses and overrides, @objc declarations, entry points of executable targets and "
        + "deinitializers are left out and counted; references from targets only test targets depend on count as "
        + "production code's; either dead or missing a production caller; types and properties aren't judged"

    /// The accesses that make a library-product target's function its API.
    private static let libraryAccess: Set<FunctionAccess> = [.public, .open]
    /// The prefix of an Objective-C symbol's USR.
    private static let objcPrefix = "c:"
    /// The declaration an entry point's key ends with, between spaces or
    /// the ends.
    private static let entryPoint = "static func main()"
    /// The separator of a key's segments.
    private static let keySeparator = "::"
    /// The separator of a collided key's location suffix.
    private static let suffixSeparator = " @ "
    /// The name of a subscript's explicit accessors.
    private static let subscriptName = "subscript"
    /// What the funnel calls the reason of a function whose key the index
    /// results list no record of.
    static let noReasonStored = "no reason stored"

    /// The signal over `inputs`; nil when the snapshot holds no index
    /// results.
    static func compute(_ inputs: SignalInputs) -> SignalComputation? {
        guard let index = inputs.snapshot.index?.report else {
            return nil
        }
        let judged = judged(inputs, index: index)
        let payloads = FunctionPayloads(inputs.snapshot)
        let scored = judged.filter { $0.verdict == .listed }.map { entry in
            item(entry.row, references: entry.references, payloads: payloads)
        }
        let tally = Tally(judged.map(\.verdict))
        let testOnlyTargets = Set(judged.filter { $0.verdict == .excluded(.testOnlyTarget) }.map(\.row.module))
        // A test the configuration excludes from the scan is still in the index.
        let hasTests = inputs.snapshot.hasTests || judged.contains { ($0.references?.tests ?? 0) > 0 }
        return SignalComputation(
            rule: rule + "; " + funnel(tally, testOnlyTargets: testOnlyTargets),
            candidates: tally.pool,
            scored: scored,
            unjudged: unjudged(tally, testOnlyTargets: testOnlyTargets, hasTests: hasTests)
        )
    }

    /// Why no function can be listed: the package has no tests, the index
    /// has none of its production functions, or `testOnlyTargets` hold
    /// every one that could have been judged, as in a package with one
    /// library and no products.
    private static func unjudged(_ tally: Tally, testOnlyTargets: Set<String>, hasTests: Bool) -> String? {
        guard hasTests else {
            return SignalComputation.noTests
        }
        if tally.pool > 0, tally.withUSR == 0 {
            return "none of the production functions (\(tally.pool)) has a USR in the index"
        }
        let leftOut = tally.count(.testOnlyTarget)
        return tally.candidates == 0 && leftOut > 0
            ? "every production function it could judge (\(leftOut)) is in a target only test targets depend on "
                + "(\(TestOnlyTargets.list(testOnlyTargets)))"
            : nil
    }

    /// The pool of `inputs`, each function with what the signal decides of
    /// it by `index`, the snapshot's index results, in the snapshot's
    /// order.
    static func judged(_ inputs: SignalInputs, index: IndexReport) -> [Judged] {
        let usrs = Dictionary(index.records.map { ($0.key, $0) }) { first, _ in first }
        let library = Set(index.libraryModules)
        let testOnlyTargets = inputs.snapshot.testOnlyTargets
        let executables = inputs.snapshot.executableTargets
        let parents = Dictionary(inputs.snapshot.functions.map { ($0.key, $0.parentKey) }) { first, _ in first }
        return ProductionFunctions(inputs.snapshot).rows.map { row in
            guard let record = usrs[row.key], record.usr != nil else {
                return Judged(row: row, verdict: .withoutUSR(usrs[row.key]?.reason), references: nil)
            }
            let references = record.coupling?.references
            let excluded = exclusion(
                of: row,
                record: record,
                library: library,
                testOnlyTargets: testOnlyTargets,
                executables: executables
            )
            if let excluded {
                return Judged(row: row, verdict: .excluded(excluded), references: references)
            }
            let tests = references?.tests ?? 0
            let production = (references?.sameModule ?? 0) + (references?.otherModules ?? 0)
            let unused: Verdict = isInside(row, parents: parents) ? .local : .unreferenced
            let verdict: Verdict = production > 0 ? .production : tests > 0 ? .listed : unused
            return Judged(row: row, verdict: verdict, references: references)
        }
    }

    /// Whether `row` is inside another record that isn't its own
    /// subscript, with `parents` each record's parent, by key. A
    /// subscript's explicit accessors, which are named `subscript`, are
    /// where the subscript is.
    private static func isInside(_ row: FunctionRow, parents: [String: String?]) -> Bool {
        guard row.kind == .accessor, row.name == subscriptName, let subscriptKey = row.parentKey else {
            return row.parentKey != nil
        }
        return parents[subscriptKey].flatMap(\.self) != nil
    }

    /// The funnel from the production functions to the listed ones, each
    /// part summing to its whole, with `testOnlyTargets` the targets only
    /// test targets depend on that functions were counted out for.
    static func funnel(_ tally: Tally, testOnlyTargets: Set<String>) -> String {
        let withUSR = tally.withUSR
        let candidates = tally.candidates
        return "\(tally.pool) production functions = \(tally.withoutUSR) without a USR\(byReason(tally)) + "
            + "\(withUSR) with one; "
            + "\(withUSR) = \(tally.count(.publicAPI)) public API of a library product + "
            + "\(TestOnlyTargets.term(tally.count(.testOnlyTarget), names: testOnlyTargets)) + "
            + "\(tally.count(.witness)) witnesses or overrides + \(tally.count(.objc)) @objc + "
            + "\(tally.count(.entryPoint)) entry points + \(tally.count(.deinitializer)) deinitializers + "
            + "\(candidates) candidates; \(candidates) = \(tally.listed) listed + \(tally.production) with a "
            + "production reference + \(tally.local) local functions only the code around them can use + "
            + "\(tally.unreferenced) with no reference from other code (not listed: fan-in 0 isn't dead, PRD §7.6a)"
    }

    /// The functions without a primary USR by reason, in parentheses, in
    /// `USRReason`'s order with the stored reason missing last; nothing
    /// when every function has one.
    static func byReason(_ tally: Tally) -> String {
        let reasons: [USRReason?] = USRReason.allCases + [nil]
        let parts = reasons.compactMap { reason -> String? in
            let count = tally.count(reason)
            return count > 0 ? "\(count) \(reason?.text ?? noReasonStored)" : nil
        }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }

    /// The first exclusion that applies to `row`, whose index facts, with a
    /// primary USR, are `record`, with `library` the library-product
    /// targets, `testOnlyTargets` those only test targets depend on and
    /// `executables` the executable ones; nil for a candidate.
    private static func exclusion(
        of row: FunctionRow,
        record: IndexRecordUSR,
        library: Set<String>,
        testOnlyTargets: Set<String>,
        executables: Set<String>
    ) -> Exclusion? {
        if let access = row.access, libraryAccess.contains(access), library.contains(row.module) {
            return .publicAPI
        }
        if testOnlyTargets.contains(row.module) {
            return .testOnlyTarget
        }
        if record.coupling?.witness == true {
            return .witness
        }
        if record.usr?.hasPrefix(objcPrefix) == true {
            return .objc
        }
        if isEntryPoint(row, executables: executables) {
            return .entryPoint
        }
        if row.kind == .deinitializer {
            return .deinitializer
        }
        return nil
    }

    /// Whether `row` is a parameterless `static func main()` in one of
    /// `executables`: its key's last segment, before any collision
    /// suffix, holds that declaration between spaces or the ends.
    static func isEntryPoint(_ row: FunctionRow, executables: Set<String>) -> Bool {
        guard row.kind == .function, row.name == "main", (row.parameterCount ?? 0) == 0,
              executables.contains(row.module) else {
            return false
        }
        var declaration = Substring(row.key)
        if let separator = declaration.range(of: keySeparator, options: .backwards) {
            declaration = declaration[separator.upperBound...]
        }
        if let suffix = declaration.range(of: suffixSeparator) {
            declaration = declaration[..<suffix.lowerBound]
        }
        return " \(declaration) ".contains(" \(entryPoint) ")
    }

    /// The item for `row`, referenced only from tests by `references`.
    private static func item(
        _ row: FunctionRow,
        references: IndexReferences?,
        payloads: FunctionPayloads
    ) -> SignalScore {
        let tests = references?.tests ?? 0
        let draft = SignalItem.Draft(
            subject: row.key,
            file: row.file,
            line: row.startLine,
            coverage: payloads.coverage(of: row),
            mutation: payloads.mutation(of: row),
            references: SignalItem.References(
                tests: tests,
                testReferrers: references?.testReferrers ?? [],
                module: row.module
            )
        )
        return SignalScore(draft, score: Double(tests))
    }
}
