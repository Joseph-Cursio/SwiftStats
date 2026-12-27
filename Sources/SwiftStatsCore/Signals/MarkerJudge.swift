//
//  MarkerJudge.swift
//  SwiftStatsCore
//
//  Judges risk markers by coverage (PRD §8, M5, risky + untested), taking
//  the first case that applies:
//  1. no coverage data: the marker's function has none, or its line is in
//     an inactive `#if` branch;
//  2. a race marker on a type: tested when one of its functions or lazy
//     getters, or a closure it keeps, ran, leaving out what building and releasing an instance
//     runs (initialisers, deinitialisers, stored properties' initial
//     values); a type with nothing else to run is tested when those ran;
//     else untested, or no coverage data when nothing of it has any;
//  3. a mapped line whose own count doesn't settle its crash markers: what
//     the regions holding them say (`CoverageMarkerLines`), one that no
//     region holds as on an unmapped line, and one that may not have run
//     though its region did as tested, unsure;
//  4. any other line in a function that has data and ran nothing: untested;
//     a mapped line: its count, 0 untested, above 0 tested, unsure when it
//     ran in part or the count is saturated, which is no real one;
//  5. otherwise no coverage data, by reason (a signature in a function that
//     ran, a stored property without an initialiser, a global).
//  It also says which markers lie in production code outside generated
//  files, and what coverage a subject has.
//

/// Judges risk markers against a snapshot's coverage.
struct MarkerJudge {
    /// The production function rows outside generated files.
    private let functions: ProductionFunctions
    /// Each record's coverage, by key.
    private let records: [String: CoverageRecord]
    /// Each file's line data.
    private let lines: CoverageLines
    /// The production rows of each type, by owner.
    private let members: [String: [FunctionRow]]
    /// The coverage attached to each type and file, by target and owner.
    private let attachments: [RiskSubject: [CoverageAttachment]]
    /// The modules with test code: test targets' modules.
    private let testModules: Set<String>
    /// The directories of test targets' functions, each with the
    /// directories above it that hold no production function.
    private let testDirectories: Set<String>
    /// The generated files.
    private let generatedFiles: Set<String>
    /// The files the export holds line data for.
    private let keptFiles: [String]
    /// Whether the coverage says which code ran on a line and which only
    /// using a type runs; none collected before issue 65 does.
    private let saysMarkers: Bool

    /// A judge of `snapshot`'s markers by `coverage`.
    init(_ snapshot: StoredSnapshot, coverage: CoverageReport) {
        functions = ProductionFunctions(snapshot)
        records = Dictionary(coverage.records.map { ($0.key, $0) }) { first, _ in first }
        lines = CoverageLines(coverage)
        let production = snapshot.functions.filter { $0.role == .production }
        members = Dictionary(grouping: production.compactMap { row in
            TypeOwner.of(module: row.module, typePath: row.typePath, typeFile: row.typeFile).map { ($0, row) }
        }, by: \.0).mapValues { $0.map(\.1) }
        attachments = Dictionary(grouping: coverage.attachments) { attachment in
            RiskSubject(target: attachment.attachedTo, name: attachment.owner)
        }
        let tests = snapshot.functions.filter { $0.role != .production }
        testModules = Set(tests.map(\.module))
        testDirectories = Self.testDirectories(tests: tests, production: production)
        // The scan's own rows say which files are generated now; coverage
        // carried from an earlier scan says it of files with no function.
        let scannedFiles = Set(snapshot.functions.map(\.file))
        generatedFiles = Set(snapshot.functions.filter { $0.facts?.generated == true }.map(\.file))
            .union(coverage.files.filter(\.generated).map(\.file).filter { scannedFiles.contains($0) == false })
        keptFiles = coverage.files.map(\.file)
        saysMarkers = Self.saysMarkers(snapshot)
    }

    /// Whether `snapshot`'s coverage was mapped by a rule that says which
    /// crash markers ran (issue 65).
    static func saysMarkers(_ snapshot: StoredSnapshot) -> Bool {
        coverageOptions(snapshot).contains { $0.contains(CoverageMapper.markerRule) }
    }

    /// Whether `snapshot`'s coverage was mapped by the rule this build maps
    /// by.
    static func judgesAsNow(_ snapshot: StoredSnapshot) -> Bool {
        coverageOptions(snapshot).contains("map: " + CoverageMapper.rule)
    }

    /// The options `snapshot`'s coverage was collected with.
    private static func coverageOptions(_ snapshot: StoredSnapshot) -> [String] {
        snapshot.info.collectors.filter { $0.name == CoverageAdapter.name }.flatMap(\.options)
    }

    /// The directory of the file at `path`, relative to the package root;
    /// empty at the root.
    private static func directory(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else {
            return ""
        }
        return String(path[..<slash])
    }

