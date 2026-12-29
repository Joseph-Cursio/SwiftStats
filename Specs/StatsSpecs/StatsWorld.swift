import Foundation
import Gherkin
@testable import SwiftStatsCore

/// What one scenario has set up and found. Each scenario gets its own, and
/// nothing in it is shared, so scenarios can run in parallel.
final class StatsWorld {
    /// A Swift file a scenario wrote.
    struct SwiftFile {
        /// Its path from the package's root.
        let path: String
        /// The target it belongs to.
        let module: String
        /// Its source text.
        let source: String
        /// The file it is a link to, by path from the package's root; nil
        /// when it is no link.
        var link: String?
    }

    /// What reading `.swiftstats.yml` came to.
    enum ConfigurationReading {
        /// It was read.
        case read(SwiftStatsConfiguration)
        /// It was refused, for this reason, which names the key.
        case refused(String)
    }

    /// The functions a When step collected.
    struct Functions {
        /// Their records, in the order of the files.
        let records: [FunctionRecord]

        /// Their keys.
        var keys: [String] {
            records.map(\.key)
        }
    }

    /// What a When step judged the scenario's commits to be.
    struct Judgements {
        /// Each commit's, in the order written.
        let facts: [CommitFacts]
    }

    /// What a When step left in the build directory.
    struct ClearedBuild {
        /// Every file's path from it, sorted.
        let files: [String]
    }

    /// What a When step's backfill did.
    struct Backfill {
        /// Its step for each commit, oldest first.
        let steps: [BackfillStep]
    }

    /// The name errors give the scenario's configuration.
    private static let configurationPath = SwiftStatsConfiguration.fileName

    /// The files `Given the file … of module …:` wrote, in the order written.
    var files: [SwiftFile] = []
    /// The text `Given the configuration:` wrote.
    var configurationText: String?
    /// What `When SwiftStats reads the configuration` found.
    var configuration: ConfigurationReading?
    /// The commits `Given the commits:` wrote, newest first.
    var commits: [HistoryCommit] = []
    /// What `Given .git-blame-ignore-revs holds:` wrote.
    var ignoreRevs: Data?
    /// The repository `Given the commits, oldest first, that each change
    /// total():` made, removed with the scenario.
    var historyStory: HistoryStory?
    /// The package `Given the package … depends on …, in the repository …`
    /// made, removed with the scenario.
    var folderStory: FolderStory?
    /// The packages `Given the packages:` made, removed with the scenario.
    var leftOutStory: LeftOutStory?
    /// The package `swiftstats` is run on in a terminal.
    var packageStory: PackageStory?
    /// The files `Given the file … of no target:` wrote, by path.
    var untargetedFiles: [String: String] = [:]
    /// The package's `.swiftlint.yml`.
    var lintConfiguration: String?
    /// The module `Given only test targets depend on module …` named.
    var testOnlyModule: String?
    /// The build's standard error.
    var standardError: String?
    /// The build's standard output, its task log.
    var taskLog: String?
    /// The package `Given the package … with the targets:` described.
    var package: DescribedPackage?
    /// The packages `Given the local packages it depends on:` listed.
    var localPackages: [NestedPackages.Package] = []
    /// The folders of those that only another of them depends on.
    var indirectPackages: Set<String> = []
    /// The build directory `Given the last scan's build directory holds:`
    /// made, removed with the scenario.
    var buildDirectory: URL?

    /// The clone `Given SwiftCloneDetector finds a … clone at:` gave.
    var clone: FoundClone?
    /// The commits after the first, oldest first, each with every file.
    var laterCommits: [CloneStory.Version] = []
    /// The time limit SwiftMutator gives the first commit's mutant when it
    /// is told none, in seconds.
    var firstTimeLimit: Double?
    /// The one it gives the last commit's mutant.
    var lastTimeLimit: Double?
    /// How long the tests of the last commit's mutant take, in seconds.
    var lastMutantSeconds: Double?
    /// What the Given steps say of an interrupted mutation run and its
    /// resume.
    var resumeLimits = ResumeStory.Limits()
    /// The repositories inside the package, and what isn't committed.
    var copyContents = MutationCopyStory.Contents()
    /// The markers `Given SwiftProjectLint finds:` gave.
    var riskFindings: [CoveredRun.Finding] = []
    /// What the program `Given the tests start a program that runs:` gave
    /// runs.
    var startedProgram: String?
    /// The test targets `Given the package's test targets:` listed.
    var testTargets: [String] = []
    /// What XCTest printed while coverage was measured.
    var xctestOutput: String?
    /// The events Swift Testing wrote then, a JSON object on each line.
    var swiftTestingEvents: String?
    /// The scan an earlier Given step started, removed with the scenario.
    var firstScan: KilledScanStory?

