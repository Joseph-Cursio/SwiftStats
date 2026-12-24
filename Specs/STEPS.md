# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (code, commits, a configuration file, a report's values), never how SwiftStats is built. What a scan leaves in the package's `.swiftstats` folder counts as something a user sees.

The step definitions are in `StatsSpecs/StatsSteps.swift` and its extensions, one per area, exactly the phrases below: a test compares the two, and another fails for a phrase no feature uses. The state a scenario builds up is in `StatsSpecs/StatsWorld.swift`. `StatsSpecs/StatsStepsTests.swift` and its extensions run each Then against a scenario that says something false, so a check that stopped checking would fail there. The steps need `@testable import SwiftStatsCore`, since most of what they call is internal. Each scenario gets a world of its own, so scenarios run in parallel. None runs a package build. The two that start with `Given a scan`, and `When SwiftStats scans the package again with --{word}`, run the built `swiftstats`, since only a real process can be killed, on a package in a temporary folder, with a stand-in for the toolchain whose build only waits. These steps write to the disk, each in a temporary folder removed with the scenario: `Given the last scan's build directory holds:`, the two that link tests to functions, `When SwiftStats looks for functions that only tests use`, `When SwiftStats judges the risk markers once tests have run:`, `When SwiftStats compares the clones with the first commit's` and `When SwiftStats runs the mutations of what changed since the first commit`. The last two run git. Those whose row below says "Needs Xcode" run the Swift compiler, since only it knows which function a call means, or what ran.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous. In a table, `\n` is a line break and `\|` a bar.

## Given

A scenario can write several Swift files, and says each of the others once: a second one fails.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the file {word} of module {word}:` and a `"""swift` doc string | A Swift file of the package, at that path in that target. A line break is added at its end. Code that doesn't parse fails the step, as the parser would repair it and SwiftStats would measure the repaired code. | Kept for the When step; `SourceDecoding.parse` must find no error. |
| `Given the configuration:` and a `"""yaml` doc string | The package's `.swiftstats.yml`. Without this step the configuration is the default one. | Kept for the When step. |
| `Given the commits:` and a table whose first column is `subject`, then any of `body`, `hash` and `files` | Commits, newest first. `body` is the message after the subject, and empty when left out; a line break is added at its end, as `git log`'s `%b` gives it. `files` is how many of the package's Swift files the commit changed, 1 when left out. `<U+0001>` in a message stands for that control character. | What `git log` prints for each row, read by `GitLogReader.commits(in:packagePath:)`. A hash left out is one no list names. |
| `Given .git-blame-ignore-revs holds:` and a doc string | The repository's file of commits to ignore, as the scanned commit holds it. | `CommitClassifier.ignoreRevs(in:)`. |
| `Given the build's standard error:` and a doc string | What `scan --index`'s build printed on its standard error, where the compiler's diagnostics are. | The `stderr` of `BuildOutputReader.read`. |
| `Given the build's task log:` and a doc string | What it printed on its standard output. | The `log` of `BuildOutputReader.read`. |
| `Given the package {word} with the targets:` and a `name`, `type` table | The package and its targets, as `swift package describe` gives them. | A `DescribedPackage`. |
| `Given the local packages it depends on:` and a `name`, `folder` table | Other packages the package reaches by a path, each at that folder from the package's own, which is `/pkg`. | The packages `NestedPackages.listed` reads from the build directory's `manifest.pif`. |
| `Given the last scan's build directory holds:` and a one-column `file` table | What an earlier `scan --index` left in the build directory, by path from it. | Empty files at those paths in a temporary folder, removed with the scenario. |
| `Given SwiftCloneDetector finds a {word} clone at:` and a `file`, `lines` table | The copies of one clone that SwiftCloneDetector finds in the first commit, each by its file and its first and last lines, such as `3-5`. The kind is `near-miss`, `renamed` or `sequence`. | What a stand-in for the tool prints, on the pass for that kind. |
| `Given the later commit {string} writes the file {word}:` and a `"""swift` doc string | A commit after those before it, by its subject, that makes the file hold this. Steps in a row with one subject are one commit. The scenario's files are the first commit. | Kept for the When step. |
| `Given the later commit {string} replaces {string} with {string} in the file {word}` | The same, by the one text that changes, which the file must hold once. | Kept for the When step. |
| `Given SwiftMutator gives the first commit's mutant a time limit of {float} seconds` | How long the mutant's tests may take in the first commit's run, unless SwiftStats gives another limit. Its tests take one second. | The limit a stand-in for SwiftMutator takes without `--timeout`. |
| `Given SwiftMutator gives the last commit's mutant a time limit of {float} seconds` | The same, in the run of what changed since. | The same. |
| `Given the tests of the last commit's mutant pass after {float} seconds` | The mutant survives when the limit is at least this long, and otherwise times out. | What the stand-in compares its limit with. |
| `Given SwiftProjectLint finds:` and a `rule`, `place` table | The risk markers SwiftProjectLint finds, each by its rule and its file and line, such as `Sources/Kit/Kit.swift:3`. Two on one line are two rows. | What a stand-in for the tool prints. |
| `Given a scan --{word} that was killed while its build ran` | An earlier scan with this flag, `index` or `coverage`, reached its build and was then ended with `kill -9`, which leaves the build running. | A `swiftstats` process sent SIGKILL. |
| `Given a scan --{word} whose build is still running` | The same scan, not killed. | The same process, left alone. |
| `Given that build has ended since` | The build that scan started no longer runs. | It is ended, and waited for. |

