# Property-based testing design

**Date:** 2026-12-04 · **Engine:** swift-property-based 2.1.0 (`fbc0b8b`), test target only · **Toolchain:** Apple Swift 6.4.2 (Xcode 27.2), macOS 27.2.1 · **Results:** `Docs/pbt-results.md`

This page is the property-based testing design as built: how the properties are written, run, calibrated and checked against the checkers of M5, M7 and M7b (`coverage-check.py`, `index-check.py` and `coupling-check.py`). It describes the code under `Tests/SwiftStatsCoreTests/PBT/`, `Scripts/differential-check.py` and the compiled batch (`Scripts/coupling-batch.py`, `Scripts/coupling-plots.py`) as they stand. Run counts, times, calibration counts, the soak, the differential's counts and every defect's outcome are in `Docs/pbt-results.md`, so this page doesn't repeat them. The plan behind it was design v2 and the owner's decisions on it, named here by their labels (D1 to D17 for the design's conventions, U1 to U23 for the owner's decisions, B1 to B37 for the defects in its section 0).

## Scope

Five groups of targets, built in the agreed order (U2):

1. Parsers of tool output: build output, mutant keys and results files, the coverage export and line rule, outskirts output, globs, the configuration file, git output, and integer edges from each decoder to its mapper.
2. Function identity under trivia-only edits of real files (PRD §6.1).
3. Placement and mutant anchoring.
4. Model-based tests of the carry refusals and the `--since` merge.
5. Store round trips, report compression and a snapshot diffed with itself (the slim tier, U4).

Targets outside the five groups (design §4.6, E1 to E7) are not part of this build. See "Dropped and deferred".

## The engine

swift-property-based (x-sheep), product `PropertyBased`, on `SwiftStatsCoreTests` only:

```swift
.package(url: "https://github.com/x-sheep/swift-property-based.git", from: "2.1.0")
```

- **Why this engine:** it runs inside Swift Testing, shrinks as it generates, has no dependencies, is MIT licensed and is safe under parallel tests.
- **Why `from: "2.1.0"` (U1):** SwiftStats uses `from:` for the dependencies nothing forces it to pin (swift-argument-parser, Yams, GRDB). 2.1.0 is the first release that fails a property whose body throws; 2.0.x ignored the error on Swift 6.2 and later (the engine's issue #29). `Package.resolved` holds the exact version, so nothing moves without `swift package update`.
- **Test-only:** a package that depends on `SwiftStatsCore` resolves no swift-property-based, and no file under `Sources/` imports `PropertyBased`.
- **Bumping it** is its own commit, with the release notes read, the full suite run and a soak.

What the engine lacks, and what the suites do instead:

- No `flatMap` and no sized generation. Generators build a list of decisions with `zip`, `oneOf`, `frequency` and `array(of:)`, then a pure interpreter turns them into a valid input, so a shrunk input stays valid.
- `array(of:)` silently drops elements that a `compactMap` rejects after shrinking. Interpreters never depend on an element count surviving a shrink.
- Array sizes are capped by named constants, each saying whether the cap is forced or assumed.
- `Gen.unicodeScalar(in:)` crashes the process on a surrogate. `UnicodeGen` draws a `UInt32` and keeps the valid scalars instead.
- A failing `#require` inside a property body records a spurious extra issue, so bodies use `#expect`, and a setup failure records an issue and returns.
- The engine counts every issue a body records as a failure, known issues included, so `withKnownIssue` never appears inside or around a `propertyCheck` (D17).

## Layout and selection

- Everything but one walk lives in `Tests/SwiftStatsCoreTests/PBT/`: `Support/`, `Generators/`, `References/`, the property suites, their generator meta-tests and the differential exporter. The walk is `SyntaxCouplingBuilderRawTests`, beside the builder's examples. One test target, so the properties reuse the existing test harnesses.
- A property suite is named `<Subject>PBT`, and only property suites end in `PBT`. Its display name is `"<Subject>: properties"`, and it carries `.tags(.pbt)`. Four of M7b's differ: `CrossCheckShapePBT` is "Cross-check: the block's shape", `CrossCheckReadingPBT` is "Cross-check: facts read from a report", and two walks carry the tag but not the suffix, the comparators' in `ComparatorLawTests` ("Comparators") and the raw values' in `SyntaxCouplingBuilderRawTests` ("Syntax coupling builder: raw values").
- `swift test --filter 'PBT$'` runs the property suites alone, and `--skip 'PBT$'` leaves them out; `ComparatorLawTests` and `SyntaxCouplingBuilderRawTests` have to be named beside it. `swift test` can't filter by tag (`--filter tag:pbt` matches nothing), so the tag serves Xcode test plans only.
- Generator meta-tests live in `*GenTests` suites (for example "Build output generator"). Examples past a property's two or three live in `*ExampleTests` suites (`"<Subject>: more examples"`). Neither ends in `PBT`.

## Writing a property

Every property test has this form (D3, D9):

```swift
/// Invariant: <the display name's sentence>.
/// Why it holds: <the PRD, design or doc comment text it rests on>.
/// Why it might not: <legitimate exceptions; assumed bounds>.
/// Oracle: <reference | round trip | metamorphic | model | postconditions | checker>; planted defects: <what it detected>.
/// Tier: Strict (stop-ship).
@Test("<the invariant, one true sentence>", .timeLimit(PBTBudget.timeLimit))
func roundTripGivesTheReportBack() async {
    let latch = FirstFailureLatch()
    let tally = AntecedentTally()
    await propertyCheck(count: PBTBudget.runs(Self.roundTripRuns), input: CompressionGen.roundTrip) { input in
        PBTTrace.note(input)
        // label the input, call the subject, pass its result to the shared check
        if Self.checkRoundTrip(...) == false {
            PBTTrace.firstFailure(input, latch: latch)
        }
    }
    tally.report()
    tally.requireFired(Self.roundTripAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
}
```

- **`propertyCheck`, called directly, once per test.** SwiftStats recognises a property test by that call, so a wrapper would hide it. One call per test, because a `.fixedSeed` seeds every call in a test alike.
- **The subject is called in the test's own body.** SwiftStats links a property test to a function by what the test writes, its closures included, and by the helpers and properties of its own file or type (since v0.2.34, PRD §7.11), never through a helper of another type in another file. The `check…` functions are mostly the suite's own, so a call inside one counts too, but the convention keeps the subject in sight: the closure calls it and passes the result to a `check…` function, which states the law once. The check returns whether the input passed.
- **Two or three named examples** call the same check, from recorded tool output where any exists. Walks and model tests are exempt from the count. Some properties keep more; "Where the build differs from the plan" names them.
- **One input type per property.** A final `.map` builds a struct that holds the decisions and prints a readable input in `testDescription`, so a failure report shows a build log or a YAML text, not a list of decisions.
- **Oracles** (D12), in order of preference: an independent reference, a sentence of the PRD or a doc comment turned into a check, a round trip, a metamorphic relation. A reference is written from the spec text, never from the code under test. Where the spec sentence is the code's own algorithm (placement's "latest start, earliest end, key"), the property checks structural postconditions instead. A law that a plausible wrong implementation would pass never stands alone.
- **Runs are independent.** Generators are `Sendable` and interpreters and references are pure. Read-only harnesses (the source corpus, recorded fixtures) are built once per test and shared. Anything a run writes, such as a `TemporaryStore`, is fresh per run, so a replayed seed sees what the failing run saw. No random property makes a timing assertion.
- **SwiftLint strict passes with no rule disabled** (D10). In generator, reference and support files, range bounds, weights and constants are named `static let`s, each saying whether it is forced or assumed; top-level decision enums list their cases alphabetically, as `sorted_enum_cases` enforces (SwiftLint doesn't check nested enums, and several nested decision enums in `Generators/` aren't sorted); identifiers have at least three characters.
- **File headers:** support, generator and reference files carry the repo's `//` header. A suite's main file starts with `import` and has a doc comment above `@Suite`; its `+<Part>` extension files, and the differential exporter's file, carry the `//` header.
- **No `.fixedSeed(` and no `unicodeScalar(in:` in any committed Swift file.**