    /// The functions `When SwiftStats collects the functions` found.
    var functions: Functions?
    /// What each commit was judged to be, in the order written.
    var judgements: Judgements?
    /// The history of the repository's package.
    var history: HistoryReport?
    /// What the report says of functions whose tests don't keep up.
    var laggingTests: SignalResult?
    /// What scanning one of the scenario's packages printed.
    var scanned: LeftOutStory.Printed?
    /// What the last command run in a terminal did.
    var run: BuiltTool.Run?
    /// What a scan listed of SwiftLint's findings.
    var lintFindings: LintFindings?
    /// The diff of the repository's first commit with its last.
    var diff: SnapshotDiffReport?
    /// What a backfill made of each of the repository's commits.
    var backfill: Backfill?
    /// What the build's output held.
    var buildOutput: BuildOutput?
    /// The build directory once it was cleared.
    var clearedBuild: ClearedBuild?
    /// The Sitrep-compatible counts.
    var counts: SitrepReport?
    /// The public functions and their tests, by key; empty until they are
    /// linked.
    var linkedTests: [LinkedFunction] = []
    /// The functions and the property tests that check them, by key; empty
    /// until they are looked for.
    var propertyTests: [PropertyCheckedFunction] = []
    /// The clones whose copies diverged since the first commit.
    var divergentClones: DivergentCopies?
    /// What became of the last commit's mutant.
    var lastMutant: MutationVerdict?
    /// What the resumed mutation run reports.
    var resumedRun: ResumeStory.Outcome?
    /// What the package's mutation run was given.
    var testedCopy: MutationCopyStory.Outcome?
    /// Why the scan after a mutation run is refused; `.some(nil)` when it
    /// isn't.
    var nextScanRefusal: String??
    /// The risk markers and what the coverage says of them.
    var riskMarkers: JudgedMarkers?
    /// The functions and what ran them.
    var coveredFunctions: CoveredFunctions?
    /// What the report says of the coverage run whose tests failed.
    var coverageReason: String?
    /// The functions and what uses them.
    var testOnly: TestOnlyFunctions?
    /// The functions no production code uses and what the report makes of
    /// them.
    var deadButTested: DeadButTestedFunctions?
    /// Why the report leaves out the list a When step looked for; nil when
    /// it doesn't.
    var leftOut: String?
    /// The modules whose public code counts as used.
    var modulesInUse: ModulesInUse?
    /// The warning on the unused code outskirts finds; `.some(nil)` when
    /// there is none.
    var unusedCodeWarning: String??
    /// What outskirts lists as unused, and what the report leaves out of
    /// that.
    var unusedCode: JudgedCode?
    /// The unused declarations the report lists.
    var unusedDeclarations: ListedDeclarations?
    /// The types each type depends on.
    var typeDependencies: TypeDependencies?
    /// What the report makes of the scan before the last file was written.
    var report: WorkingTreeStory.Report?
    /// What became of the step the scan after the first one asked for.
    var secondScan: KilledScanStory.Outcome?

    /// The configuration's reading; the default configuration when the
    /// scenario wrote none.
    func readConfiguration() throws -> ConfigurationReading {
        guard let configurationText else {
            return .read(SwiftStatsConfiguration())
        }
        do {
            return .read(try SwiftStatsConfiguration.parse(configurationText, path: Self.configurationPath))
        } catch let ScanError.configurationInvalid(_, reason) {
            return .refused(reason)
        }
    }

    /// Keeps `value` at `keyPath`. A second value would silently take the
    /// first one's place, so it fails.
    func keep<Value>(_ value: Value, at keyPath: ReferenceWritableKeyPath<StatsWorld, Value?>) throws {
        try expectFirst(self[keyPath: keyPath] == nil)
        self[keyPath: keyPath] = value
    }

    /// Fails unless `isFirst`: a scenario says it a second time.
    func expectFirst(_ isFirst: Bool) throws {
        try expect(isFirst, "A scenario says this once, and this is the second time.")
    }

    /// `found`, or a failure saying that no When step came before.
    func require<Found>(_ found: Found?) throws -> Found {
        guard let found else {
            throw StepFailure("Nothing to check yet: the When step this needs comes before it.")
        }
        return found
    }

    deinit {
        firstScan?.remove()
        historyStory?.remove()
        folderStory?.remove()
        leftOutStory?.remove()
        if let buildDirectory {
            try? FileManager.default.removeItem(at: buildDirectory)
        }
    }
}