    /// The directories of the `tests` rows' files, each with the
    /// directories above it up to the first that holds a `production`
    /// row's file, at any depth: a test target's directory and those above
    /// it, though only its subdirectories hold functions.
    private static func testDirectories(tests: [FunctionRow], production: [FunctionRow]) -> Set<String> {
        var productionDirectories: Set<String> = []
        for row in production {
            var directory = Self.directory(of: row.file)
            while productionDirectories.insert(directory).inserted, directory.isEmpty == false {
                directory = Self.directory(of: directory)
            }
        }
        var directories: Set<String> = []
        for row in tests {
            var directory = Self.directory(of: row.file)
            while productionDirectories.contains(directory) == false, directories.insert(directory).inserted {
                guard directory.isEmpty == false else {
                    break
                }
                directory = Self.directory(of: directory)
            }
        }
        return directories
    }

    /// The sum of `tallies`; nil for none.
    private static func sum(_ tallies: [CoverageTally]) -> CoverageTally? {
        guard tallies.isEmpty == false else {
            return nil
        }
        return CoverageTally(
            covered: tallies.reduce(0) { $0 + $1.covered },
            total: tallies.reduce(0) { $0 + $1.total }
        )
    }

    /// Whether the finding location `row` lies in production code outside
    /// generated files. The store keeps no targets or files, so a type or
    /// a file is production when it is outside the test directories (the
    /// directories of test targets' functions and those above them that
    /// hold no production function), and a type also when its module has
    /// no test code; a file holding no function and no coverage is taken
    /// as not generated.
    /// A test target holding no function at all passes as production.
    func isProduction(_ row: FindingRow) -> Bool {
        guard generatedFiles.contains(row.file) == false else {
            return false
        }
        switch row.attachedTo {
        case .function:
            return row.owner.flatMap(functions.row(key:)) != nil

        case .type:
            let module = row.owner?.components(separatedBy: "::").first
            return module.map { testModules.contains($0) == false } == true && isTestFile(row.file) == false

        case .file:
            return isTestFile(row.file) == false

        case .unscanned:
            return false
        }
    }

    /// The verdict on `marker`, by the first case that applies.
    func verdict(_ marker: RiskMarker) -> MarkerVerdict {
        guard let line = marker.line else {
            return .noData(MarkerVerdict.noLine)
        }
        let record = marker.attachedTo == .function ? marker.owner.flatMap { records[$0] } : nil
        if marker.attachedTo == .function, record?.regions == nil {
            return .noData(MarkerVerdict.functionWithoutData)
        }
        if lines.isSkipped(marker.file, line: line) {
            return .noData(MarkerVerdict.inactive)
        }
        if marker.isRace, marker.attachedTo == .type {
            return typeVerdict(marker.subject)
        }
        let ranNothing = record?.regions.map { $0.covered == 0 } == true
        let uncounted = ranNothing ? .untested : verdictWithoutRegion(marker)
        guard let run = lines.run(marker.file, line: line) else {
            return uncounted
        }
        if marker.isRace == false, let known = lines.markers(marker.file, line: line, rule: marker.rule) {
            return verdict(marker, known: known, uncounted: uncounted)
        }
        let isSettled = run.partlyRun == false && CoverageCount.isSaturated(run.count) == false
        return ranNothing || run.ran == false ? .untested : .tested(partlyRun: isSettled == false)
    }

    /// The verdict on `marker`, which no code region holds, in a function
    /// that ran or outside functions.
    private func verdictWithoutRegion(_ marker: RiskMarker) -> MarkerVerdict {
        if marker.attachedTo == .function {
            return .noData(MarkerVerdict.signature)
        }
        return .noData(lines.holds(marker.file) ? MarkerVerdict.declaration : MarkerVerdict.fileWithoutData)
    }

    /// The verdict on `marker`, of whose line coverage says `known`, and
    /// `uncounted` of those no region holds. SwiftProjectLint doesn't say
    /// which of the markers on a line it means, so as many of its findings
    /// get each verdict as the line has; when it reports another number of
    /// them, all are unsure unless every marker there has one verdict.
    private func verdict(
        _ marker: RiskMarker,
        known: CoverageMarkerLine,
        uncounted: MarkerVerdict
    ) -> MarkerVerdict {
        let ran = known.total - known.unrun - known.uncounted - known.unsure
        let unsure = MarkerVerdict.tested(partlyRun: true)
        let verdicts = Array(repeating: MarkerVerdict.untested, count: known.unrun)
            + Array(repeating: uncounted, count: known.uncounted)
            + Array(repeating: unsure, count: known.unsure)
            + Array(repeating: .tested(partlyRun: false), count: max(ran, 0))
        guard marker.sharing == verdicts.count else {
            return Set(verdicts).count == 1 ? verdicts[0] : unsure
        }
        return verdicts[marker.ordinal]
    }