## When

| Phrase | Means | Step definition |
|---|---|---|
| `When SwiftStats collects the functions` | Every function in the files gets its key, and functions that share one get their place added, as in a scan. | `FunctionCollector.collect` for each file, in the order written, as a production file, then `KeyCollisions.resolve`. |
| `When SwiftStats classifies the commits` | Each commit is judged under the scenario's configuration and `.git-blame-ignore-revs`. The report also leaves out commits outside `history.window`, and those that changed none of the package's Swift files; a scenario can't show either. A configuration that is refused fails the step. | `CommitClassifier.facts(of:)`. |
| `When SwiftStats reads the configuration` | `.swiftstats.yml` is read or refused. | `SwiftStatsConfiguration.parse`; the refusal is the reason `ScanError.configurationInvalid` gives. |
| `When SwiftStats reads the build's output` | The build's two outputs become diagnostics. | `BuildOutputReader.read(stderr:log:)`. |
| `When SwiftStats clears the build directory for the next build` | What the last build compiled of the package itself, and of the local packages in its folder, is deleted, as before every index build. | `RootBuildProducts.remove()`, with the packages `NestedPackages.names` finds. |
| `When SwiftStats counts as Sitrep does` | The files' counts for the report's `sitrep` block. | `SitrepFileVisitor.facts` for each file, in path order as a scan takes them, then `SitrepCounter.report`. |
| `When SwiftStats links the tests to the functions` | The files are compiled, those under `Tests/` last, and each test is linked to the public functions it refers to, as a `scan --coverage` does whose test targets ran every function. | `xcrun swiftc` with an index store, read by `IndexWalk`, then `CoverageIndexLinks`. Needs Xcode. |
| `When SwiftStats links the tests to the functions without an index` | The same, when the coverage build's index can't be read: by the names the tests write. Nothing is compiled. | `CoverageTestLinks`. |
| `When SwiftStats looks for the property tests of the functions` | Each function outside `Tests/` gets the property tests that check it, as a function swift-infer has a suggestion for does in a scan. Every test target depends on every library. Nothing is compiled. | `PropertyTestLinks.handwrittenTests`. |
| `When SwiftStats compares the clones with the first commit's` | The first and the last commit are scanned, and the last one's report compares the two. There must be a clone with two copies in functions both commits have. | `SnapshotWorkspace.signals(id:)` on a git repository made of the commits, a day apart. |
| `When SwiftStats runs the mutations of what changed since the first commit` | The first commit is scanned with `--mutation`, then the last one with `--mutation --since` the first. A stand-in for SwiftMutator reports one mutant of each, by the time limit it is given, and compiles nothing. | `SnapshotWorkspace.scanWorkingTree` on a git repository made of the commits, a day apart. |
| `When SwiftStats judges the risk markers once tests have run:` and a `"""swift` doc string | The files are compiled for coverage with the code, which then runs as a program of its own in place of the tests, and the package is scanned with that coverage. | `xcrun swiftc` with a coverage mapping, `llvm-cov export`, `CoverageMapper`, then `MarkerJudge` on the stored snapshot. Needs Xcode. |
| `When SwiftStats looks for functions that only tests use` | The files are compiled, those under `Tests/` last, and the package is scanned with the compiler's index, as `scan --index` does. No library product offers its functions to other packages. | `xcrun swiftc` with an index store, read by `IndexAdapter`, then `TestOnlyProduction` on the stored snapshot. Needs Xcode. |
| `When SwiftStats compares the type dependencies with the index` | The files are compiled, and the package is scanned with the compiler's index, as `scan --index` does. The types each type names in the source are compared with those the index gives. | The same, then the report's `syntaxCoupling.crossCheck`. Needs Xcode. |
| `When SwiftStats scans the package, and the file {word} is written after that` | The files are committed and scanned, then that file is written: a new one, or other text in one of them. The repository has no `.gitignore`. | `SnapshotWorkspace.scanWorkingTree` on a git repository of one commit, then `reportSnapshotID(revision:)`. |
| `When SwiftStats scans the package again with --{word}` | A second scan of the package, with this flag, `index` or `coverage`. | Another `swiftstats` process, until it ends or starts a build. |