A finite domain small enough to list is walked with `@Test(arguments:)` instead of sampled: P4.3 walks every fixture file, and P12.7's two tests take the Samples and their pairs as arguments. These follow the same form, with no generator. A property can also walk inside each run: P6.5 walks 12 layouts (byte order mark, line ending, final newline) per snippet it draws.

## Run counts, time limits and long runs

- **Base counts.** Each property draws `PBTBudget.runs(base)` inputs. The base is the engine's 100 unless a comment justifies another: D14's bound for the property's rarest required antecedent, or a cheap domain where more runs reach more.
- **Limits count work, not waiting** (2026-12-23, issue 68). A check may use one minute of its own processor time per unit of scale, never under a minute, to draw and check inputs (`PBTBudget.limits`, kept by the target's own `propertyCheck`). Time spent waiting for a core doesn't count, so waiting on a busy machine doesn't fail a law that holds. Work itself does slow down there: the slowest property, `classificationMatchesReference`, takes 8 to 9 s alone and took 37 s at worst, held to the slower cores beside the whole `PBT$` suite. A check that runs out says "Out of time, and no broken law was found", with how many inputs it checked. That is still a failure, since the rest weren't checked.
- **Shrinking has a minute of work of its own**, whatever the scale. When it runs out, the report still gives the clauses, the smallest input so far and the seed, with a warning that a smaller input may fail too.
- **The time limit is for a test that hangs.** Every property test, the soak walks included, carries `.timeLimit(PBTBudget.timeLimit)`: 30 minutes on the wall for each minute of work, since that clock also runs while a test waits. The limit on work is read between inputs, so it can't stop a law that never returns. This limit reports such a law, after 30 minutes, but can't end it. It is also the only limit on a test that calls no `propertyCheck`, such as a walk over a finite domain.
- **A warning fails a law**, as an error does. The engine alone would go on drawing.
- **A body never suspends.** After an `await` its clock could count another test's work, or miss its own (`WorkClock`).
- **One generator a check.** The target's `propertyCheck` takes one, so zip several into one. The engine's forms with several generators would run without these limits.
- **Per-test caps** (decided 2026-11-28, 2026-11-30 and 2026-12-01), measured with `swift test --skip-build --no-parallel --filter 'PBT$'`:
  - 1 s for a property that parses nothing;
  - 5 s for one that parses files or snippets, places records, or saves to a store and reads it back;
  - 20 s for each generator meta-test, run serially.
  A test over its cap is reported, not trimmed.
- **Timing is never a reason to lower a run count** (the owner, 2026-12-01). The properties' cost is measured as an A/B: three alternating pairs of full `swift test --skip-build` runs, with and without `--skip 'PBT$'`, on one machine. It is reported against the plan's 10 s figure, not gated. Timings come from the M3 under load; the owner's M5 Pro is faster.
- **`SWIFTSTATS_PBT_SCALE=<n>`** multiplies every base count, the limit on drawing and the time limit. Unset, not a number or below 1 reads as 1; above 10,000 reads as 10,000, so no count or limit overflows. It changes how much is checked, never what a property means or what it can draw. `PBTBudget` is its only reader.
- **The soak.** `SWIFTSTATS_PBT_SCALE=100 swift test --skip-build --filter 'PBT$'`. A walk too slow for every run is tagged `.soak` and enabled only when the scale is above 1: today two walks over every file of `Sources/`, `ownSourcesKeepIdentity` (P4.1) and `ownSourcesKeepCoupling`.

## Seeds and reproducing a failure

- **Random seeds in every plain `swift test`** (U5), the owner's session-start run included. A red property there is not a stale build: it names the property and prints a seed and its first failing input.
- **On a failure** the engine prints `Add .fixedSeed("…")` once shrinking ends. `PBTTrace.firstFailure` prints the first failing input to standard error before shrinking starts, once per check, so a run that is killed while shrinking still leaves the input.
- **To reproduce:** add the printed `.fixedSeed("…")` to that one `@Test`, in a scratch copy, and run it alone with `swift test --filter '<Suite>/<function>'`, the identifier `swift test list` prints (for example `CoverageCarryPBT/refusalsFollowTheModel`). The display name in the failure output doesn't match a filter, and a bare function name may match tests in several suites. A seed replays only under the same generator code and standard library, so record the seed, the commit and `swift --version` beside it. Never commit the seed.
- **A trap** kills the process before the engine prints anything. Run the one test with `SWIFTSTATS_PBT_TRACE=1` and `--no-parallel`: `PBTTrace.note` prints every input, and the last one printed is the one that trapped.
- **A broken law with no seed** means the test's time limit stopped the check while it shrank. Re-run that test with `.shrinking(false)` to get the seed.
- No property asserts that one call gives the same result twice in one process; order-sensitive output is checked against its stated order, over shuffled input.

## Generator coverage (D14)

- **Exact counts in deterministic meta-tests.** Each property's generator has a meta-test that draws 1,000 values from a fixed seed (mostly `Xoshiro(seed: (1, 2, 3, 4))`, with `run(using:limit:)` so a too-strict filter fails rather than hangs; `RenameGenTests` calls `run(using:)` without a limit) and expects every labelled class and antecedent to reach an exact count. Three structural checks in the merge meta-tests draw 100. `CheckerBuildGen` and `CheckerSegmentGen`, which only the differential draws, have no meta-test: the script's drop counts check their domain. A changed weight shows as a changed count, and nothing is left to chance.
- **A random property refuses only when an antecedent never fired.** `AntecedentTally` counts each label and `requireFired` fails a label that stayed at 0, unless the check already failed. The run count n is chosen so that a label with chance p per run stays silent with probability under 10⁻⁶: n ≥ ln(10⁻⁶) / ln(1 − p), for example 20 runs at p = 0.5 and 132 at p = 0.1. p comes from the meta-test's count, and each run-count comment shows the arithmetic. The planted worlds of the cross-check are the exception: a group has up to 47 entries, each so rare that one census of 1,000 is too small a sample. Their p is a rate over 50,000 draws, held in `leastShown` beside the census, which must agree with it within three standard deviations. `SWIFTSTATS_PBT_SCALE=50` counts the worlds' 50,000 again. Round 2 of the M7b properties also asks for a margin: the bound with p / 1.5.

## Shared code

### `Support/`

| File | What it holds |
|---|---|
| `PBTBudget` | The scale, `runs(_:)`, `limits` and `timeLimit` |
| `PropertyCheck+Limits` | The `propertyCheck` every property calls: the engine's, one input a call, held to `PBTBudget.limits` |
| `PropertyLimits`, `PropertyRun`, `PropertyRunOut`, `WorkClock` | How much work a check may do; what it has done and what to say when a limit stops it; which tasks' checks were stopped; and the thread's processor time |
| `PBTTrace` | `note(_:)` under `SWIFTSTATS_PBT_TRACE=1`, and `firstFailure(_:latch:)` |
| `FirstFailureLatch` | Whether one check has printed its first failing input; also tells the body the check failed |
| `AntecedentTally` | Labels fired per property, the printed tally, and `requireFired` |
| `PlantedDefect` | The mutant meta-test: a planted defect's output fed to the shared check under `withKnownIssue`, with the expectation that the check returned `false` outside it, so an undetected defect fails twice |
| `CorpusEntry` | A shrunk counterexample kept as a literal example, with the defect it pins |
| `ParsedFileHarness` | A file's bytes decoded as a scan decodes them (`SourceDecoding`: one leading byte order mark dropped, line-1 columns shifted by its 3 bytes, a shared type access index) |
| `CarryEffect`, `CarryLaws` | What a carry perturbation breaks, and the refusal postconditions every carry model checks |
| `StoreBlocks` | The five collector blocks the store saves, compared by value, by JSON bytes and by contents |
| `DifferentialExport` | The exporter's folder, seed, case ids and file writing |
| `CrossCheckFacts+TellApart` | The cross-check's fact of which local types are told apart by their functions, made from a plain statement of it |
| `CrossCheckRenameMap` | One new name for each module and type, put into the cross-check's facts and into its items (R2.18f) |
| `Tag+PBT` | The `pbt` and `soak` tags |

Classes shared across the engine's parallel runs (`AntecedentTally`, `FirstFailureLatch`) are guarded by an `NSLock`, since `Mutex` needs macOS 15.

### `Generators/`

One `enum` namespace or input type per file, each with valid, near-valid and unrecognised branches where the subject has them, and, for a property's generator, a meta-test. The main families:

- **Text and numbers:** `UnicodeGen` (Prepend scalars and combining marks beside separators, U+001C to U+001F), `NumberGen`, `TimeFieldGen`.
- **Tool output:** `BuildOutputGen` and its line drafts, `MutantKeyGen`, `ResultsFileGen`, `CoverageGen` and `CoverageRegionGen`, `PeripheryJSONGen`, `GlobGen`, `ConfigGen` with `YAMLDraft`, `GitDiffGen`, `NameStatusGen`, `IntegerEdgeGen`.
- **Source edits:** `SourceCorpus` (the 123 fixture files under `Tests/Fixtures/`, and SwiftStats' own `Sources/` for the soak) with `TriviaEditGen`, `LiteralEditGen`, `BlankLinesGen`, `CommaEditGen`, `WrapGen`, `TargetOrderGen`, `AppendGen`, `EndingGen` and `RenameGen`. An edit is kept only when one reparse gives the same token and node-kind sequences.
- **Records and placement:** `RecordGen` (structurally valid records), `PlacementCase`, `AnchorGen`.
- **Models:** `CarryGen` with a perturbation catalogue per carry, `MergeGen`, `ChainGen`.
- **Store and diff:** `CompressionGen`, `StoreGen` (decisions over the existing Samples), `DiffSample` and `DiffPair`.
- **The cross-check's facts:** `CrossCheckFactsGen`, with `withRun` (an index run of any state beside them) and `withReading` (the run's options, the report's schema, chains of `parentKey`s that are whole, cut short or a loop, and the USRs of the function records, by which local types of one name are told apart), `FixtureSubset` and `OrderKeySets`.
- **The cross-check's planted worlds:** `CrossCheckWorldGen` draws a package both sides agree on (`+World`, `+Locals`), none, one or two causes of one group from the catalogue below (`+Causes`), and the places for them (`+Sites`), and keeps to places a scan could show them at (`+Bounds`, which names the entries no scan gives). `+Rename` draws a rename of such a world, with names past ASCII, names alike but for case and names led by an underscore.
- **The function coupling (M7b):** `RawCouplingGen` (any raw values for one record, with statuses and receiver kinds SwiftCodeMetrics doesn't have), `FunctionBodyGen` (a file of functions drafted as statements, which `FunctionBodyDraft` spells) and `PlacementEditGen` (joined records of subscripts, accessors and functions, in shapes no scan gives).
- **The syntax side's join (M7b):** `SyntaxAnalysisGen` edits SwiftCodeMetrics' analysis of one fixed package: records left out, two types on one identity, cycles that lose members, edges no reference counts for. `CreditAddGen` draws the references of one edge in two orders, `ModuleNameListGen` targets that share C99 names, `LocatorLayoutGen` the directories a platform table is looked for in, and `OffsetTextGen` short texts with every kind of line break and a question out of range.
- **The index's masks (M7b):** `IndexVariant`, a recording with reference occurrences dropped or their role toggled; `IndexVariant.dropOnly`, which only drops, by occurrence or by symbol, and keeps the heads of extensions (`IndexDrops`); and `SiteSnippetGen`, which puts snippets from a table of 26 contexts in one file, with a gap of any style at each joint. Each mention is marked with the class it was given when its snippet was written.
- **The differential's domain:** `CheckerBuildGen` and `CheckerSegmentGen` for `build-lines` and `segments`; the generators of the cross-check's facts and worlds, and `FixtureSubset`, for `crosscheck`.

### `References/`

Each written from a spec, never from the code it checks:

| Reference | For | Written from |
|---|---|---|
| `DecimalHundredths` | P1.3 | The time grammar, as decimal text (no `Int128`: the package targets macOS 14) |
| `BuildLineRenderer` | P1.4 | The timing grammar `BuildLineGrammar`'s header states |
| `ResultsFileModel` | P3.4 to P3.7 | The results file's reading rules |
| `BruteForceCoverage` | P2.1, P2.2 | llvm's documented coverage rules and PRD §7.8, one point at a time |
| `ExpandRuns` | P2.4 | `CoverageLineRun`'s doc comments |
| `HintPattern` | P9.4 | The checker's hint pattern |
| `GlobRegex` | the glob agreement property | PRD §10.1 as the regex `GlobPattern` used before B27 |
| `ConfigBound`, `ConfigBounds` | P11.2 | Every bound PRD §10.1 states |
| `BodyLineModel` | P4.8 | History's doc comments and PRD's similar-body rule |
| `ByteAnchor` | P6.5 | A port of `Scripts/mutation-check.py`'s `Source` and PRD §7.9 |
| `MergeModel` | M1 | The header comment of `MutationMerge.swift` |
| `CrossCheckReference` | R2.10 | M7b design §6.3 and its errata, read as `coupling-check.py` reads them |
| `CrossCheckOrderKey`, `CrossCheckFieldsModel`, `CrossCheckShape` | R2.11, R2.12, R2.14 | M7b design §6.7; §6.2 and §6.6; §6.2 to §6.6 |
| `CrossCheckCauses` | R2.18a to e | The meaning M7b design §6.3 prints for each kind, but for 30 of its 111 entries (below) |
| `CrossCheckWorld` | R2.18 | M7b design §2.3 to §2.5, §3.4 to §3.6, §5.1 to §5.3, §6.2 and §6.3.1, without the deciding rules, and §6.3's list of kinds copied as text |
| `ReportWriter` | R2.19, and the `crosscheck` export | M7b design §6.1, §6.8 and §5.4, and the report types' doc comments |
| `CouplingTableModel` | R2.20 | M7b design §1.5 and §2.1 |
| `FunctionBodyModel` | R2.21 | SwiftCodeMetrics' Spec 2.7, 7.5, 8.1 to 8.3 and 12.4, and M7b design §2.1 and §2.2. It counts drafted statements and parses nothing |
| `PlacementModel` | R2.21b | M7b design §2.2 |
| `BuilderJoinModel` | R2.22 | M7b design §2.4, §3.2, §3.3, §3.6 and §3.7, and erratum E15 |
| `ModuleNameModel` | R2.25 | M7b design §1.2 |
| `TableLocatorModel` | R2.26 | M7b design §1.4, and one clause from the program's own comment (below) |

M7b's other references are `SyntaxDraftModel` (R2.1 to R2.3), `ReachabilityModel` (the syntax cycles) and `TypeEdgeMaskModel` (the index's masks). `IndexDropTable` isn't one: it labels R2.30's draws and judges none, and takes a reference's container from the product's resolver. `Docs/pbt-results.md`, Group 6, says what each oracle of round 2 shares with the product.

**How independent the planted causes are.** An entry of `CrossCheckCauses` is one edit of a world's facts with the kind its item must take, and quotes the sentence it rests on. The first author had read the design without its deciding rules, and not the classifier, its reference or its tests. After the first run against the product some entries were corrected and others added by someone who had read the classifier. The catalogue's header lists them by what they rest on:

- **A deciding rule, 7 entries:** `conditionalSystemImport`, `siblingsNamedAbroad`, `localNamedByItsOwner`, `localInNestedFunctionNamedByItsOwner`, `localInInitialValueNamedByItsOwner`, `localNamedAbroad` and `aliasOfExtensionGroup`. They hold the code to its own rule, not to the printed meaning.
- **An erratum or a recorded decision, 9 entries:** `toolchainImport`, `attributeBesideOtherSites`, `conditionalAliasedReferences`, `localOfUnmeasuredOwner`, `localInMethodOfUnmeasuredOwner`, `localOnTwoTypesRecord`, `privateFamilyMember`, `aliasOfEnclosingType` and `unreferencedEdge`.
- **A printed meaning, for a shape first left out, 12 entries:** `localMissedByIndex`, `typeInConditionalType`, `typeInConditionalExtension`, `namelessConditionalType`, `localInMethodOfPrivateType`, `strayCycleBesideUnmeasured`, `plainMentionAndMember`, `plainMentionAndImplicit`, `containerNamesUnmeasuredType`, `nestedTypeOfNamingType`, `cycleBesidePlainMention` and `localInLocalType`.
- **M7b design §3.5's paragraph of 2026-12-27, on which local types of one name share a key, 14 entries:** `localsOfOneName`, `localBesideNamesakes`, `localBesideUnnamedNamesake`, the nine of `CrossCheckCauses+LocalNames` and the two of `+LocalCycles`.

The other 69 give the kind first predicted. A world's own code says which local types share a key. Only its input goes through the product's `CrossCheckFacts.LocalTypes`, and no expected item is read from it. The header also names the shapes that have no entry, which `CrossCheckReference` alone judges. `ReportWriter` was written before its author read the code that reads a report, but for one condition, taken from §5.4 after the first run: a run with no `edges:` rule leaves `typeEdges` and `systemModules` out.

**The references of R2.20 to R2.26** are by authors who had read neither the code nor its tests, but for one of the 26 contexts of R2.23's table (`selectedPatterns`), which came later from an author who had read the product. Each file's header lists the readings its words left open. Two say where a reading came from elsewhere. `BuilderJoinModel` wrote an extension with its module in one warning, and a second reader corrected that from the words of §3.7. `TableLocatorModel` has the clause that names the undecoded files from the program, so it can't judge its wording.

Some oracles live beside their generators instead: the classes of `SiteSnippetGen`'s contexts (R2.23), `BuildOutputInterpreter`, `ExportDraft.expected`, `PeripheryEntryDraft.expected`, `KeyFault.expected`, `DiffDraft.expected`, `NameStatusDraft.expected`, `LineShift` and `RenameCase`'s pair outcomes.

## The properties, by suite

The named properties are design v2's done-when 2 list; the rest are optional. `Docs/pbt-results.md` maps each to its `@Test` with its run count, calibration and time.

| Group | Suite | Properties |
|---|---|---|
| 1 | `MarkdownNumberPBT` | P7.1 (optional), P7.2 |
| 1 | `BuildOutputPBT` | P1.1 to P1.8 (P1.6 optional) |
| 1 | `MutantKeyPBT` | P3.1, P3.3; P3.2 (optional) |
| 1 | `ResultsFilePBT` | P3.4 to P3.6; P3.7 (optional) |
| 1 | `CoveragePBT` | P2.1 to P2.6 (P2.3, P2.4 optional) |
| 1 | `PeripheryOutputPBT` | P9.2, P9.4 |
| 1 | `GlobPatternPBT` | P10.2; the direct matcher against the regex (optional, B27) |
| 1 | `ConfigurationPBT` | P11.1 to P11.3 |
| 1 | `HistoryRecordPBT` | recorded history lists read back (optional, v0.2.19) |
| 1 | `GitOutputPBT` | P14.1, P14.2 |
| 1 | `IntegerEdgesPBT` | P15.1, one test per decoder-to-mapper path |
| 2 | `FunctionIdentityPBT` | P4.1 and its soak, P4.3 (a walk), P4.5, P4.7 to P4.12; P4.2, P4.4, families, key forms, key model and test case classes (optional) |
| 2 | `TypeAccessPBT` | `unspecialized` (optional) |
| 3 | `PlacementPBT` | P6.1 to P6.3; P6.4 (optional, a drift guard) |
| 3 | `AnchorPBT` | P6.5 |
| 4 | `CoverageCarryPBT`, `MutationCarryPBT`, `IndexCarryPBT` | M2, one model per carry |
| 4 | `MutationMergePBT` | M1: the merge with and without a results file, and chains |
| 4 | `FindingOrderPBT` | the finding order (optional) |
| 5 | `ReportCompressionPBT` | P12.1: the round trip, and `inflate`'s totality |
| 5 | `StoreRoundTripPBT` | P12.4: the round trip, and the rows' normal form |
| 5 | `SnapshotDiffPBT` | P12.7: the self-diff, and the mirror (argument tests) |
| 6 | `CrossCheckPBT` | R2.10, R2.13, and the fixture's subsets |
| 6 | `CrossCheckShapePBT` | R2.11, R2.12, R2.14 to R2.16 |
| 6 | `ComparatorLawTests` | R2.17 (a walk) |
| 6 | `CrossCheckWorldPBT` | R2.18a to d (planted causes of modules, edges, cycles and local types), R2.18e (three walks), R2.18f (a rename) |
| 6 | `CrossCheckReadingPBT` | R2.19 |
| 6 | `FunctionCouplingMapperPBT` | R2.20, R2.21, R2.21b |
| 6 | `SyntaxCouplingBuilderPBT` | R2.22 |
| 6 | `SyntaxCouplingBuilderRawTests` | R2.22b (a walk) |
| 6 | `ReferenceSitePBT` | R2.23 |
| 6 | `TreeOffsetsPBT` | R2.24 |
| 6 | `ModuleNamesPBT` | R2.25 |
| 6 | `PlatformTableLocatorPBT` | R2.26 |
| 6 | `TypeEdgeMaskPBT` | the rows' order and counts, and the masks against a model, with R2.29's rules; R2.27 (a walk), R2.30 |
| 6 | `TypeReferenceAttributionPBT` | R2.28 |

Group 6 came with M7b and isn't in design v2. The table has its cross-check suites and those of round 2's PR 5; its other syntax suites (`SyntaxCouplingPBT`, `SyntaxCouplingStorePBT`, `TypeDiffPBT`, `SyntaxDraftPBT`, `SyntaxPathsPBT` and `SyntaxMetamorphicPBT`) are in `Docs/pbt-results.md`, Group 6.

The model tests (design §5) state the five words: commands, state, preconditions, postconditions and invariants. M2 has one catalogue of perturbations per carry, each labelled compared or ignored as a function of the held snapshot, and checks reflexivity, soundness, monotonicity, order and a fixed point. Every single perturbation and ordered pair is walked, and `propertyCheck` samples sets of three to six. M1 checks the merge against `MergeModel`, then chains of runs.

## The batch differential

No test runs Python (D13): a process per case would cost 100 to 225 ms. The differential is a batch, run by hand.

1. **The export.** `DifferentialExportTests` (suite "Differential export", not a property suite) runs only when `SWIFTSTATS_DIFFERENTIAL_EXPORT` names an absolute folder, so a plain `swift test` skips it. It draws 2,000 cases per mode (2,300 for `crosscheck`), times the scale, from fixed base seeds or from `SWIFTSTATS_DIFFERENTIAL_SEED`, and writes each case with SwiftStats' answer. Each case records the seed that redraws it. Its file header is the format's spec, with `+CrossCheck`'s for that mode.
2. **The check.** `python3 -I -B Scripts/differential-check.py <folder>` imports `index-check.py`, `coverage-check.py` and `coupling-check.py` once, gives every case to their code, and compares.

Three modes:

- **`build-lines`:** `BuildOutputReader.read(stderr:log:)` against `index-check.py`'s `Accounting`, compared as `build-lines --compare` does.
- **`segments`:** `CoverageSegmentBuilder` and `CoverageLineIterator` against `coverage-check.py`'s `build_segments` and `line_stats`.
- **`crosscheck`:** `CrossCheck.make` against `coupling-check.py`'s `CrossModel`. A case is a scan report that `ReportWriter` wrote from drawn facts, with the product's cross-check of what it reads there: 1,300 of `CrossCheckFactsGen` (`drawn` 700, `withRun` 350, `withReading` 250), 175 planted worlds of each of the four groups, and 300 subsets of the Coupling fixture. The checker reads the report as it reads a scan's, and compares by its own `check_cross_shape` and `compare_cross`; then the script compares the two blocks value for value, which sees what those let pass, such as a null for an absent field. The checker is a third implementation of the items, their fields and order, the summaries and the reading of a report. It isn't one of the rules: it reads them as the product does, so what the two misread alike passes, as a type named at home and in an extension abroad does (a Known limit, `unclassified` in both). The planted worlds judge that part (`CrossCheckWorldPBT`).

The first two modes' generators keep to the checkers' accounted domain by construction: absolute or `@` paths, timing declarations that end with the line's place, valid UTF-8, sorted segment lists in the forms llvm writes. `crosscheck` leaves its checker's domain on purpose in one way: `withRun` draws reports with no `index` run, which the checker refuses. A case the checker's own accounting still fails, or for `crosscheck` one its model has `problems` with, is dropped and counted by reason. The script passes a mode when it compares at least 2,000 cases, drops under 10% of those read, and finds no disagreement outside the allow-list (exit 0; 1 when it doesn't; 2 on bad input, such as a missing manifest or two cases of one `id`). `crosscheck` asks for two things more: at least 2,000 agreeing cases with both sides compared, since a run that gives only a reason checks little, and a check of itself. For that, one value, key or list at a time is changed in copies of agreeing cases, and each change must come out as a disagreement; and leaving out the function records' USRs, which tell local types of one name apart, must show in some case. It must leave no `__pycache__` in `Scripts/`. `Docs/pbt-results.md` gives the commands end to end.

**The allow-list** is data in the script. Each entry names its rule, the decision or defect it waits on, and the side believed. An entry explains a disagreement only when changing that one checker rule to the other side's makes the case agree, so an entry can't hide an unrelated difference. Entries leave when their decision lands: B8 and B14 were decided before the script was written, so it never listed them, and the gap-entry rule left on 2026-12-04, when `line_stats` took `CoverageLineIterator`'s rule. A disagreement the checker should own is fixed in the checker, with an example; one SwiftStats should own becomes an example test.

## The compiled batch

The properties and the differential work on facts that a generator made. The compiled batch asks the same questions of real tool output: it writes small Swift packages, runs `swiftstats scan --index` on each, and compares the scan with answers written beforehand. It is run by hand, like the differential, because every package is a build. Round 2's PR 7 added it (2026-12-29).

1. **The cases.** `Scripts/coupling-plots.py` holds the cases and the packages they are written into. A case is a few lines of Swift that name types in one known way. Its answer gives, for each pair of types, the index row's mask, whether SwiftCodeMetrics has the edge, and the kind of the edge's and the referrer's item.
2. **The run.** `Scripts/coupling-batch.py` writes, scans and judges each package, then runs `coupling-check.py`'s four modes on it, or three where its `syntax` mode can't take the scan. Its docstring has the judgements, the commands and the exit codes.

**When to run it.** Before merging a change to one of these: `CrossCheck/`, `Index/ReferenceSite.swift`, `Index/TypeEdge*.swift`, `Index/TypeOwnership.swift` or `Coupling/SyntaxTypeJoin*` (all in `Sources/SwiftStatsCore`), the SwiftCodeMetrics pin, or the toolchain.

**Where the answers come from.** An answer is written from a sentence of `Docs/m7b-design-v2.md` or of SwiftCodeMetrics' `Docs/Spec.md`, and names its line. Never copy one from a scan: that would only show that SwiftStats agrees with itself. When a run disagrees, read the cited line first. Change the answer only when a sentence says it was wrong; otherwise the product is.

**Four sets of cases.**

- **Rows**, by hand: cases for the causes the design names, for past bugs, and for layouts that need a package of their own (cycles of targets, plugins, executables, test targets, files left out).
- **The cover**, generated: the ways to write a type, the places it can stand and the declarations around it, so that every two of them that can meet do so at least once. A second part puts the named type inside another type, in private code and in another target.
- **The pairs**, generated: two mentions of one type, for every two of nine classes and four places of the second. A second mention in another target is never through a typealias or in an inactive `#if`, since neither side has anything of it there. The 44 pairs with the shape of a known limit are left out.
- **The limits**, by hand: each known wrong answer beside the right one, with a control. Today's answer passes and is counted. When a limit comes out right, the run fails until the list is updated, so the list can't go stale. Only the limits reach `noIndexValue` and `noSyntaxValue`.

The cases are the same in every run. Their counts are written in the file, and the self-check counts again.

## Calibration

Every named property must detect a planted defect in its subject (D15), always in a scratch copy, never in the working tree.

- **SwiftMutator first.** One run per PR, with all ten operators, over the source files the PR's property closures call, each mutant running the PR's property, meta-test and example suites for those subjects. A property counts as calibrated when it detects an operator mutant in its subject through a law issue.
- **Reading the logs.** Who detected a mutant is read from its whole log, since `killedBy` stops at 20 names. Only a test that calls `propertyCheck`, or a named property's `@Test(arguments:)` walk (P4.3, P12.7), counts as a property; meta-tests never do. On this toolchain an issue's message is on a `↳` continuation line, so a reader of the issue line alone would count every unfired antecedent as a law failure.
- **Hand-planted defects** where no operator fits: a dropped refusal, a swapped tie-break, a removed bound. Each is applied as a patch in scratch and the property run 20 times with `--no-parallel`. Where the defect can be written as a function, a `PlantedDefect` meta-test keeps it in the tree, and the property's Oracle line names what it detected. PR 7's P12.4 and P12.7 properties are the exception: their Oracle lines point to the PR's working notes, so `Docs/pbt-results.md` lists their planted defects.
- **The rates.** 20 of 20 runs for a conditional or rare-antecedent property. 1 of 1, plus its meta-test, for a totality or round-trip property. An argument test draws nothing, so 1 of 1 per planted defect is its whole bar.
- **Survivors** are triaged as equivalent, outside every law by design, a property gap, an example gap or a product question. Each PR closed its gaps that needed no decision in a tests-only commit at its end, and listed the rest for the owner.

The properties that meet the rule only in part are named in `Docs/pbt-results.md`.

## What a found defect does

1. Read the shrunk counterexample as a hypothesis, and check that it fails for the original reason.
2. Reproduce it from its seed or trace (above).
3. Fix it with an example seen to fail first, in its own commit, before the property that found it lands (D8). The shrunk input becomes a named example calling the same check: a `CorpusEntry` in the build output, configuration and git output suites, a named example test elsewhere.
4. If the right behaviour needs the owner's decision, don't fix it: narrow the generator by a commented assumed bound naming the defect, and pin today's behaviour in a deterministic example under `withKnownIssue` (D17). The pin comes off when the decision lands.
5. An inferred defect that an example shows to be correct closes as not reproduced, with that example.

Never pin a seed, retry, or raise a time limit to make a failure go away. The change of 2026-12-23 (issue 68) isn't such a raise: a check still has its minute, now counted in its own work instead of the wait behind other tests too.

## Dropped and deferred

- **The store's full tier (U4).** P12.2 (stored JSON models), P12.3 (hand-written `Codable` types), P12.5 (save twice replaces), P12.6 (the downgrade walk) and a snapshot generator were left out. No review in M2 to M7 found a defect a store round trip would catch, and the per-version downgrade tests already exist.
- **Beyond the five groups (U3).** The owner chose E1 (effect convergence) and E2 (type nesting), to be built as PR 8, after this plan's PR 7. Neither is built yet. E3 to E7 were left out, so no property reached B7 (percent rounding) or B13 (Markdown escaping). The owner decided both on 2026-12-04 (U14, U15), and examples test them.
- **Optional properties not built:** P4.6 (moving a file within its module), P7.5 (`Distribution`'s nearest rank) and the failed-build reason builder. None has a past bug.
- **Dropped in design v2:** P10.1's reference matcher, P9.3, P15 (C99 name shapes, which would pass M7's own wrong rule), and P5.2, P5.3 and P5.6 (P5.3 was false before U7). P9.1 folded into P15.1, and v1's P8 became E2.
- **Differential modes not wired:** `anchors`, since `ByteAnchor` ports the same checker code, and `results`, which duplicates P3.5's model. The whole-package checker modes stay milestone checks, but for `coupling-check.py`'s `crosscheck`, wired in on 2026-12-24. All four of `coupling-check.py`'s modes also run on the compiled batch's packages (`syntax` on all but one).
- **libFuzzer (`Fuzz/`, D16).** Not built. Xcode's Swift 6.4.2 rejects `-sanitize=fuzzer`, and swift.org's 6.4.1 toolchain supports it. When to build it is U12, still open; the design recommends after PR 7. `Tests/Fixtures/FuzzRegressions/` is reserved for its regressions.
- **Upstream reports (U16).** The engine's `#require` double issue and surrogate trap are the owner's to file, if wanted.

## Where the build differs from the plan

- **Selection by name.** The plan selected suites with `--filter tag:pbt`, which matches nothing in `swift test`. The `PBT` suffix does the job, and only property suites carry it; `ComparatorLawTests` and `SyntaxCouplingBuilderRawTests`, both walks, are the two property suites without it.
- **The scale has a ceiling** of 10,000, so `runs(_:)` and the time limit can't overflow.
- **The first failing input is latched per check,** not per test (`FirstFailureLatch`), so a test run again in one process prints again.
- **Time.** D4's budget (5 s of wall time over the suite's median, and no property over 1 s) was replaced twice: by an A/B with a 10 s figure for the whole plan (2026-11-28), then by per-test caps of 1, 5 and 20 s with the A/B reported, not gated (2026-11-30 and 2026-12-01).
- **Run counts rose.** The corpus relations run 100, not 25, placement 200 and anchoring 100, after the owner raised the caps for parsing properties (2026-11-30). M1's chains run 50, not 25, since 25 runs would miss renumbering with chance about 6.3 × 10⁻⁴. Every count is justified in its comment.
- **Limits count work, not waiting** (2026-12-23, issue 68). The design gave each test a minute on the wall. On a busy machine laws that hold failed on it, so the soak walks, and then the one property that awaits a fixture's scan (2026-12-18), got longer limits of their own. All have one rule now (see Run counts, time limits and long runs).
- **The D14 count meta-tests draw 1,000.** Eleven corpus and placement meta-tests first drew 45 to 400 to stay under 1 s; once the owner raised their cap to 20 s (2026-11-30), all draw 1,000. Three structural checks in `MergeGenTests` and `MergeChainGenTests` draw 100, and `CheckerBuildGen` and `CheckerSegmentGen` have no meta-test. Some run counts were sized from a class's rate over 200 seeds, not one seed's count, and those of the cross-check's planted worlds from rates over 50,000 draws.
- **Extra examples moved out, with exceptions.** Mutation-gap regressions took several properties past D9's three examples; the hardening PR moved the extras into `*ExampleTests` suites. Five properties still keep more named examples calling their check. P12.1's round trip keeps five (`emptyReportReadsBack`, `pageBoundaryReadsBack`, `zeroLengthRefused`, `wholePagesBelowRefused`, and `sliceReadsBack` from the 2026-12-04 decisions), and so does P12.7's mirror (`renameMirrors`, `reflowedRenameMirrors`, `usrRenameMirrors`, `grownMirrors`, and `newerOnlySharedKeyMirrors` from the decisions). P12.7's self-diff keeps four (`sharedKeySelfDiff`, `unknownIdentitySelfDiff`, and `sharedKeyLaterRules` and `sharedKeyCopiesSelfDiff` from the decisions). P4.12 (`FunctionIdentityPBT+Renames`) and P3.6 (`ResultsFilePBT+Refusal`) keep four. P14.1 keeps three and a walk over its corpus.
- **Planted defects are kept as meta-tests, not patches in the docs.** The plan recorded each hand-planted diff in `Docs/pbt-results.md`. The patches stayed with each PR's working notes outside the repository. The tree keeps the `PlantedDefect` meta-tests, and each Oracle line names what its property detected, except P12.4's and P12.7's four, whose planted defects `Docs/pbt-results.md` lists.
- **The model tests** (PR 6), each departure stated in the code:
  - the store's held-side commands are walked, not sampled, since a fresh store costs about 40 ms;
  - "H's total row removed" and "H's index read failed" are read per carry;
  - the index carry's skipped readers are commands of the model only;
  - `choose` and `retestUncovered` are separate commands, so each half of the retest condition is drawn alone;
  - "merging the same run twice changes nothing" is read as merging the run again onto its own merge;
  - the coverage carry's warnings are compared as sets, since the code keeps the scan's own warnings, sorted; the plan's "H's warnings followed by the notice" was wrong.
