import Gherkin
@testable import SwiftStatsCore

/// Dead but tested (PRD §8).
extension StatsSteps {
    /// The column of the When step's table.
    enum UnusedFunctionColumn: String, CaseIterable {
        /// The function's key.
        case function
    }

    /// The columns of `Then the report judges the unused functions:`.
    enum DeletionColumn: String, CaseIterable {
        /// The function's key.
        case function
        /// Whether the report lists it, to delete with its tests.
        case delete = "delete with its tests"
    }

    /// Defines the steps about functions to delete with their tests.
    static func defineDeadButTestedSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define(
            "production code uses none of these functions, and tests kill a mutant in each:"
        ) { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: UnusedFunctionColumn.self)
            let keys = try includedRows(of: table).flatMap(\.self)
            world.deadButTested = try await world.findDeadButTested(keys)
            world.leftOut = world.deadButTested?.leftOut
        }
        try registry.define("the report judges the unused functions:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: DeletionColumn.self)
            let found = try world.require(world.deadButTested)
            if let reason = found.leftOut {
                throw StepFailure("The report leaves the list out: \(reason)")
            }
            try expectEqual(
                rows: found.functions.map { function in
                    columns.map { $0 == .function ? function.key : function.isListed ? "yes" : "no" }
                },
                try includedRows(of: table),
                what: "The unused functions",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// What a When step found of the unused functions tests run.
    struct DeadButTestedFunctions {
        /// The unused functions, in the order the scenario gives.
        let functions: [UnusedFunction]
        /// Why the report leaves the list out; nil when it doesn't.
        let leftOut: String?
    }

    /// A function no production code uses.
    struct UnusedFunction {
        /// Its key.
        let key: String
        /// Whether the report lists it.
        let isListed: Bool
    }

    /// When the mutation run started.
    private static let started = "2026-01-01T00:00:00.000Z"

    /// `scanned` with outskirts listing the functions `keys` as unused by
    /// production code, and SwiftMutator a killed mutant in each.
    private static func attach(_ keys: [String], to scanned: ScannedSnapshot) throws -> ScannedSnapshot {
        let records = try keys.map { key in
            guard let record = scanned.report.records.first(where: { $0.key == key }) else {
                let known = scanned.report.records.map(\.key).joined(separator: ", ")
                throw StepFailure("No function is named \(key). There are: \(known)")
            }
            return record
        }
        let (periphery, dead) = ran(PeripheryAdapter.name, options: [])
        let (mutator, mutated) = ran(MutationAdapter.name, options: ["map: " + MutationMapper.rule])
        let mutation = MutationReport(
            collectedAt: started,
            complete: true,
            listsNotCovered: true,
            mode: .full,
            base: nil,
            files: scanned.report.files.map { file in
                MutationFile(path: file.path, sha256: file.sha256, disposition: .tested, changedTest: false, run: 0)
            },
            runs: [mutationRun(mutants: keys.count)],
            suspectTests: [],
            mutants: records.map(killedMutant)
        )
        return ScannedSnapshot(
            info: scanned.info.with(run: periphery).with(run: mutator),
            report: scanned.report
                .with(deadCode: DeadCodeRows.normalized(deadCode(records)), status: dead)
                .with(mutation: MutationRows.normalized(mutation), status: mutated, warnings: [])
        )
    }

    /// The run and status of the collector `name`, which ran.
    private static func ran(_ name: String, options: [String]) -> (run: CollectorRunInfo, status: CollectorStatus) {
        let run = CollectorRunInfo(
            name: name,
            state: .ran,
            reason: nil,
            version: "1.0.0",
            identity: "specs",
            identityLabel: nil,
            options: options,
            durationMilliseconds: 0
        )
        return (run, run.status)
    }

    /// outskirts' results listing `records` as unused by production code.
    private static func deadCode(_ records: [FunctionRecord]) -> DeadCodeReport {
        let numbered = zip(1..., records)
        return DeadCodeReport(
            version: PeripheryAdapter.checkedVersion,
            runs: [],
            declarations: numbered.map { ordinal, record in
                DeadCodeDeclaration(
                    run: .production,
                    ordinal: ordinal,
                    hint: DeadCodeMapper.unusedHint,
                    hintText: nil,
                    kind: "function.free",
                    name: record.name,
                    accessibility: "public",
                    attributes: [],
                    modifiers: [],
                    ids: [],
                    modules: [record.module],
                    entryClass: .production,
                    file: record.file,
                    line: record.range.start.line,
                    column: record.range.start.column,
                    place: .function,
                    owner: record.key,
                    module: record.module,
                    strippedLines: record.strippedLines
                )
            },
            records: numbered.map { ordinal, record in
                DeadCodeRecord(key: record.key, run: .production, declaration: ordinal, via: .location)
            },
            dropped: [:],
            deadLines: [:]
        )
    }

    /// The one mutation run, with coverage on.
    private static func mutationRun(mutants: Int) -> MutationRunRecord {
        MutationRunRecord(
            ordinal: 0,
            identity: "specs",
            version: "1.0.0",
            startedAt: started,
            endedAt: started,
            endReason: "finished",
            commit: nil,
            dirty: false,
            mode: .full,
            sessions: 1,
            since: nil,
            carriedFrom: nil,
            resultsFile: "results.jsonl",
            resultsSHA256: "0",
            formatVersions: [1],
            operators: ["RelationalOperatorReplacement"],
            skipCoverage: false,
            listsNotCovered: true,
            workers: 1,
            timeoutSeconds: nil,
            stopsAtFirstFailure: true,
            suspectsJudged: JSONFlag(true),
            mutantsDiscovered: mutants,
            mutantsDropped: nil,
            controlRuns: 1,
            controlFailures: 0,
            toolchain: nil,
            testExecutableSHA256: nil,
            sdkEnvironment: nil
        )
    }

    /// A mutant at the start of `record` that a test killed.
    private static func killedMutant(in record: FunctionRecord) -> Mutant {
        Mutant(
            path: record.file,
            line: record.range.start.line,
            column: record.range.start.column,
            occurrence: 0,
            operatorID: "RelationalOperatorReplacement",
            anchor: record.range.start,
            verdict: .killed,
            outcome: "failed",
            activated: nil,
            endedBy: "exited",
            exitStatus: nil,
            killedBy: ["a test"],
            killedByComplete: nil,
            failedTestCount: 1,
            suspectOnly: JSONFlag(false),
            fileSHA256: "0",
            before: ">",
            after: ">=",
            description: "replaced > with >=",
            run: 0,
            session: 1,
            durationSeconds: nil,
            carried: false,
            reused: false,
            rerun: nil,
            place: .record,
            owner: record.key,
            reason: nil
        )
    }

    /// What the report on the scenario's files says of the functions
    /// `keys`, which no production code uses and in which tests kill a
    /// mutant each.
    func findDeadButTested(_ keys: [String]) async throws -> DeadButTestedFunctions {
        let snapshot = try await indexedWithApp { try Self.attach(keys, to: $0) }
        let signal = SignalEngine.signals(of: SignalInputs(snapshot: snapshot), thresholds: SignalThresholds())
            .first { $0.name == .deadButTested }
        guard let signal else {
            throw StepFailure("The report has no such list.")
        }
        let listed = Set(signal.items.map(\.subject))
        try expect(listed.isSubset(of: keys), "The report lists other functions: \(listed.sorted())")
        return DeadButTestedFunctions(
            functions: keys.map { UnusedFunction(key: $0, isListed: listed.contains($0)) },
            leftOut: signal.leftOut
        )
    }
}