## Then

A table with fewer or more rows than there are results fails, unless its step says `include`. A column the step doesn't know fails, and so does a table that has only its first column or, in an `include` step, no rows. A column that is left out isn't checked.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the key is {string}` | The files hold one function, and this is its key. | `FunctionRecord.key`. |
| `Then the keys are:` and a one-column table | The key of every function, in the order of the files. | `FunctionRecord.key`. |
| `Then there are no keys` | The files hold nothing SwiftStats counts as a function. | No record. |
| `Then the commits are judged:` and a table whose first column is `subject`, then any of `fix` and `why not` | Every commit, in the order given. `fix` is `yes` or `no`. `why not` is what the report says of a commit a fix pattern matches that doesn't count: `sweep`, `ignored`, `excluded-subject` or `excluded-body`. It is empty for a fix, and for a commit no fix pattern matches. | `CommitFacts.isFix`, and `exclusion` where `matchesFix`. |
| `Then the limits include:` and a `key`, `value` table | These limits have these values, set or by default. A key is written as `.swiftstats.yml` nests it, such as `signals.hotspot.threshold`. `unset` is a limit with no value. | `SignalThresholds.percent(for:)` and `limit(_:of:)`. |
| `Then the limits are exactly:` and a `key`, `value` table | The same, and there is no other limit. The rows can be in any order. | The same, for every signal in `rankedSignals` and `limitKinds`. |
| `Then the configuration is refused with {string}` | The configuration is refused, and this is the whole reason, which the error gives after the file's name. | The refusal's reason. |
| `Then the diagnostics are:` and a table whose first column is `place`, then any of `severity`, `message`, `ID`, `group` and `origin` | Every diagnostic read, in the order printed, standard error first, exact repeats left out. The report lists only some of them: see `the compiler warnings are:`. `place` is written as the compiler prints it. `message` leaves out the ID and group that end it. `origin` is where the macro was written, for a diagnostic in a macro's expansion. | `BuildOutput.diagnostics`. |
| `Then there are no diagnostics` | The build's output holds none. | The same, empty. |
| `Then {int} other warning lines are counted` | How many lines start with `warning: ` and aren't diagnostics. | `BuildOutput.otherWarningLines`. |
| `Then the compiler warnings are:` and a table whose first column is `place`, then any of `rule`, `group` and `message` | The compiler warnings a report lists, by place. The package is in `/pkg`, and SwiftStats builds it in `/pkg/.swiftstats/index-build`. `place` is given from the package's root. `rule` is the ID, or `unidentified`. | `WarningReader.read`, for a package with no targets, so no warning is taken for a plugin's, and the scenario's Swift files, if it wrote any. |
| `Then {int} warnings are dropped and {int} are unmapped` | How many warnings the report leaves out: those outside the package or in its build directory, then those with no place in a file. | `WarningReader.Read.dropped` and `unmapped`. |
| `Then the build directory holds:` and a one-column `file` table | Every file left in the build directory, by path from it, in order. | The files in the temporary folder. |
| `Then the counts include:` and a `count`, `value` table | These counts have these values. A count has its name in the report's `sitrep` block; `UIViewController`, `UIView` and `SwiftUI.View` are the ones under `inheritances`. A longest file or type is `<name>: <lines>`. | `SitrepReport`. |
| `Then the imports are:` and a `module`, `count` table | Every import, by the text after `import`, a comment on its line included, the most imported first, then by name. | `SitrepReport.imports`. |
| `Then the tests of the public functions are:` and a table whose first column is `function`, then any of `tests` and `direct` | Every public function, by key. `tests` is how many tests are linked to it, or `reached generically`. `direct` is how many of them refer to it themselves, or `not counted`. | `CoverageTestCount`; `reached generically` is `CoverageLink.witness`. |
| `Then the property tests are:` and a `function`, `property tests` table | Every function outside `Tests/`, by key. `property tests` is the names of the tests that check it, sorted, with `, ` between them, or `none`. | `PropertyTestLinks.handwrittenTests`. |
| `Then the divergent clones are:` and a table whose first column is `changed`, then `unchanged` | Every clone of which one copy was edited since the first commit and another wasn't, by the functions that hold them, their keys without the module, joined by `, `. | `SignalItem.Divergence`. |
| `Then there are no divergent clones` | No clone is like that. | The same, empty. |
| `Then the last commit's mutant {string}` | What became of it in the merged results: `survived` or `timed out`. | `Mutant.verdict`. |
| `Then the risk markers are:` and a table whose first column is `place`, then any of `rule` and `verdict` | Every risk marker in production code outside generated files, by file, then line. `verdict` is `tested`, `tested, unsure`, `untested` or `no coverage data`. | `MarkerJudge.verdict`. |
| `Then the functions are used by:` and a `function`, `used by` table | Every function outside `Tests/` and generated files, by key. `used by` is `tests only`, which the report lists, `production code`, `only the code around it` (a function inside another, whether or not that one uses it), `no other code`, or `left out` for one the report doesn't judge. | `TestOnlyProduction.judged`, whose `tests only` must be the signal's items. |
| `Then the report on them counts {string}` | The report's rule for these functions, which counts those it doesn't list, says this. | `SignalResult.rule`. |
| `Then the type dependencies are:` and a table whose first column is `type`, then any of `depends on`, `found in` and `why` | Every pair of the package's types of which one names the other, by path, without the module. `found in` is `both`, `the source only` or `the index only`. `why` is the kind the report gives a difference, and empty for `both`. Pairs with a type under `Tests/` are left out. | `CrossCheckReport.items`, and `SyntaxCouplingReport.typeEdges` for `both`. |
| `Then there are no type dependencies` | No type of the package names another. | The same, empty. |
| `Then the type {word} names {int} types from outside the package` | How many different names of types it uses that the package doesn't declare, by path, without the module. | `SyntaxType.externalNameCount` and `platformNameCount`. |
| `Then the report shows that scan` | `swiftstats report` shows the scan: the working tree is still what was scanned. | The scan's snapshot. |
| `Then the report asks for a new scan` | It refuses, since the working tree has changed since the scan. | `StoreError.workingTreeChanged`. |
| `Then that step fails, since {string}` | The second scan's step fails, and this is the whole reason the report gives. `N` stands for the number of the first scan's build. | The `reason` of the collector `build` or `coverage` in the scan's JSON. |
| `Then that step runs a build of its own` | It isn't held up. | The stand-in's build has started again. |

## Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. |