- **`MergeModel` follows an amended header.** Two of `MutationMerge`'s header rules read two ways; the decisions PR amended the header to say what the code does, and the model follows it. Since 2026-12-08 the model normalises paths with the product's own helper, `NFC.normalized`, the standard library's NFC, which `NFCTests` pins with fixed bytes. It keeps its own order.
- **More optional properties.** The decisions PR added one property for each rule it decided where a law fits: P3.2, families, key forms, key model, test case classes, `unspecialized` and the finding order.
- **P12.1** adds a format clause: deflated bytes are raw DEFLATE, judged by the Compression framework's one-shot decoder. A wrong length must throw `StoreError.corruptReport`. That was first the type the code threw, since `inflate`'s doc named no error; since the 2026-12-04 decision `inflate` throws it for any bytes it can't decode and its doc says so, so the totality law requires it too. The drawn bytes are indexed from 0, as the store gives them. `inflate` once trapped on a slice that isn't; since the same day's fix it reads from `startIndex`, and the round trip's `sliceReadsBack` covers a slice.
- **P12.4** is two properties: the round trip, and the rows' normal form (normalising twice, or over reordered lists, changes nothing, and keeps each block's contents). The contents clause was added because the expected value is built with the store's own row code.
- **P12.7** takes 14 Samples and 9 pairs. Four variants were added: `shapesReflowed`, a one-line body renamed and laid out over four lines, without which no pair could expose B19; `shapesGrown`, two functions grown, so the mirror covers function deltas and an example their order; and, after the mutation run, `sharedAccessorKey`, a computed property's accessors split over two files so two families hold one key, and `fixtureUnresolved`, mutation results that leave a file out. The shared key's bodies were one stripped line each, because rule 4 matches longer ones by their hash. Since the 2026-12-04 decision that rule 1 leaves a shared key to the later rules, the Sample adds a second property whose two accessors have distinct two-line bodies, and the self-diff model expects rule 4 to match them. The symmetry clause was built once U7 decided "both sides". It compares each pairing's files too, and requires that an added or removed family name only its own side's file. Rule 1's shared-key warnings are compared both ways, since the same day's decision warns of a key on either side; the mutation-gap warning names a side and isn't. A self-diff passes the same-snapshot flag `SnapshotWorkspace.diff` sets, so a run with no build identity compares with itself, as decided that day.
- **The differential.** The exporter isn't a property suite and carries no tag. The allow-list holds B9 only. The gap-entry rule on a run line was listed until its decision on 2026-12-04; B8 and B14 were decided first, and B15 can't occur without the `anchors` mode. Drops follow every test the checker's `report_accounting` makes, and for `crosscheck` the checker model's `problems`. No `crosscheck` case has a module pair with two `conditions`, so their order isn't compared. Two divergences of `build-lines` stay out of the domain: ESC followed by a character below 0x40, which Swift takes as an escape and the checker doesn't, and interface-buffer places, checked by hand instead.
- **B16** was fixed in the checker: `index-check.py` writes JSON with `ensure_ascii=True`.
- **B37 was found by P4.10's law** in the hardening PR. No operator mutant can make P4.10 fail, so its calibration rests on B37 and planted defects.