    /// The coverage of `subject`: a function's own; the sum over a type's
    /// functions with data and its attachments; or what is attached to a file.
    func coverage(of subject: RiskSubject) -> SignalItem.Coverage {
        var lineTallies: [CoverageTally] = []
        var regionTallies: [CoverageTally] = []
        var inStartedPrograms: CoverageProgramRun?
        switch subject.target {
        case .function:
            let record = records[subject.name]
            return SignalItem.Coverage(
                lines: record?.lines,
                regions: record?.regions,
                inStartedPrograms: record?.inStartedPrograms
            )

        case .type:
            for row in members[subject.name] ?? [] {
                inStartedPrograms = inStartedPrograms ?? records[row.key]?.inStartedPrograms
                if let record = records[row.key], let recordLines = record.lines, let regions = record.regions {
                    lineTallies.append(recordLines)
                    regionTallies.append(regions)
                }
            }

        case .file, .unscanned:
            break
        }
        for attachment in attachments[subject] ?? [] {
            lineTallies.append(attachment.lines)
            regionTallies.append(attachment.regions)
        }
        return SignalItem.Coverage(
            lines: Self.sum(lineTallies),
            regions: Self.sum(regionTallies),
            inStartedPrograms: inStartedPrograms
        )
    }

    /// The types with coverage data: those with a production function that
    /// has data, outside generated files, or with coverage attached there,
    /// unless all their production functions lie in generated files.
    /// Coverage collected before issue 65 doesn't say where it is attached,
    /// so there a type with no function is counted wherever it is declared.
    func typesWithData() -> Set<String> {
        var types: Set<String> = []
        for (subject, attached) in attachments where subject.target == .type {
            if attached.contains(where: { $0.generated == false }), isGenerated(type: subject.name) == false {
                types.insert(subject.name)
            }
        }
        for (owner, rows) in members where rows.contains(where: hasData) {
            types.insert(owner)
        }
        return types
    }

    /// The files outside generated ones that the export holds line data for.
    func filesWithData() -> [String] {
        keptFiles.filter { generatedFiles.contains($0) == false }
    }

    /// Whether `row` is production code outside generated files with
    /// coverage data.
    func hasData(_ row: FunctionRow) -> Bool {
        functions.row(key: row.key) != nil && records[row.key]?.regions != nil
    }

    /// Whether every production function of the type `owner` lies in a
    /// generated file; false for a type with none.
    private func isGenerated(type owner: String) -> Bool {
        guard let rows = members[owner], rows.isEmpty == false else {
            return false
        }
        return rows.allSatisfy { generatedFiles.contains($0.file) }
    }

    /// Whether the file at `path` lies in a test directory or below one.
    private func isTestFile(_ path: String) -> Bool {
        var directory = Self.directory(of: path)
        while directory.isEmpty == false {
            if testDirectories.contains(directory) {
                return true
            }
            directory = Self.directory(of: directory)
        }
        return testDirectories.contains("")
    }

    /// The verdict on a race marker on the type `subject`. Building an
    /// instance runs an initialiser and the stored properties' initial
    /// values and, when it is released, the deinitialiser, so these clear
    /// it only when the type has nothing else that could run.
    private func typeVerdict(_ subject: RiskSubject) -> MarkerVerdict {
        let rows = members[subject.name] ?? []
        let building = rows.filter { $0.kind == .initializer || $0.kind == .deinitializer }
        let using = rows.filter { $0.kind != .initializer && $0.kind != .deinitializer }
        let attached = attachments[subject] ?? []
        let onUse = attached.compactMap(\.onUse)
        let used = regions(of: using) + onUse
        if used.contains(where: { $0.covered > 0 }) {
            return .tested(partlyRun: false)
        }
        // Coverage collected before issue 65 doesn't say what of the
        // attached code building an instance runs, nor whether there is a
        // lazy getter that didn't run.
        let built = regions(of: building) + (saysMarkers ? attached.map(\.regions) : [])
        guard (used + built).contains(where: { $0.total > 0 }) else {
            return .noData(MarkerVerdict.typeWithoutData)
        }
        let hasOnlyBuilding = saysMarkers && using.isEmpty && onUse.allSatisfy { $0.total == 0 }
        return hasOnlyBuilding && built.contains { $0.covered > 0 } ? .tested(partlyRun: false) : .untested
    }

    /// The region tallies of those of `rows` with coverage data.
    private func regions(of rows: [FunctionRow]) -> [CoverageTally] {
        rows.compactMap { records[$0.key]?.regions }
    }
}
