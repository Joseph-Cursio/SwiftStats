# Property-based testing results

**Date:** 2026-12-04 · **Toolchain:** Apple Swift 6.4.2 (Xcode 27.2), macOS 27.2.1 · **Machine:** Apple M3, 8 cores · **Git:** 2.54.0 (Apple Git-157) · **Tools:** swift-property-based 2.1.0 (`fbc0b8b`, test target only), SwiftLint 0.65.1, Python 3.14.6 for the checkers, SwiftMutator for calibration

Scope: the property-based testing plan (design v2, decisions in its §11 and after). It landed on `main` as nine pull requests: PR 1 (#16, known defects), PR 2 (#17, the engine and the parsers), PR 3 (#18, more parsers), PR 4 (#19, identity), #20 (P2.3's law), PR 5 (#22, placement), the hardening PR (#23), PR 6 (#24, model-based tests) and the decisions PR (#25). PR 7 (the store tier, the batch differential and this record) is measured here on `main` at `07526c7` plus PR 7's working tree. Every property lives in `Tests/SwiftStatsCoreTests/PBT/`, in a suite whose name ends in `PBT`. E1 and E2 (U3) are PR 8's, so nothing of section 4.6 is here.

## Done-when

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | swift-property-based on `SwiftStatsCoreTests` only; a consumer resolves none; nothing under `Sources/` imports it | Met | `Package.swift` names the product on the test target only. 0 files under `Sources/` import `PropertyBased`. The scratch consumer of step 5b resolved no swift-property-based. |
| 2 | The named properties pass at the default count, calibrated | Met | Every named property is in the tables below with its `@Test`, its run count and its calibration. Three serial runs passed, and the full `swift test` passes on the final tree: 2,068 tests in 343 suites, 558 known issues (the count of planted-defect known issues varies a little from run to run). On `main` at `fe4828b` it passed with 2,084 tests in 345 suites and 556 known issues. After PR 7's eleven decisions (2026-12-04) it passes with 2,105 tests in 345 suites and 557 known issues: the four pins the decisions settled took out six, and planted defects, which record known issues by design, added seven: six from the new ones, and one from an old one that P12.1's tighter totality law now also catches. With M7b's suites (2026-12-10, step 10's tree), the full `swift test` passes with 2,550 tests in 395 suites and 602 known issues. |
| 3 | Form: display name, five-line doc, tags, time limit, one `propertyCheck`, the subject called in the `@Test` body | Met, with the exceptions named | Checked per PR by review, and for all 73 property tests by a script in PR 7's audit. The scan below records each property test as kind property. Four properties kept four named examples, and P14.1 three plus a corpus walk; `pbt-design.md` lists them under "Where the build differs from the plan". The 2026-12-04 decisions added examples: P12.1's round trip and P12.7's mirror keep five now, and P12.7's self-diff four. |
| 4 | Calibration, in scratch: 20 of 20 for conditional properties, 1 of 1 plus the meta-test otherwise | Met, with the exceptions named | Per PR, below. P3.7b's one law mutant reads 13 of 20; P4.10 rests on B37 and planted defects; P12.1's totality misses three planted defects outside its law, and m5 only through its antecedent. P12.7's mirror detected no mutant in the run; re-applied after PR 7's test fixes, four operator mutants each fail it. |
| 5 | Time | Replaced; the A/B is reported | Decided on 2026-11-28 and 2026-12-01: per-test caps, and an A/B that is reported, not gated. No test is over its cap. PR 7's A/B reads +10.9 s, over the 10 s figure, reported and not gated. See "Time". |
| 6 | Long run at scale 100 passes twice | Met | Both runs passed: 1,059.5 and 897.8 s real. Two more on the final tests passed: 1,004.3 and 917.6 s real. See "Soak". |
| 7 | Every section-0 row fixed, decided or closed | Met | Every row from B1 to B37 is closed. B29 (U17), B7 (U14) and B13 (U15) were decided after PR 7, on 2026-12-04, and settled with examples. E5 and E7, which U3 left out, are still not built. B9 is pinned by an example (`separatorLineNotBlank`). PR 7's eleven questions, none numbered, were decided on 2026-12-04, each settled in its own commit. See "Section 0" and "Open questions from PR 7". |
| 8 | Differential: 2,000 cases compared per mode, under 10% dropped, 0 disagreements outside the allow-list, no `__pycache__` | Met | 2,000 compared in each mode, 0 dropped, 0 disagreements outside the allow-list. After the gap-entry decision (2026-12-04), both modes agree on all 2,000 with nothing allow-listed. See "Differential". |
| 9 | Hygiene | Met | `swift build --build-tests` gives 0 warnings. Strict lint 0. The one `swiftlint:disable` is a fixture string in `GeneratedCodeTests`. No `.fixedSeed(` and no `unicodeScalar(in:` in any Swift file. |
| 10 | Dogfood, observed | Observed | A scratch scan with swift-infer 1.160.0 on PATH and no `.swiftstats.yml`: 57 candidates `testedBy: handwritten`, P12.1's `deflate` and `inflate` among them. See "Dogfood". |

## How the numbers were taken

- Serial times: three runs of `swift test --skip-build --no-parallel --filter 'PBT$'`. Each run: 431 tests in 22 suites passed, in 32.48, 32.97 and 32.70 s (real 34.9, 35.0 and 34.8 s, load average 2.1 to 2.5). The property tests alone took 27.7, 28.2 and 27.9 s.
- Generator meta-tests: two runs of the `*GenTests` suites, serially. Each: 151 tests in 37 suites passed, in 87.74 and 89.78 s.
- A time below is the lowest and highest of the three runs, in seconds. Caps: 1 s for a property that parses nothing, 5 s for one that parses, places or saves to a store, 20 s per meta-test.
- After PR 7's eleven decisions (2026-12-04), three more serial runs: 437 tests in 22 suites passed, in 34.26, 33.96 and 34.08 s (real 36.4, 35.8 and 35.7 s, load average 4.7 to 9.8). P3.2's time below is from those runs. The other properties the decisions changed, P12.1's two and P12.7's two, stayed within 0.01 s of their ranges.
- v0.2.19 (2026-12-08) added the history keys `fix_body_patterns` and `fix_body_exclude_patterns` to the configuration generators: a valid `history` section draws all four pattern lists, and the unknown-key, repeated-key and null faults know the two new keys. Run counts are unchanged, and `ConfigGenTests` pins the redrawn class counts; every class is still reached. Three serial runs of `swift test --skip-build --no-parallel --filter 'ConfigurationPBT|HistoryRecordPBT'` (load average 3.4 to 5.5) gave P11.1 0.60–0.64 s, P11.2 0.81–0.82 s, P11.3 0.43–0.45 s and the new `recordedListsReadBack` 0.01 s. These are the P11 times now, a little above those below. `ConfigGenTests` took 1.08 s. A path given null is now drawn from 36, not 34. The shares were measured again over 200,000 texts from 200 seeds, and `ConfigurationPBT`'s doc comment gives the new figures. The shares didn't all fall by the same amount. `collectors` is still the rarest at 1.18% (2,351 texts), so a run misses it about 2.4 × 10⁻⁵ of the time. `history` now holds eleven keys that can drop it, and fell from 2,741 texts (on the earlier seeds) to 2,383 (1.19%, missed about 2.1 × 10⁻⁵). The rarest antecedents of P11.1 came in 3,338 and 3,478 texts, so D14's bound of 1.57% still holds.
- M7b step 2a (2026-12-09) added the Coupling fixture, 27 Swift files (the manifest and 26 sources in seven targets), one of them a third file starting with a byte order mark. `SourceCorpus` went from 123 files (71,832 bytes) to 150 (94,013 bytes) in fifteen packages, and `CorpusTarget` from 53 targets to 61. Every corpus meta-test was redrawn and pins the new counts, and so does every doc comment that quotes them (P4.1, P4.2, P4.4, P4.5, P4.8, P4.9, P4.10, P4.11, and the `SourceCorpus`, `WrapGen`, `LiteralEditGen`, `TriviaEditGen` and `EndingGen` notes). Run counts are unchanged, and every required class is still reached under D14's 10⁻⁶: the rarest is P4.1's edit inside an `#if` condition or extension header, 232 of 1,000 (`(1 - 0.232)^100`, about 3 × 10⁻¹²), and P4.2's, a record stretched, 223 of 1,000 (about 10⁻¹¹). One class is no longer drawn from the seed, P4.5's literal no record's body holds (3 before), and one is new, P4.9's `wrapped: enum` (2); neither is required. The headed files `TriviaEditGen` aims at went from 4 to 8, the file-scoped wrap sites stayed at 6. Two serial runs of the 151 meta-tests took 88.38 and 88.27 s, the slowest still P4.9's wrap cases at 12.48 and 12.45 s; one serial run of the `PBT$` suites took 37.12 s (440 tests), every property under its cap, P4.3 0.66 s over its 150 files.
- M7b step 6b (2026-12-09) added the index collector's ninth carry rule, `edges:`, and with it the index carry catalogue's `indexEdgesRule` perturbation, which drops the option, as every M7 run lacks it, so its refusal reads "was collected without an `edges:` rule (before M7b)". `IndexCarryGenTests` pins the redrawn census: `indexEdgesRule` in 88 of 1,000 cases, 44 unheld pairs, and every class still reached. Run counts are unchanged. The rarest required class, a record check failing with a family check, went from 136 of 1,000 to 143, so `modelRuns`' 110 miss it with chance `(1 - 0.143)^110`, about 4 × 10⁻⁸; the others the property requires are now 188, 275, 448, 757 and 917, and `IndexCarryPBT`'s doc comment gives every figure. Two planted defects are new, `indexEdgesRule` left out of the comparison and `edges:` checked before `types:`, and both are caught.
- M7b step 7 (2026-12-10) added the cross-check, `CrossCheckPBT`'s first two properties and `CrossCheckFactsGen` with its census (`CrossCheckFactsGenTests`, 40 labels from 1,000 draws of `Xoshiro(seed: (1, 2, 3, 4))`: items per family and kind, rows per reference class, shared keys, conditional pairs and system modules). Every kind M7b produces is reached; the rarest is `crossModuleCycle`, 15 of 1,000, then `implicitOnly` 25 and `implicitMemberCase` 28, and a cycle item comes in 109. The seven fan-out kinds are never drawn, as M7b produces none. Three serial runs of `swift test --skip-build --no-parallel --filter 'CrossCheckPBT|CrossCheckFactsGenTests'` (load average about 2.1 to 2.6): 8 tests in 2 suites passed in 3.57 to 3.71 s. `classificationMatchesReference` took 1.02–1.03 s, over the 1 s cap for a property that parses nothing; its runs were not cut (D14 needs about 920 for `crossModuleCycle`), and the time is two `CrossCheck.make` calls, the reference and the generator, each spread over many small functions in a debug build. The census meta-test took 0.43 s and the shuffle meta-test 0.36 s. Two planted defects applied together, the last kind in list order taken for the first and `nested` rows counted as referrers, fail both properties; each alone was not tried.
- Step 7's review (2026-12-10) amended rules 8, 12 and 23 (design erratum E8) and widened `CrossCheckFactsGen`: a private, so file-scoped, `Core.Outer.Hidden` in the pool; `SwiftShims` among the imports; sometimes `implicit` OR-ed into a row's class, so `implicit` sits beside a plain mention (a rule 25 broadened to "has `implicit`" is now caught by `classificationMatchesReference`, where before only the fixture's E5 caught it); sometimes `Outer` naming a type through a `typealias` edge and `Outer.Inner` naming the same type; and sometimes `Core.Alpha` and `Ext.Delta` naming each other in the index. The census has 44 labels now, the four new ones an implicit edge with a plain mention (113), a file-scoped type (901), an enclosing alias (95) and a toolchain import (297), all four required antecedents of `classificationMatchesReference`. Without the cross-module pair, `crossModuleCycle` fell to 10 of 1,000 under the redrawn values, too rare for 1,000 runs under D14; with it, it comes in 45, and the rarest kinds are `implicitOnly` and `implicitMemberCase` at 37 (`(1 - 0.037)^1000`, about 4 × 10⁻¹⁷). Run counts are unchanged. Three serial runs of the same filter (load average about 2.8 to 2.9): 8 tests in 2 suites passed in 3.76 to 3.93 s; `itemsAreTheSymmetricDifference` 0.25–0.26 s, `classificationMatchesReference` 1.11–1.14 s, the fixture examples 0.72–0.96 s, the census 0.47–0.48 s and the shuffle meta-test 0.38–0.39 s. Nine planted defects, each alone in a scratch copy, are each caught: rule 25 broadened, the cycle derivation's conditions 2 and 3 each dropped, rule 12's relaxation reverted or made to ignore files, rule 23's enclosing alias dropped or its dot dropped, rule 8's toolchain modules dropped, and a syntax edge's null position left out.
- M7b step 9 (2026-12-10) added Group 6's other twelve properties, two generators with censuses, and their examples and meta-tests. `SyntaxModuleGenTests` draws 1,000 drafted packages from `Xoshiro(seed: (1, 2, 3, 4))` and pins 27 labels. The rarest are two local types sharing a name (83), two cycles of one size (93), a cycle of three or more (164) and a twin declaration (183). Its 1,000 pairs reach a type added 192 times, a kind changed 299, a reference added 337 and a type removed 428. `IndexVariantGenTests` pins 7 labels over 1,000 variants: the Coupling and Index fixtures 498 and 502 times, each edit action 757 to 773, no edit 76 and the most edits 75. Three serial runs of `swift test --skip-build --no-parallel --filter 'SyntaxCouplingPBT|SyntaxCouplingStorePBT|TypeDiffPBT|TypeEdgeMaskPBT|CrossCheckPBT|SyntaxModuleGenTests|IndexVariantGenTests|TypeReferenceAttributionTests'` on the final tree each passed 54 tests in 8 suites with 35 known issues, in 33.81, 33.90 and 33.84 s (real 35.5, 35.5 and 36.0 s, load average 3.7 to 13.5, falling after a full run). Group 6's times come from these runs. The two corpus walks' totals come from three earlier verbose runs, before the twin change, which doesn't touch them. Those earlier runs took 34.81 to 35.18 s, with 53 tests and another process running. Two serial runs of `--filter 'PBT$'`, before the twin change, passed 480 tests in 28 suites with 593 known issues, in 70.08 and 70.89 s (real 71.9 and 72.6 s). The step's review added ten examples to these suites and one to `TypeCyclesTests`: two serial runs of the eight suites then passed 64 tests with 35 known issues in 36.76 and 37.41 s, and two of `--filter 'PBT$'` 489 tests in 28 suites with 593 known issues in 71.22 and 73.34 s (load average 3.6 to 22.7, falling after the A/B).
- The M7b audit fold (2026-12-10) amended rule 1 (design erratum E9): a syntax-only pair to `SwiftShims` or `Builtin`, with no target of that name, is `systemModule` even when every import behind it is conditional. The reference changed with the code, and `CrossCheckFactsGen`'s census redrew three counts: `buildConfiguration` items 416 → 356, `systemModule` items 328 → 376, `pluginTarget` items 768 → 769 (a plugin's conditional toolchain pair now reaches rule 2). Run counts, pools and rates are unchanged. With the code's rule reverted, `classificationMatchesReference` fails beside the `toolchainModules` example.
- Run counts are the base counts in the source. `SWIFTSTATS_PBT_SCALE` multiplies them.
- Calibration counts are SwiftMutator's "detected by a law" counts. They come from each PR's mutation run, and for PR 2's and PR 3's suites from the hardening PR's re-run with the fixed issue parser. "Only it" means no other test killed the mutant.

## Properties

### Group 1: parsers of tool output

| Property | `@Test` (file) | Subject | Runs | Calibration | Time |
|---|---|---|---|---|---|
| P1.1 | `readingIsTotal` (BuildOutputPBT.swift) | `BuildOutputReader.read`, `TimingMapper` | 100 | 91 law detections. TimingMapper 173:44; 241:9, 245:20, 257:9 and 269:20 at 20 of 20 (hardening); SourcePaths 120:9, 148:76 and 149:20 at 20 of 20 (decisions PR) | 0.21–0.23 |
| P1.2 | `timingLinesAccounted` (+Timing) | the `ms<TAB>` rule | 100 | 64. BuildOutputReader 104:31 | 0.22–0.23 |
| P1.3 | `hundredthsAreExact` (+Hundredths) | `BuildLineGrammar.hundredths` | 300 | 21. BuildLineGrammar 135:67 | 0.01 |
| P1.4 | `renderedEntriesReadBack` (+Timing) | the timing grammar | 300 | 31. BuildLineGrammar 113:26 | 0.02 |
| P1.5 | `diagnosticsReadAsWritten` (+Diagnostics) | the diagnostic reader | 180 | 123. BuildLineGrammar 270:95 | 0.38–0.40 |
| P1.6 (optional) | `escapesChangeNothing` (+Escapes) | `BuildLineEscapes` | 100 | 27. BuildLineEscapes 29:27 | 0.41–0.45 |
| P1.7 | `lineBreaksChangeNothing` (+LineBreaks) | `lines(of:)` | 100 | 6. BuildOutputReader 80:52 | 0.21–0.24 |
| P1.8 | `splitReadsAsHalves` (+Split) | the reader's state across lines | 100 | 50. BuildOutputReader 137:19 | 0.25–0.29 |
| P1.8 | `moveLeavesEntryOut` (+Split) | the log's timing rule | 100 | 53. BuildOutputReader 99:25 | 0.26 |
| P3.1 | `keysReadBack` (MutantKeyPBT.swift) | `MutantKey(spelled:)` | 300 | 15. MutantKey 70:32 | 0.01 |
| P3.2 (optional) | `keysStrictlyOrdered` (+Order) | `MutantKey.<` | 1,500 (1,000 before 2026-12-04) | MutantKey 118:73 (`<=` 1 of 1, `!=` 20 of 20) and 119:79 at 20 of 20, and four hand mutants of `<` at 20 of 20 (decisions PR). After the NFC decision, planted in `<` at 1,500 runs: the `String` tuple back, operators alone as `String`s, operator and occurrence swapped, and line and column swapped, each at 20 of 20 | 0.33–0.34 (0.18 at 1,000) |
| P3.3 | `acceptedSpellingsRespell` (+Spellings) | `MutantKey(spelled:)`, `spelled` | 300 | 11. MutantKey 70:19 | 0.02 |
| P3.4 | `unreadableLinesSkipped` (ResultsFilePBT.swift) | `MutationResultsFile` | 400 | 65. MutationResultsFile 50:49; +Lines 116:121 and 116:33 at 20 of 20 (hardening) | 0.18–0.20 |
| P3.5 | `mutantsAreTheModels` (+Mutants) | the results reader | 220 | 36. +Lines 116:121 | 0.10 |
| P3.6 | `refusedExactlyByTheRules` (+Refusal) | the refusal rules | 600 | 15. MutationResultsFile 64:9; four negative-occurrence mutants at 20 of 20, Reader 136:91 at 15 of 20 (decisions PR) | 0.34–0.35 |
| P3.7 (optional) | `appendedGarbageOnlySkipped` (+Changes) | the results reader | 300 | 6. MutationResultsFile 50:45 | 0.30–0.32 |
| P3.7 (optional) | `reorderedMutantsKept` (+Changes) | the results reader | 400 | 1. MutationResultsReader 88:46, at 13 of 20 | 0.41–0.42 |
| P2.1 | `linesFollowTheRule` (CoveragePBT.swift) | `CoverageLineIterator.lines(of:)` | 200 | 44. CoverageLineIterator 84:35 | 0.28–0.31 |
| P2.2 | `segmentsGiveInnermostCounts` (+Segments) | `CoverageSegmentBuilder` | 110 | 100. CoverageSegmentBuilder 44:37 | 0.04 |
| P2.3 (optional) | `linesMoveOneWay` (+Monotone) | builder and walk | 180 | 47. CoverageSegmentBuilder 115:44 | 0.03–0.04 |
| P2.4 (optional) | `runsExpandToLines` (+Records) | `CoverageFileRuns` | 100 | 9. CoverageFileRuns 15:38 | 0.01 |
| P2.5 | `deduplicatedKeepsLargest` (+Records) | `deduplicated` | 100 | 4. CoverageRecordLines 23:43 | 0.01 |
| P2.6 | `decodingIsTotal` (+Export) | the export decoder | 300 | 14. CoverageCount 21:20 | 0.06–0.07 |
| P9.2 | `entriesNameTheirFirstFault` (PeripheryOutputPBT.swift) | `fields(of:)` | 450 | 16. PeripheryFields 44:19 | 0.10 |
| P9.4 | `placesReadBack` (+Places) | locations and hints | 300 | 17. PeripheryOutput 220:34 | 0.03 |
| P10.2 | `globsKeepTheirShape` (GlobPatternPBT.swift) | `GlobPattern` | 800 | 31. GlobPattern 73:35 | 0.06 |
| B27 (optional) | `directMatcherAgreesWithTheRegex` (+Agreement) | the direct matcher | 1,100 | 49. GlobPattern 85:41 | 0.07–0.08 |
| P11.1 | `anyTextReads` (ConfigurationPBT.swift) | `SwiftStatsConfiguration.parse` | 900 | 74. +History 177:75; MutationOptions 90:93 at 20 of 20 (hardening) | 0.57–0.61 |
| P11.2 | `boundsHoldAtTheirEdges` (+Bounds) | the stated bounds | 36 per edge, 41 edges | 117. +History 90:16 | 0.76–0.80 |
| P11.3 | `faultyKeysRefused` (+Keys) | the key checks | 900 | 82. SwiftStatsConfiguration 127:84 | 0.42–0.44 |
| optional (v0.2.19) | `recordedListsReadBack` (HistoryRecordPBT.swift) | `HistoryOptions.recorded`'s lists, read back by the configuration | 100 | No SwiftMutator run. Seven planted defects at 1 of 1: the old ` \| ` join, an unquoted flow list, an undoubled quote, a single-quoted line break, a single-quoted DEL, a normalized pattern and the wrong key | 0.01 |
| P14.1 | `hunksReadBack` (GitOutputPBT.swift) | `GitChanges.hunks(inDiff:)` | 330 | 42. GitChanges 105:9 | 0.25–0.26 |
| P14.2 | `listingPathsReadBack` (+NameStatus) | `MutationChanges.changedPaths` | 300 | 12. MutationChanges 85:39 | 0.02 |
| P15.1 | `cloneEdgesMap` (IntegerEdgesPBT+Clones) | clone mapping | 350 | 40. CloneMapper 142:73 | 0.04 |
| P15.1 | `resultsEdgesMap` (+Results) | results keys | 500 | 29. MutantKey 45:65 | 0.13–0.14 |
| P15.1 | `lintEdgesMap` (+Findings) | lint places | 150 | 12. SwiftLintAdapter 106:20 | 0.02 |
| P15.1 | `outskirtsEdgesMap` (+Outskirts) | outskirts locations | 100 | 34. PeripheryOutput 63:50 | 0.02 |
| P15.1 | `timingEdgesMap` (+Timings) | timing lines | 150 | 28. BuildOutputReader 58:55 | 0.02–0.03 |
| P7.1 (optional) | `exactReadsBack` (MarkdownNumberPBT.swift) | `MarkdownNumber.exact` | 300 | 17. MarkdownNumber 63:18; a planted dropped zero at 20 of 20 (step 5b) | 0.01 |
| P7.2 | `formatsAreTotal` (MarkdownNumberPBT.swift) | `value`, `perThousand`, `seconds` | 100 | 27. MarkdownNumber 21:21; B2 reverted at 20 of 20 (step 5b) | 0.00 |

P7.2 guards B2, so done-when 2 names it among the properties guarding a section-0 defect. P7.1 is optional.

### Group 2: identity under trivia-only edits

| Property | `@Test` (file) | Subject | Runs | Calibration | Time |
|---|---|---|---|---|---|
| P4.1 | `triviaKeepsIdentity` (FunctionIdentityPBT.swift) | the collector, over the corpus | 100 | FileContext+Spans 68:95, 75:22 and 75:68 at 20 of 20, by the range clause (hardening) | 1.07–1.13 |
| P4.1, soak | `ownSourcesKeepIdentity` (FunctionIdentityPBT.swift) | every file of SwiftStats' sources | 25, only at scale above 1 | runs in the soak only | skipped at scale 1 |
| P4.2 (optional) | `blankLinesMoveLines` (+Lines) | the collector | 100 | +Syntax 132:62 at 20 of 20 | 0.65–0.70 |
| P4.3 | `markMovesFirstLine` (+Marks), a walk, not a `propertyCheck` | `SourceDecoding` | 150 fixture files | SourceDecoding 64:83 at 20 of 20 | 0.66 (M7b step 2a, one run) |
| P4.4 (optional) | `trailingCommaKeepsIdentity` (+Commas) | `CanonicalText` | 100 | CanonicalText 50:41 at 20 of 20 | 0.73–1.08 |
| P4.5 | `literalMovesItsHolders` (+Literals) | `BodyHash` | 100 | BodyHash 28:9; +Syntax 152:68, 152:73, 153:44, 157:40 and 165:69 at 20 of 20 (hardening) | 0.90–0.96 |
| P4.7 | `collisionsResolve` (+Collisions) | `KeyCollisions.resolve` | 200 | KeyCollisions 67:68; KeyForm 102:36, 106:37 and 106:42 at 20 of 20 (hardening) | 0.10–0.11 |
| P4.8 | `crlfKeepsHistory` (+Endings) | `HistoryParser`, `GitChanges.hunks` | 100 | 53 mutants at 20 of 20 by law (hardening) | 1.06–1.12 |
| P4.9 | `wrappingAddsTheCondition` (+Wrapping) | the collector's `#if` keys | 100 | +Records 117:78 at 20 of 20 | 1.53–1.67 |
| P4.10 | `targetOrderKeepsRecords` (+Order) | collect and resolve | 100 | No operator mutant can fail it (hardening). Rests on B37 and the planted defects | 0.83–1.21 |
| P4.11 | `appendingChangesNoOther` (+Appending) | the collector's scopes | 100 | FunctionCollector 197:33 at 20 of 20 | 1.14–1.27 |
| P4.12 | `renamePairsMultiLineBodies` (+Renames) | `FamilyMatcher` | 310 | FamilyMatcher 152:62 at 20 of 20 (M2's bug); 158:62 and 159:94 (`>=`) at 20 of 20 (decisions PR) | 0.67–0.81 |
| optional | `familiesFollowTheirRoots` (+Families) | `FunctionFamily` | 300 | six FunctionFamily mutants at 20 of 20 | 0.08 |
| optional | `keyFormsFollowTheFileParts` (+KeyForms) | `KeyForm` | 300 | KeyForm 33:9, 33:68, 44:26, 48:55 at 20 of 20 | 0.02 |
| optional | `keysFollowTheDeclarationModel` (+KeyModel) | key rendering | 250 | 11 mutants of CanonicalText, DeclarationRenderer and FunctionCollector at 20 of 20 | 0.27–0.29 |
| optional | `testCaseClassesAreTheReachableNames` (+TestClasses) | `TestCaseClassIndex` | 200 | all 8 TestCaseClassIndex mutants at 20 of 20 | 0.13–0.14 |
| optional | `unspecializedDropsEveryGenericArgument` (TypeAccessPBT.swift) | `TypeAccessIndex.unspecialized` | 200 | all 11 TypeAccessIndex mutants at 20 of 20 | 0.01 |

### Group 3: placement and anchoring

| Property | `@Test` (file) | Subject | Runs | Calibration | Time |
|---|---|---|---|---|---|
| P6.1 | `placesOnInnermost` (PlacementPBT.swift) | `PositionPlacement.place` | 200 | 32. PositionPlacement 84:22 and 124:9 at 20 of 20 | 0.46–0.49 |
| P6.2 | `orderChangesNothing` (+Order) | placement, `FindingMapper`, `CloneMapper` | 200 | 70. FindingMapper 119:43, CloneMapper 156:28; CloneMapper 154:38 (hardening) and PackageScanner 56:46 (decisions PR) at 20 of 20 | 0.85–0.96 |
| P6.3 | `endsPastRecordUnmap` (+Ends) | the end rule | 200 | 8. PositionPlacement 153:25 at 20 of 20 | 0.92–0.95 |
| P6.4 (optional) | `joinAgreesWithPlacement` (+Drift) | `USRJoin.innermost` | 200 | 23. USRJoin 275:38 at 20 of 20 | 0.34–0.35 |
| P6.5 | `anchorsAcrossLayouts` (AnchorPBT.swift) | `MutantAnchoring` | 100 | 25. MutantAnchoring 115:20 and 54:85 at 20 of 20 | 2.10–2.37 |

### Group 4: model-based tests

Each has its postconditions and an exact antecedent count in its meta-test. The calibration is PR 6's: detected, detected by its law, and only it.

| Property | `@Test` (file) | Runs | Calibration | Time |
|---|---|---|---|---|
| M2, coverage carry | `refusalsFollowTheModel` (CoverageCarryPBT.swift) | 100 | 26 / 26 / 23. Each postcondition at 20 of 20, except order (no mutant; a hand plant) | 0.06–0.07 |
| M2, index carry | `refusalsFollowTheModel` (IndexCarryPBT.swift) | 110 | 85 / 85 / 83. Each postcondition at 20 of 20 | 0.16–0.17 |
| M2, mutation carry | `refusalsFollowTheModel` (MutationCarryPBT.swift) | 100 | 46 / 44 / 40. Each postcondition at 20 of 20 | 0.22–0.23 |
| M1, merge | `mergeFollowsTheModel` (MutationMergePBT.swift) | 100 | 70 / 68 / 2. Each postcondition at 20 of 20, except time (a hand plant) | 0.41–0.42 |
| M1, chains | `chainsFollowTheModel` (+Chains) | 50 | 69 / 67 / 1. Each postcondition at 20 of 20, except time (a hand plant) | 0.58–0.59 |
| optional | `findingsTotallyOrdered` (FindingOrderPBT.swift) | 1,000 | 52 detected (decisions PR). Hand mutants: 20 of 20 for category, symbol, message, owner, both files and the old source; 0 of 20 for tool, rule and severity, whose pools are ASCII | 0.77–0.79 |

M1's three phases (without results, with results, chains) are the merge test's two cases and the chain test.

### Group 5: store, compression and diff (PR 7)

| Property | `@Test` (file) | Subject | Runs | Calibration | Time |
|---|---|---|---|---|---|
| P12.1 | `roundTripGivesTheReportBack` (ReportCompressionPBT.swift) | `ReportCompression.deflate`, `inflate` | 100 | 7 of 7 ReportCompression mutants run (for example 45:15, 45:37). Planted m1 to m7, cA, cB and cB2, each at 20 of 20 | 0.09–0.10 |
| P12.1 | `inflateIsTotal` (+Totality) | `inflate` on any bytes | 300 | 45:15. Planted m2 to m4, m6, m7 and cA at 20 of 20; m1, cB and cB2 at 0 of 20 (outside the law: reports of at most 512 bytes, a read that stops at the length); m5 at 16 or 17 of 20, only through the "returned" antecedent, not the law. Since the law requires `corruptReport` (2026-12-04): the three error wraps reverted at 20 of 20, and "the decoder's own error passed on" detected by the meta-test | 0.01 |
| P12.4 | `savedScanReadsBack` (StoreRoundTripPBT.swift) | `SnapshotStore` save and load | 25 | 29 mutants (19 only it). Planted s1, s3 to s6, s10 and h1 to h6, each at 20 of 20 | 0.93–0.97 |
| P12.4 | `normalisingIsAFixedPoint` (+NormalForm) | the rows' normal form | 100 | 10 mutants (6 only it). Planted s7 to s9 and sA to sC, each at 20 of 20 | 0.79–0.82 |
| P12.7 | `selfDiffIsEmpty` (SnapshotDiffPBT.swift) | `SnapshotDiff.diff` | 14 arguments | SnapshotDiff 99:12 and 112:34, on 12 of 12 in the run. Re-applied after the fix: 25:59 on 2 of 14 (`sharedAccessorKey`, `fixtureUnresolved`), 30:12 on 1 (`sharedAccessorKey`), 149:16 on 1 (`fixtureUnresolved`). Planted d1, d3, d4 and c2. After the 2026-12-04 decisions, the same-snapshot comparison forced off and rule 4 made to skip shared keys each fail it | 1.40–1.47 |
| P12.7 | `diffMirrorsTheOtherWay` (+Symmetry) | `SnapshotDiff.diff` both ways | 9 arguments | 0 in the run. Re-applied after the fix: SnapshotDiff 72:60 and 72:22 (`oldFile`) on 6 of 9; FamilyMatcher 158:62 and 159:94 (`>= 1`) on 1 of 9. Planted d2, d5 to d7, f1, b1, the swapped files and, both ways, the files on both sides, each 1 of 1; since the warnings are compared (2026-12-04), a shared key warned of one way, 1 of 1 | 1.33–1.38 |

P12.7's two tests take arguments, not a generator: the 14 Samples and 9 pairs are fixed, so 1 of 1 is the whole bar.

P12.1's Oracle lines name their planted defects. The other four properties' Oracle lines point to PR 7's working notes, so the planted defects, each applied as a patch in a scratch copy, are these:
- P12.4's round trip: s1 index rows read in key order, not row order; s3 coupling pairs read by descending ordinal; s4 and s5 the coverage and index dates not saved; s6 coverage's unmapped rows and s10 mutation's file rows not inserted; h1 the commit log, h2 the family changes and h3 the family histories read in reverse; h4 family changes not inserted; h5 the run's window saved as its commit count; h6 a family's reverts saved as its repeated fixes. (s2, mutation files read by descending path, is equivalent: the report sorts them again.)
- P12.4's normal form: s7 build records and s8 dead-code entries left unsorted; s9 coverage's unmapped entries sorted by descending ordinal (not idempotent); sA a function's covered regions read from its lines; sB a function's linked tests dropped; sC a dead-code record dropped.
- P12.7's self-diff: d1 options judged different when equal; d3 a zero roll-up delta kept; d4 a warning for every key-matched family; c2 a compared history run judged not comparable.
- P12.7's mirror: d2 B19's line rule checked on the older side only; d5 a rename reported only when the old key sorts first; d6 added families reported removed; d7 family members in row order; f1 function deltas that only rise; b1 removed coverage bundles dropped; and, from the mutation fixes, an unmatched family's files swapped, and every unmatched family named on both sides.

PR 7's mutation run tested 71 mutants: 58 killed, 13 survived (81%). A property detected 38. Six SnapshotDiff gaps came out of the triage. Three were survivors: 72:22 and 72:60 (`oldFile`) and 59:50 (`!=`, an example gap). The other three were killed by examples only: 25:59 and 30:12 (no Sample with a shared key) and 149:16 (no Sample with mutation gaps). Tests now close all six:
- the symmetry compares each pairing's files and requires that an added or removed family name only its own side's file;
- two Samples were added, `sharedAccessorKey` and `fixtureUnresolved`;
- `grownMirrors` checks that the function deltas come out in key order.

Each mutant was re-applied in a scratch clone and detected. The times above were measured after the fix, three serial `--filter 'PBT$'` runs at a load of 5 to 6.

The other ten survivors needed no property test. SnapshotDiff 59:50 (`<=`) and five store sorts (`<=`) only differ on equal keys, which can't occur, and BuildRows 43:69 only on a record no scan makes. SnapshotDiff 58:67 (`<=`) reversed the order of families that share a key and an older key; that order is no P12.7 clause. SnapshotStore+Rows 32:37 (a clone copy's `ordinal` from -1) and SnapshotStore+Targets 40:15 (a foreign report encoding let through) are outside P12.4's clauses. Those three were open questions, below, and examples now kill all three, each seen to fail with its mutant applied: `SnapshotDiffTests.sharedKeyTieOrder` the `<=`, now at SnapshotDiff 67:60, where the sort also compares the file; `StoreRowTests.roundTrip` the ordinal; and `SnapshotStoreTests.otherEncoding` the encoding. The compression group had no survivor and no gap. P12.4 saves one snapshot per fresh store, so it can't see a missing `snapshotId` filter; the mutants that would drop one don't compile (GRDB's `Column == x` turned into a Bool), and a test that saves twice lies outside U4's slim tier.

### Group 6: cross-check (M7b)

| Property | `@Test` (file) | Subject | Runs | Calibration | Time |
|---|---|---|---|---|---|
| — | `itemsAreTheSymmetricDifference` (CrossCheckPBT.swift; model in +Model) | `CrossCheck.make`: the items of every family but module values | 300 | Planted in step 7, together: the last kind taken for the first, and `nested` rows counted as referrers. Step 9: 59 operator mutants detected through a law; CrossCheck+Cycles 59:16 at 20 of 20 | 0.26–0.27 |
| — | `classificationMatchesReference` (CrossCheckPBT.swift) | `CrossCheck.make` against `CrossCheckReference`, and on shuffled facts | 1,000 | The same two, together; in step 7's review, each alone: rule 25 broadened, cycle condition 2 dropped, rule 12's relaxation reverted, rule 23's enclosing alias dropped, rule 8's toolchain modules dropped. Step 9: 336 operator mutants through a law, 15 detected by no other test; the hand-planted `extensionPlacement` before `crossModule` at 20 of 20 | 1.13–1.15 |
| — | `ceIsTheEdgeCount` (SyntaxCouplingPBT.swift) | `SyntaxCouplingBuilder`: each type's `ceTotal` is its classes' sum and its stored edges' count | 100 | 3 operator mutants through a law; SyntaxCouplingBuilder+Edges 73:39 at 20 of 20 | 1.04–1.22 |
| — | `cyclesAreSCCs` (SyntaxCouplingPBT.swift) | the stored cycles against `ReachabilityModel`, and their numbering | 200 | 12 mutants through a law; the hand-planted reversed cycle tie-break at 20 of 20 | 1.99–2.02 |
| — | `walkIsOrderFree` (SyntaxCouplingPBT.swift) | the coupling block of a package measured in the resolver's order | 100 | 1 mutant through a law, FunctionCouplingMapper+Placement 50:95 (10 of 20 by law, 20 of 20 failing; see below); the hand-planted walk file order dropped at 20 of 20, after step 9's twin change (19 of 20 before) | 1.99–2.22 |
| — | `triviaLeavesCouplingAlone` (+Trivia) | the coupling of a corpus file under trivia-only edits | 100 | 3 mutants through a law (FunctionCouplingMapper+Placement 50:95 16 of 20 by law, CodePointOrder 21:73 10 of 20, each 20 of 20 failing); the hand-planted edge `references` holding its first-reference line at 20 of 20 | 1.93–2.14 |
| — | `ownSourcesKeepCoupling` (+Trivia), soak only | the same over SwiftStats' own sources | P4.1's soak walks (`soakWalks`), at scale > 1 only | Shares the trivia property's checks; skipped at scale 1, so outside the mutation run | 538.1 alone at scale 100 |
| — | `parameterCountsAgree` (+Corpus), a walk, not a `propertyCheck` | SwiftCodeMetrics' parameter counts, placement mapped, against SwiftStats' own | 150 corpus files | 2 mutants, FunctionCouplingMapper 85:67 and 85:108, each 1 of 1 | 1.12–1.15 |
| — | `receiversSumToFanOut` (+Corpus), a walk | each record's receiver counts against its fan-out | 150 corpus files | Not calibrated: no operator mutant breaks it, and the planted receiver swap leaves every sum as it was, by design (the examples catch it) | 0.94–0.96 |
| — | `rowsRoundTrip` (SyntaxCouplingStorePBT.swift) | the syntax coupling block and index edge rows through the store | 100 | Round trip: 19 mutants through a law, 1 of 1 each, and the meta-test | 5.75–5.86 |
| — | `diffIsAntisymmetric` (TypeDiffPBT.swift) | `TypeMetrics` deltas of a pair against the pair reversed | 100 | 19 mutants through a law; TypeMetrics 41:72 at 20 of 20 | 2.07–2.11 |
| — | `countsFollowRows` (TypeEdgeMaskPBT.swift) | the `typeEdge` rows' §5.4 order and each type's referrer counts and cycle | 100 | 4 mutants through a law; hand-planted: the container tie-break dropped, and `TypeCycles`' tie-break reversed, each 20 of 20. Since the review the order law builds §5.4's key from each row's fields rather than reading `TypeEdges.Row.orderKey`, the key the product sorts by: the referrer-kind markers swapped in `orderKey`, and `toModule` dropped from it, each fail it 20 of 20, and passed the old law 0 of 3 | 3.03–3.12 |
| — | `maskMatchesModel` (TypeEdgeMaskPBT.swift) | every row and mask against `TypeEdgeMaskModel` | 100 | 1 mutant through a law (TypeEdgeEvidence 32:29); the hand-planted `nested` bit dropped at 20 of 20 | 3.22–3.39 |
| — | `fixtureSubsetsStayClassified` (CrossCheckPBT+Subsets) | the Coupling fixture's facts with random identities dropped on both sides | 100 | 211 mutants through a law; SyntaxCouplingBuilder 218:49 at 20 of 20 | 1.19–1.25 |

Each property also checks the Coupling fixture's T1 facts (0.72–0.96 s, a scan) and hand-built facts. The census labels the reference's items, so a kind the reference and the product both miss would not show in it; the fixture examples and `CrossCheckTests` cover every kind M7b produces.

Step 9's calibration ran in scratch, on the tree before its last four test changes: the soak's antecedent, `TypeReferenceAttributionTests+Order`, `countsFollowRows`' own cycle numbering, and the twin change below. SwiftMutator 0.1.0 applied all ten operators to the 24 subject files and ran 27 suites (261 tests, 22.4 s alone), as PR 6 did. It made 786 mutants, and coverage left 765: 646 killed (623 failing a test, 21 crashing, 2 hanging), 119 survived and 4 didn't build, a score of 84%. 417 kills had a property law issue. Of the 23 crashes and hangs, run again with each property alone, 7 gave a law issue, 6 trapped inside a property, 2 hung it and 8 passed every property. The other 222 kills came from examples and meta-tests alone; FunctionCouplingMapper 72:54 (`hasCoupling` negated) is one, since the corpus walks hold vacuously when no record has coupling. 20-run rates are from the mutated copy with one mutant switched on, or from a hand-planted copy, built once per defect, each run `swift test --skip-build --no-parallel --filter` naming the property.

The 119 survivors, triaged:

| Class | Mutants | Where |
|---|---|---|
| Closed in step 9 | 9 | `TypeReferenceAttribution`'s `Place.precedes` (6): `TypeReferenceAttributionTests+Order`. Planted one at a time, 59:16, 59:80 and 62:41 fail `declarationBeforeBody`, 60:24 and 60:65 fail `firstFileWins`, and 59:85 (the file comparison made `false`, so places compare by offset alone) fails only `firstFileOverSmallerOffset`, added in the step's review: `firstFileWins` pads the later file, so its offsets come after the earlier file's and offset order agrees with file order. `TypeCycles`' numbering (3): 46:17 (ties left in Tarjan's order), 46:39 (by first member alone) and 46:87 (the ternary swapped) each pass `countsFollowRows` 0 of 20, since the fixtures' cycles come out in the same order every way, and fail only `TypeCyclesTests.numberingAgainstTheWalk`, added in the review. The reversed tie-break, planted by hand, fails `countsFollowRows` 20 of 20 since that property numbers cycles from `ReachabilityModel` |
| Equivalent | 19 | Counts compared with `!=` for `>` (SyntaxCouplingBuilder+Edges 78:24, TypeEdges 137:28, SyntaxCouplingBuilder 218:46); `>` made `>=` inside a branch where the counts differ (SyntaxCouplingBuilder+Edges 108:34, TypeCycles 46:52); `<` made `<=` between two offsets in one file (TypeReferenceAttribution 62:27), where equal offsets are the same place; Tarjan's components are never empty, and `onStack` is read only for visited nodes; sorts on distinct ordinals with `<=`; a restart from a visited node, or a rebuilt position cache; sameTarget referrers share their target's module |
| Outside every law by design | 33 | Positions and order: a facts-only type's place (K15), record and accessor tie-breaks, an edge's or referrer's first row, the cross-check's item order (`CrossCheckOrder`, cycle order), evidence ties |
| Example gap | 19 | `ReferenceSite`'s syntax-node identity checks (9): no fixture source has a token that isn't the checked child. Also: the warning "; and 0 more" at the exact cap; package-module units with no target; a null reason changing while both values stay undefined; `aliasOnly` on an edge with no credited reference; a reference at byte 0 of a file; an unjoined record other than a subscript owning accessors, if one can exist; unknown SwiftCodeMetrics raw values, which no real value is |
| Property gap | 39 | 36 in `CrossCheck`: branches neither the facts generator nor the fixture subsets reach (cycle members without a counterpart, the record lookup for unindexed keys under `#if`, `isShared` for a key on one side only, module values with no feeding pair), with some equivalents not judged one by one. Also: a SwiftCodeMetrics cycle with no stored member, two SwiftCodeMetrics edges onto one stored pair, and a reference outside the module bucket credited |

Hand-planted defects, each in its own copy built once: the receiver swap passes `receiversSumToFanOut` and `parameterCountsAgree` (expected) and fails three examples. Four defects reached 20 of 20 on their property: `extensionPlacement` listed before `crossModule`, the `nested` bit dropped, the cycle tie-break reversed, and the type-edge container tie-break dropped. The three run against a companion property failed it 0 of 20, as expected, since the companion doesn't check what the defect breaks. `TypeCycles`' `onStack` starting true passed all 27 suites, which bears out its triage as equivalent. Two more were planted for the properties whose operator mutants fail without a law issue in some runs: the walk's file order dropped (`SyntaxWalk`), which `walkIsOrderFree` caught in 19 of 20, and an edge's `references` holding its first-reference line, which `triviaLeavesCouplingAlone` caught in 20 of 20. The miss was the generator's: a twin declaration shows a file order only when it sits in another file of its target and has another kind, and the generator drew it in its own file or with its type's kind about half the time. `SyntaxModuleRendering` now puts a twin in another file when its target has two or more, with another kind (`twinFile`, `twinKind`, pinned by `SyntaxModuleGenTests.twinsDiffer`). The census is unchanged, since its labels come from the drafts. After the change the walk defect reached 20 of 20, and so did the trivia defect again. The step's review planted nine more, each in one copy of the reviewed tree, built once per defect: the four `TypeCycles` 46 operator mutants against `countsFollowRows` (0 of 20 each, so 46:52's triage as equivalent stands and the other three needed an example) and against `TypeCyclesTests` (46:17, 46:39 and 46:87 fail `numberingAgainstTheWalk` only, 46:52 passes); TypeReferenceAttribution 59:85, 59:16 and 62:27 against `TypeReferenceAttributionTests` (59:85 fails only the new `firstFileOverSmallerOffset`, 59:16 fails `declarationBeforeBody`, 62:27 passes, as an equivalent should); and the two `orderKey` defects above. The operator mutants on `textPrecedes` and `CodePointOrder.precedes` make an ordering inconsistent, so a sort's result depends on its input order. Every one of their 20 runs failed the property, but in some runs the engine's replay of the shrunk input passed, and only its "Failure occured with input" issue was recorded, with no law issue.

### Caps

Two properties are over their caps. `rowsRoundTrip` (step 9) measures a drafted package and saves and reads a store, and takes 5.75–5.86 s against the 5 s cap. Each run writes a SQLite store, and its 100 runs follow the round-trip rule; it is reported, not cut. The other is `classificationMatchesReference`, which parses nothing, at 1.13–1.15 s at step 9 and 1.11–1.14 s before it, against the 1 s cap (1.02–1.03 s at step 7, before its review widened the generator). Its runs were not cut, by the standing rule that run counts are never trimmed for time; D14 alone would now ask for about 370 (`implicitOnly` and `implicitMemberCase` at 37 of 1,000). The time is two `CrossCheck.make` calls, the reference and the generator, in a debug build. Whether to accept the overrun or move the shuffle clause into its own property, which design §9.4 places in this one, is the owner's call. The slowest property under the 1 s cap that parses nothing is still `findingsTotallyOrdered` at 0.79 s. Every property over 1 s parses, places or reads a store: P6.5 (2.37 s at most), P4.9, P12.7's mirror, P4.11, P4.10, P4.8, P4.1, P4.4 and P12.7's self-diff.

### Generator meta-tests

151 tests in 37 suites, each of 1,000 draws or a stated census. Two serial runs: 87.74 and 89.78 s. The slowest five, both runs:

| Meta-test | Run 1 | Run 2 |
|---|---|---|
| a thousand wrap cases reach each class of P4.9 | 12.07 | 12.42 |
| a thousand append cases reach each class of P4.11 | 7.76 | 7.94 |
| a thousand trivia cases keep edits with records | 6.95 | 7.17 |
| a thousand target cases reach each class of P4.10 | 6.78 | 7.02 |
| a thousand literal cases reach each class of P4.5 | 6.50 | 6.73 |

Every meta-test is under its 20 s cap. By suite, the declaration edit generators take 26.9 to 27.7 s and the identity generators 13.5 to 13.9 s. PR 7's store and compression generators take 0.10 and 0.03 s. M7b step 9's drafted package and index variant generators take 2.42–2.44 and 0.20 s by suite, the slowest meta-test (`draftsParse`) 1.95–2.02 s.

## Soak

`SWIFTSTATS_PBT_SCALE=100 swift test --skip-build --filter 'PBT$'`, twice, back to back, each with fresh random seeds. At scale 100 every run count is 100 times its base, `PBTBudget.timeLimit` is 100 minutes, and the soak walk over SwiftStats' own sources (`ownSourcesKeepIdentity`) runs.

| Run | Started | Result | Reported | Real | User | Load average (1, 5 min) at the end |
|---|---|---|---|---|---|---|
| 1 | 00:03:37 | 431 tests in 22 suites passed, 541 known issues | 1,056.4 s | 1,059.5 s | 5,106.8 s | 6.2, 29.6 |
| 2 | 00:21:17 | 431 tests in 22 suites passed, 541 known issues | 893.6 s | 897.8 s | 5,192.7 s | 17.6, 40.2 |

Neither run failed a test, so nothing went through design §7 and no test changed. The soak walk took 854.8 and 874.6 s. The longest test was P6.5 in run 1, at 1,056.3 s; the run ran in parallel, so that is wall time beside the others, not its own cost. Earlier soaks at scale 100 took 1,069.2 s (PR 4), 759.4 s (PR 5) and 1,129.8 s (PR 6), all under heavy load.

Those two runs used the tests as they stood before the last test changes: the SnapshotDiff gap fixes, B9's example and P3.2's bound. The soak then ran twice more on the final tests, the same way. Both passed, 431 tests in 22 suites with 544 known issues, in 995.9 and 913.6 s reported (1,004.3 and 917.6 s real). The soak walk took 760.5 and 868.9 s.

M7b step 9 ran the soak once on its tree, before the twin change, under `SWIFTSTATS_PBT_SCALE=100 swift test --skip-build --filter 'PBT$'`. It started at 17:36 UTC and passed 480 tests in 28 suites with 593 known issues, in 1,855.5 s reported (1,858.1 s real, 10,998.6 s user; load average 6.7 at the start and 5.5 at the end). Both soak walks, P4.1's and the new `ownSourcesKeepCoupling`, ran beside each other and took 1,566.3 and 1,566.4 s. An earlier run on the step's first tree failed one test, `ownSourcesKeepCoupling`, at its antecedent: "an edit kept in a file with type edges" never fired, since each file is measured alone and no file of SwiftStats' sources stores a type edge alone (the fan-out antecedent fired 2,788 times). That antecedent is now counted, not required, and the corpus property covers edges; the soak test alone then passed at scale 100 in 538.1 s. That run took 1,857.0 s reported (1,860.0 s real), and every other test passed. The rarest antecedents of the step's properties at scale 100: two cycles of one size 853 times in `walkIsOrderFree`, a type added 2,025 times in `diffIsAntisymmetric`, an edit moving a row 1,843 to 1,853 times in the mask pair, and a byte order mark 110 times in the trivia property. After the twin change, the three suites that draw drafted packages ran again at scale 100, with `--filter 'SyntaxCouplingPBT|SyntaxCouplingStorePBT|TypeDiffPBT' --skip 'ownSourcesKeepCoupling'`. They passed 26 tests in 3 suites with 25 known issues, in 825.4 s reported (827.4 s real, 2,017.3 s user; load average 2.8 at the start and 1.3 at the end).

## Differential

A fresh export at 2,000 cases per mode, with a new random seed, `INicXGht0D/Xp7OxlDHhd3RWXuR4ttSx6akTu5IrciU=`:

| Mode | Read | Dropped | Compared | Agree | Allow-listed | Outside the allow-list |
|---|---|---|---|---|---|---|
| build-lines | 2,000 | 0 (0.00%) | 2,000 | 2,000 | 0 (B9: 0) | 0 |
| segments | 2,000 | 0 (0.00%) | 2,000 | 1,811 | 189 (gap entry on a run line: 189) | 0 |

`RESULT: PASS`. The export took 5.3 s in the test and the check 2.1 s. No `__pycache__` appeared in `Scripts/`.

The allow-list had two entries then. Each counts a disagreement only when changing that one checker rule to the other side's makes the case agree.

- **B9:** the checker counting U+001C to U+001F as white space. The checker follows Swift already, so the entry only catches drift; `separatorLineNotBlank` pins Swift's side. 0 cases.
- **Gap entry on a run line:** PRD §7.8 marked a line partly run when it held any region-entry segment that didn't run. `CoverageLineIterator` leaves gap segments out, as llvm does. It was pinned by `CoverageExampleTests.gapEntryOnRunLine`, awaiting a decision. 189 cases.

Earlier runs at step 27c: 172 and 157 gap-entry cases at 2,000 per mode, and 1,668 at 20,000. This run, like step 27c's three, dropped none.

The owner decided the gap entry on 2026-12-04: a gap segment starts no region, `line_stats` in `coverage-check.py` follows `CoverageLineIterator`, and the entry left the allow-list, which now holds B9 only. Re-exported from the decided tree with the same seed, each mode read and compared 2,000 cases, dropped none and agreed on all 2,000, with 0 allow-listed (B9: 0). `RESULT: PASS`, and no `__pycache__`. The old scripts, run on that export, still allow-list the same 189 segment cases, so the new `line_stats` agrees on exactly the cases the entry held.

To reproduce, from the repository root, with every path an absolute scratch folder:

```sh
SWIFTSTATS_DIFFERENTIAL_EXPORT=<scratch>/export \
SWIFTSTATS_DIFFERENTIAL_SEED=<base64 of 32 bytes> \
    swift test --filter DifferentialExportTests
TMPDIR=<scratch>/tmp python3 -I -B Scripts/differential-check.py <scratch>/export
ls Scripts/__pycache__   # must not exist
```

Leave out the seed for the fixed seeds. `SWIFTSTATS_PBT_SCALE=<n>` exports n times as many cases. Export into a new, empty folder each time.

## Section 0

Every row of design v2's section 0, then the rows later PRs added. A commit subject is quoted as it landed.

| Row | Outcome | Where |
|---|---|---|
| B1 | Fixed: "Bound a build timing's whole part at twelve digits" | PR 1 (#16); guarded by P1.1, P1.3, P15.1 |
| B18 | Fixed: "Stop the type-check timing sums at Int.max" | #16; P15.1 timings |
| B2 | Fixed: "Print whole numbers outside Int without trapping" | #16; P7.2 |
| B3 | Decided (U6, 2026-11-25): unsorted segments are refused. Fixed: "Reject coverage exports whose segments go back" | PR 3 (#18); P2.1, P2.6 |
| B4 | Fixed: "Collapse runs of stars in path globs". The direct matcher (B27) replaced the code; the examples stand | #16 |
| B5 | Decided (U9, 2026-11-27). Fixed: "Split git diffs on line feeds so CRLF hunks survive" | #18; P14.1, P4.8 |
| B6 | Decided (U9). Fixed: "Split history source lines on line feeds", then "End a history line at a lone carriage return" | PR 4 (#19); P4.8 |
| B7 | Decided (U14, 2026-12-04) without E7: a share of some but not all is held one step off 0 and 100 in the value, so the JSON, the store and Markdown agree; limits still compare counts. Fixed: "Hold a share of some but not all off 0% and 100%" | after PR 7; examples in `MutationFiguresTests`, `CoverageRollupTests`, `CloneClassTests`, `HistoryMeasuresTests`, `RiskyUntestedTests` |
| B8 | Decided (U10, 2026-11-25): Swift's reading. Fixed in the checker: "Give an ID-less diagnostic its continuation in the checker" | PR 2 (#17); P1.5 |
| B9 | Pinned as Swift's `isWhitespace`, no decision needed, by `BuildOutputExampleTests.separatorLineNotBlank`: a line of U+001C to U+001F isn't blank, so an ID-less message takes it. Seen to fail with the blank test widened to those scalars. The generators draw them (`UnicodeGen.controls`). Allow-listed in the differential, 0 cases | PR 2 onward; the example in PR 7 |
| B10 | Fixed: "End a diagnostic's message at an overlong timing line" (PR 1), then, decided with U10, "End a diagnostic's message at any line holding ms<TAB>" | #16, #17; P1.2 |
| B11 | Fixed: "Drop a nested collision location from key forms" | #19; P4.7 |
| B12 | Closed as not reproduced: a tree's keys are `String`s, so the two spellings are one key. `MutationMergeTests`' "a case-only rename keeps no old spelling alive…" carries a path spelled in another form; M1's generator spells one path both ways | design v2; #24 |
| B13 | Decided (U15, 2026-12-04) without E5: a code span's fence is one backtick longer than the text's longest run. The table escape, a backslash before each pipe and nothing else, was already right under GFM and is now stated. Fixed: "Fence Markdown code spans by their longest backtick run" | after PR 7; examples in `MarkdownEscapingTests`, `MarkdownCodeSpanSitesTests` |
| B14 | Decided (U11, 2026-11-25). MutantKey: "Refuse signs and leading zeros in a mutant key's numbers". Globs: "State that every glob match covers the paths under it", "Read globs in Characters in the checker" | #17, #18 |
| B15 | Pinned with an example (`ByteAnchorTests`: a CR LF's LF is outside the file) | PR 5 (#22) |
| B16 | Fixed in the checker: `ensure_ascii=True` | PR 7, tree p7-b16 |
| B17 | Pinned: `GlobPatternTests` "B17: …", 22 cases | #18 (step 13c) |
| B19 | Decided (U7, 2026-12-01). Fixed: "Match by body hash only on several lines both sides" | decisions PR (#25); P4.12 |
| B20 | Decided (U8, 2026-11-27): the code is kept and the docs changed | #18 |
| B21 | Pinned as current behaviour (`PlacementExampleTests`) | #22 |
| B22 | Pinned as current behaviour (`AnchorExampleTests`) | #22 |
| B23 | Decided (U13, 2026-11-25). Fixed: "Read build-line fields on Unicode scalars", "Read mutant keys and outskirts locations on scalars", "Split outskirts hints on Unicode scalars" | #17, #18 |
| B24 | Decided (U13). Fixed by the same commits | #17; P1.6 |
| B25 | Audited and fixed in ten commits, among them "Spell a mutant key's largest repeat number without trapping" and "Overlap a diff hunk with a huge count without trapping" | #16; P15.1 |
| B26 | Fixed: "Break FindingMapper's range ties by key or name" | #22; P6.2 |
| B27 | Decided (2026-11-27). Fixed: "Match globs directly instead of through a regex" | #18; the agreement property |
| B28 | Fixed: "Skip a cat-file header with a negative size" | #17 |
| B29 | Pinned, then decided (U17, 2026-12-04): the drop is documented, not changed, and the examples in `PeripheryOutputTests+Scalars` expect it. Documented: "Document JSONSerialization's dropped leading U+FEFF" | #18; after PR 7 |
| B30 | Fixed: "Read base-60 workers without Yams' overflow traps", "Read one SwiftLint setting without building the file". U22 later removed the base-60 reader | #18, #25 |
| B31 | Pinned, then decided (U21, 2026-12-01). Fixed: "Refuse a configuration key that isn't text" | #18, #25; P11.3 |
| B32 | Pinned, then decided (U21). Fixed: "Read configuration keys by their text, tags aside" | #18, #25 |
| B33 | Pinned, then decided (U22). Fixed: "Read workers and timeout with Swift's number grammar" | #18, #25; P11.2 |
| B34 | Fixed: "Unquote git's letter escapes in diff paths" | #18; P14.1 |
| B35 | Fixed: "Test diff paths against the package by components" | #18; P14.1 |
| B36 | Fixed: "Keep a leading byte order mark in git's path listings" | #18; P14.2 |
| B37 | Pinned in the hardening PR, then decided (U23, 2026-12-01). Fixed: "Find test case classes by any declaration of a name" | #23, #25 |

Other decided items from the same work: MutantKey 45:65 ("Refuse a results file holding a negative occurrence"), the OSC rule ("State and pin how an OSC sequence ends"; CAN and SUB are swallowed, 2026-12-02), `findingOrder` by bytes only ("Make the finding order total", 2026-12-03) and P2.3's law ("Leave out only a skipped region holding no counted one", #20).

### Open questions from PR 7

PR 7 changed no product behaviour, so it left these eleven to the owner, with the options its notes found. None is numbered. The owner decided all eleven on 2026-12-04, each as the research behind it recommended, and each was settled in its own commit, quoted below. Where that research found a premise wrong, the question says so.

| Question | Options | State |
|---|---|---|
| A gap's region-entry segment on a run line: partly run to the checker and PRD §7.8, not to `CoverageLineIterator`, which leaves gaps out as llvm does. Corrected: the segment is the entry of an empty code region inside an unrun gap, which takes the gap's count, 0, and its gap flag. llvm has no "partly run", and §7.8's examples are all code regions, so the PRD was ambiguous | (a) Swift's rule: a gap segment never starts a region, and PRD §7.8 and `coverage-check.py` change (the notes lean this way); (b) the PRD's literal rule: `CoverageLineIterator` counts it; (c) leave it allow-listed | Decided 2026-12-04: (a). PRD §7.8 says a gap region's segment starts no region, and `coverage-check.py`'s `line_stats` follows `CoverageLineIterator`. `gapEntryOnRunLine` is a plain example now, and the allow-list entry is gone. Settled: "Leave gap segments out of the checker's partly run rule" |
| A run with no build identity is not comparable even with itself, so its self-diff isn't empty, against PRD §6.6 | (a) an unknown identity on both sides compares, for a self-diff only or for any two runs; (b) keep the code and give PRD §6.6 the exception | Decided 2026-12-04: (a), for a self-diff only. Within one stored snapshot a collector that ran is compared; `SnapshotWorkspace.diff` sets that from equal ids, and two different snapshots still need equal identities (§6.2). PRD §6.6 says so. `unknownIdentitySelfDiff` is a plain example, and `unknownIdentityDistinctSnapshots` keeps two snapshots apart. Settled: "Compare runs with no build identity in a self-diff" |
| `FamilyMatcher`'s duplicate-key warning comes only for a key the older snapshot holds, though PRD §6.6 rule 1 names no side | (a) warn for a key several families hold on either side; (b) rule 1 says the warning comes only for the older side's keys | Decided 2026-12-04: (a). One warning per key, whichever side holds it, and the warning no longer says "matched by location instead", which no rule does. `newerOnlySharedKeyWarned` is a plain example, and P12.7's mirror compares rule 1's warnings. Settled: "Warn of a shared key whichever snapshot holds it" |
| Rule 1 leaves a key several families hold unmatched, but rule 4 still matches those families by body hash when both bodies are longer than one stripped line, so such a self-diff has no families, only the warning. Corrected: rule 4 matches them only when their bodies differ; identical copies share a hash and match nothing | (a) rule 4 and the later rules skip shared-key families; (b) PRD §6.6 and the self-diff model say the later rules may match them | Decided 2026-12-04: (b). PRD §6.6 rule 1 leaves such a key to the later rules, and the self-diff model predicts rule 4's matches. `sharedAccessorKey` gained a property with two-line bodies; `sharedKeyLaterRules`, `sharedKeyCopiesSelfDiff` and `FamilyMatchingTests.sharedKeyMatchedByBody` pin it. No product code changed. Settled: "State that later rules may match a shared key's families" |
| The order of families that share a key and an older key is generation order (file, then start line): deterministic and still "sorted by key", but not stated. Corrected: that holds for added and removed families only; matched ones that tie came in a dictionary's order, which changes from run to run | (a) state "then by file" in `SnapshotDiffReport.families`' doc and pin it with an example; (b) leave it unspecified | Decided 2026-12-04, wider than (a): `diff` sorts by key, then old key, then file (the newer snapshot's, or the older one's when removed), and the doc says so. Rules 2 and 4 walk the older snapshot's families, not a dictionary, so ties after the file keep one order. `SnapshotDiffTests`' `sharedKeyFileOrder`, `sharedKeyTieOrder` and `fileScopedKeyMatchOrder` pin it. Settled: "Sort diff's families by key, old key, then file" |
| PRD §7.8 and `TestSkipFilter` read a leading `tag:` in a coverage `--skip` as a regex of tag names, as Swift Testing's entry point does; `swift test` 6.4.2 reads it as an ID regex, so `--skip tag:pbt` skips nothing. Corrected: a leading `id:` and backticks are plain text too, and it is Xcode 27.2's Testing library (version 2403) that reads them so; upstream swift-testing reads the prefixes. The model was an M5 review fix | (a) read `tag:` as `swift test` does, a plain ID regex, in the code and §7.8; (b) keep the model and have §7.8 say `swift test` 6.4.2 doesn't follow it | Decided 2026-12-04: (a), for `id:` and backticks too. Every `--skip` regex is a plain regex over XCTest specifiers and Swift Testing IDs, written as `swift test` writes them, so a raw identifier keeps its backticks. Tags aren't read. PRD §7.8 names the library version; this corrects M5's review fix. `LinkRuleTests` and `CoverageSkipTests` expect it. Settled: "Read coverage --skip regexes as plain Swift Testing IDs" |
| Is the "from 1" in `CloneInstanceRow.ordinal`'s doc a contract? No product reader reads the column, and PRD §7.12 doesn't give it. Corrected: one reader sorts by it, so any rising numbering reads the same; the store's columns are in §9, which didn't give it either | (a) yes: one `StoreRowTests` example pins it (it would kill SnapshotStore+Rows 32:37); (b) no: nothing is needed | Decided 2026-12-04: (a). `StoreRowTests.roundTrip` reads each copy's ordinal back from 1, which kills SnapshotStore+Rows 32:37, and PRD §9 gives the column. Settled: "Pin clone copy ordinals from 1" |
| Pin the two report-encoding refusals (SnapshotStore+Targets 40:15, and `report(id:)`'s matching guard), which nothing covers? Corrected: the guard has four copies, for `load` (only for a snapshot holding index results), `report(id:)`, `heldIndex(id:)` and `heldCoverage(id:)` | (a) yes: a damaged-store example relabels a report row's encoding and expects `corruptReport("unknown encoding …")` from `load` and `report(id:)`; (b) no. Tests only either way | Decided 2026-12-04, wider than (a): all four are pinned. `SnapshotStoreTests.otherEncoding` expects the refusal from `load`, `report(id:)` and `heldIndex(id:)`, and `StoreCoverageTests.otherEncoding` from `heldCoverage(id:)`, whose guard `heldMutation` shares. Tests only. Settled: "Pin all four report-encoding refusals" |
| P12.1 pins the `StoreError.corruptReport` that `inflate` throws today, though its doc comment names no error. Corrected: the case's own doc already named a wrong length. The gap was wider: bytes that aren't raw DEFLATE threw the Compression framework's error, and `storedWarnings` and `report(id:)` let a JSON `DecodingError` through, so neither reached §7.8's damaged-store refusal | (a) `inflate`'s doc states `corruptReport`; (b) P12.1's law weakens to "throws" | Decided 2026-12-04, wider than (a): `inflate` throws `corruptReport` for any decode failure, and its doc says so; `storedWarnings` and `report(id:)` wrap their JSON decode the same way. P12.1's totality now requires `length` bytes or `corruptReport`. Examples in the store and carry suites expect damaged held coverage and mutation results to stop a rescan. Settled: "Throw corruptReport for every report that won't decode" |
| `inflate` traps on a `Data` slice whose `startIndex` isn't 0. Latent: every caller passes a fresh `Data` | (a) `inflate` rebases its input, a one-line fix; (b) its doc says it takes `Data` indexed from 0 | Decided 2026-12-04: (a). `inflate` reads from `startIndex` to `endIndex`, two tokens rather than one line. P12.1's `sliceReadsBack` inflates a slice whose `startIndex` is 2, and the assumed bound is gone. Settled: "Inflate a Data slice from its startIndex" |
| `MutantKey.<` compares paths and operators with `String <`, which leaves a respelled text beginning another unordered | (a) compare them by UTF-8 bytes, as `findingOrder` does (then `==` must follow); (b) by NFC scalars, keeping `==`; (c) leave it | Decided 2026-12-04: (b), as the UTF-8 bytes of their NFC, the order `NFCPath` already gives; `==` and `Hashable` are unchanged. `respelledPrefixOrdered` is a plain example, `respelledPrefixReportOrder` checks `MutationReport`'s listing, and P3.2's domain holds respelled prefixes again. PRD §7.9 says so, and `mutation-check.py`'s mutant order follows. Settled: "Order mutant keys by NFC bytes of paths and operators" |

ESC followed by a character below 0x40, an escape to Swift and not to the checker, needs no decision: it is kept out of the differential's domain.

P3.2 failed once on a random seed in step 27a, and again in 1 of 6 runs at scale 20 in review (an operator this time). Swift's `String <` isn't a strict weak order where one string's NFC begins another's spelled otherwise, and it fails both ways. `"cafe\u{301}"` and `"caf\u{E9}s"` come neither before the other nor equal, though `"caf\u{E9}"`, equal to the first, comes before the second. And `"\u{AC00}zf"` comes before `"\u{1100}\u{1161}"`, the wrong way round, though the second's NFC, `"\u{AC00}"`, begins the first (both measured again on Swift 6.4.2, 2026-12-08). `MutantKey.<` compares paths and operators with it, the same class as the `findingOrder` decision. P3.2's generator then ended each path and operator in a NUL it held nowhere else, so none began another (an assumed bound, `MutantKeyGen.prefixFree`); both failing seeds then passed, and P3.2 passed 20 runs at scale 1 and 15 at scale 20. The case was pinned as a known issue, in the table above.

Since the 2026-12-04 decision, `MutantKey.<` compares paths and operators by the UTF-8 bytes of their NFC, and the bound is gone. P3.2's generator draws a key whose path or operator is respelled and lengthened by one letter, two antecedents P3.2's tally requires and its meta-test counts. The unordered case shows only when the decomposed text and the longer composed one have the same UTF-8 length, hence the one letter. That step thinned the others, so P3.2's run count rose from 1,000 to 1,500: its rarest planted defect, line and column swapped, fails 1.22% of triples, so 1,500 runs miss it with chance about 10⁻⁸, under D14's 10⁻⁶. Three product sorts follow the new order: the results reader's, `MutationJudge`'s and `MutationReport`'s listing, which gives the stored ordinals. Where `String <` was consistent it already ordered by NFC scalars, so stored ordinals keep their order. That NFC was Foundation's, `precomposedStringWithCanonicalMapping`. On macOS 27.2.1 it leaves a Hangul syllable followed by a final jamo (`"\u{AC00}\u{11A8}"`) uncomposed, where `String ==`, the standard library's NFC and Python's `unicodedata` compose it to `"\u{AC01}"`. Some letters Unicode 16 added are left apart too. So two keys could be both `==` and ordered. P3.2 draws no such keys, so it never showed. Since 2026-12-08 the standard library's NFC has replaced Foundation's (below).

The other `String <` sorts, left open after PR 7, were swept on 2026-12-08, under four decisions the owner made that day. Each sort whose order reaches the JSON, Markdown, the store's ordinals or the terminal, or decides a result, follows one rule, with its store read-back and the checkers' mirrors in `Scripts/*-check.py`:

- Paths, keys, names, identities (a dependency's too: a path dependency's is its folder's name), globs, configuration keys, scan warnings and the index's listings compare by the UTF-8 bytes of their NFC (`NFC.precedes`, or `NFCPath` in a tuple). The checkers sort by `nfc(x).encode("utf-8")`. A scan warning sorts by file, then message, and a missing file reads as "" in the guard as in the order.
- Findings-like text, where no `String` equality is in play, keeps `findingOrder`'s UTF-8 bytes (decided 2026-12-03). `WarningReader` now shares its byte comparison.
- In the index, an order that decides a result uses `CodePointOrder`, as M7 design §4 says. These used `String <` and now use it: a record's earliest definition and first getter (`USRJoin.precedes`), the newest unit's name tie, the record walk, and the first spelling of a real path reached under several (`SourcePaths`, which the build's mapping shares; its doc already said code point order). The join's innermost key tie follows placement's NFC bytes instead, so P6.4's drift guard still holds.
- Sorts are left as they are when their keys are SwiftStats' own constants or enum raw values, when they follow a filesystem walk or copy order, or when they only order work whose result doesn't depend on the order.

A comparator guards equality the way it orders. `String ==` is the standard library's NFC equality, so a `String !=` guard ties exactly where NFC bytes do; a `CodePointOrder` guard compares scalars. Where `String <` was consistent it ordered by NFC scalars, so NFC bytes keep every stored ordinal and report order except for a respelled prefix and the Hangul case. Old stores keep what they hold (U14): no migration and no schema bump. The effects collector's options now say its universe is "sorted by path in NFC, by its bytes", so a diff across the change says "different options" for it; it was already not comparable, since SwiftStats' own build differs (PRD §6.2). Each changed sort that output can show has an example that sorts the respelled-prefix pair (`"cafe\u{301}"`, `"caf\u{E9}s"`) and the Hangul pair (`"\u{AC00}zf"`, `"\u{1100}\u{1161}"`) from both input orders, and fails with the sort reverted. Sorts whose texts all end in one ASCII suffix, such as `.swift` or `)`, past which `String <` already agrees, changed for the one rule and have none.

The normaliser was decided the same day: the standard library's NFC everywhere. One helper, `NFC`, reads `String._nfcCodeUnits`, with an ASCII fast path. `NFCPath`, the order and every place that called Foundation's `precomposedStringWithCanonicalMapping` use it. `NFCTests` pins the underscored API on Hangul LV+T, combining accents and ASCII. Python's `unicodedata` agrees with it when both follow the same Unicode version. SwiftMutator still uses Foundation's NFC, but only for its own lookups: it writes paths as it found them, and both sides of every lookup here are normalised.

## Time

The budget changed twice.

- D4 first allowed 5 s over the full-suite median. The median before step 5 was 65.7 s. PR 2 measured its suites this way: a full-suite median of 66.1 s, and 3.5 s for the `PBT$` suites.
- 2026-11-28: the budget became an A/B. Three alternating pairs of full `swift test --skip-build` runs, with and without `--skip 'PBT$'`, back to back; the median difference at most 10 s for the whole plan. It read 3.7 s on `f3c1888`, after PR 3.
- 2026-12-01: timing is no longer a reason to lower a run count. The A/B is measured and reported, not gated. The per-test caps stay.

| Point | A/B median | Serial `PBT$` |
|---|---|---|
| After PR 3 (`f3c1888`) | 3.7 s | not recorded |
| After PR 4 | +0.7 s (+4.17 s at a busier reading) | 246 tests in 10.1 to 10.3 s |
| After PR 5 | +2.3 s | 283 tests in 11.05 s |
| After the hardening PR | +7.2 s | 262 tests in 21.1 to 21.5 s; meta-tests 115 tests in 79.3 to 80.0 s |
| After PR 6 | +7.6 s (`main` +5.8 s, so PR 6 adds about 1.8 s) | 363 tests in 24.8 to 25.3 s; meta-tests 140 tests in 86.8 to 86.9 s |
| Decisions PR | +14.2 s against `main`'s +6.7 s, judged noise (serially about +3 s) | 404 tests in 27.2 to 28.7 s; meta-tests 148 tests in 88.5 to 88.7 s |
| PR 7 | +10.9 s, over the 10 s figure; reported, not gated | 431 tests in 32.5 to 33.0 s; meta-tests 151 tests in 87.7 to 89.8 s |
| M7b step 9 | +18.2 s, over the 10 s figure; reported, not gated | 480 tests in 70.1 to 70.9 s, beside another process; after the review 489 tests in 71.2 and 73.3 s |

PR 7's A/B ran on the tree before its last three test fixes, which add one example, one pin and two Samples. Three alternating pairs of full `swift test --skip-build`, with and without `--skip 'PBT$'`, at a load average of 8.4 to 16.2 from another process (12 to 16 for all but the first reading):

| Pair | With (2,066 tests) | Without (1,635 tests) | Difference |
|---|---|---|---|
| 1 | 106.3 s | 98.2 s | 8.2 s |
| 2 | 111.8 s | 100.9 s | 10.9 s |
| 3 | 112.2 s | 99.2 s | 13.0 s |

The medians are 111.8 and 99.2 s real, and the pairwise median is **10.9 s**, spread 8.2 to 13.0 s. User CPU medians are 438.3 and 372.3 s, so the property suites add about 66 s of CPU. No A/B of `main` ran beside it, so PR 7's own share isn't separated; serially, PR 7's 27 tests in the property suites add about 5 s (27.2 to 28.7 s before, 32.5 to 33.0 s after).

M7b step 9's A/B ran in its review, on the reviewed tests, in a scratch copy built once: three alternating pairs of full `swift test --skip-build`, with and without `--skip 'PBT$'`. The only other load was a virtual machine and a video player, about half a core together; the load averages, read before each run, were 14.5 to 29.7, mostly the previous run's own:

| Pair | With (2,550 tests) | Without (2,061 tests) | Difference |
|---|---|---|---|
| 1 | 142.4 s | 128.9 s | 13.5 s |
| 2 | 155.0 s | 136.8 s | 18.2 s |
| 3 | 168.3 s | 141.4 s | 26.9 s |

The pairwise median is **18.2 s** real, spread 13.5 to 26.9 s, and each run's own reported time gives 12.2, 17.3 and 25.9 s (median 17.3 s). Both columns rose run by run as the machine warmed, so the spread is partly drift. The review's reading on the step's tree, before its last examples, was +4.8, +77.1 and +25.9 s (median +25.9 s) at a load average of 8.6 to 18.6. Serially, the property suites take 71 to 73 s, against PR 7's 32.5 to 33.0 s: step 9's eight suites, `CrossCheckPBT` from step 7 among them, take 33.8 to 37.4 s serially, most of the difference. M7b adds about 7 s to PR 7's +10.9 s by this reading; timing is not a reason to lower a run count (2026-12-01).

The meta-test suites don't end in `PBT`, so the A/B never counted them. Their cost shows in the full-suite times, recorded and not gated. The timings come from the M3 under load. The owner's M5 Pro is faster.

## Dogfood

An observation, not a gate. In a scratch copy of the tree measured here, with no `.swiftstats.yml` (the repository has none), the CLI was built and `swiftstats scan SwiftStats --no-store --format json` ran (90.9 s). swift-infer 1.160.0 was built from a scratch clone of SwiftInferProperties at `e1456594` and put on PATH, so the scan found it as it finds any tool. swift-infer, SwiftLint, the dependency graph and SwiftEffectInference ran; the clone detector and SwiftProjectLint weren't found.

- The scan records 2,068 tests: 1,853 examples, 145 parameterized and 70 properties. The 70 are exactly the tests that call `propertyCheck`, `ownSourcesKeepIdentity` included, so D3's "call `propertyCheck` directly" works for every one. P12.7's two tests and P4.3's walk take arguments, so they read as parameterized, as expected, and no candidate links to them.
- swift-infer proposed 400 candidates; 57 are `testedBy: handwritten`, each linking to property tests only. 66 of the 70 properties are linked to at least one candidate.
- **P12.1 links.** `ReportCompression.deflate(_:)` (idempotence, totality) and `inflate(_:length:)` (totality, determinism, unknown action) are `testedBy: handwritten`, linked to `roundTripGivesTheReportBack` and `inflateIsTotal`. swift-infer still proposes no round trip pairing them, since `inflate` takes a length, though the research scan at `70c4673` ranked that round trip first among properties worth writing.
- **P12.4 links** through the store's `normalized(_:)` candidates: those of BuildRows, CoverageRows, DeadCodeRows, IndexRows and MutationRows link to both P12.4 properties.
- **P7.2 still links** to `MarkdownNumber.value(_:)`, as at step 5b. P7.1 still can't link to `exact`: swift-infer's only `exact` candidate is the round trip lifted from `MarkdownNumberTests`, in the test target. P1.3, P1.4 and P3.1 link to nothing.
- **The handwritten rule's false positives, by base name.** 65 of the 70 properties call `tally.report()` (all but P1.3, P1.4, P3.1, P7.1 and P7.2), so `BuildRows.report()`'s sorted-output candidate links to those 65; without it, 48 properties link. Likewise the nine decoders' `decode` totality candidates each link to all three properties that call some `decode` (P2.6 and two integer-edge paths), `SwiftCloneDetectorAdapter.read(_:pass:)` to the build-output and results-file properties, `CountedMetrics.value` to P7.2, and `CallReferenceBuilder.unspecialized(_:)` to the `unspecialized` property. Step 5b saw the `value` case; with every suite built, the effect is wide. It is SwiftStats' own linking rule, a product observation for the owner, not a test defect.

## Left open

- Code spans in SwiftEffectInference's heuristic reasons. Since 2026-12-08 the "calls `…`" reason in `inferredVia`, and every collector failure or skip reason that puts a command, tool or executable in a code span, fence it with `MarkdownCode.span` (U15). Text with no backtick keeps its bytes, and a stored report keeps the reasons it was written with (U14). Carry refusal reasons keep one backtick: they are only thrown and printed, never written to Markdown, so U15 doesn't cover them. This item once said they broke in Markdown, which was wrong. The heuristic reasons (``from the callee name `insert` ``) are written by SwiftEffectInference and stored as given, so an escaped callee name can still break their span. They are out of scope here.
- Tool stderr in collector reasons. A reason quotes the tool's stderr as given after the command's span, so a `*`, `_`, `<`, `[` or backtick in it reaches the Markdown collectors table unescaped. The table escapes only pipes and line breaks.
- The inverted coverage function region.
- Negative execution counts in coverage exports.
- The kind-first contract.
- `GlobPattern`'s `==` and `Hashable`.
- Gap and expansion branches in `CoverageSegmentBuilder`.
- `options` keys no reader reads.
- The scope of the negative-occurrence refusal.
- `!!str null`, and plain `1`, `true` and `~` as collector names.
- List items given null.
- PRD wording for §7.8, §7.12 (the mappers' tie-breaks) and §7.16.
- `USRJoin.collisions` after the round limit.
- Shrinking has no bound.
- `--skip` follows Xcode 27.2's Testing library (version 2403). A later one that reads `tag:` and `id:` as upstream swift-testing does would need the old reading back.
- A `--skip` regex that names a label written `` `init` ``, `` `self` `` or `` `Self` ``: the label's backticks aren't recorded, so `TestSkipFilter` writes it bare, where Swift Testing keeps them (PRD §7.8).
- The differential draws no interface buffer place. A hand probe found both sides agree.
- The checkers keep some texts as raw Python strings where Swift merges NFC-equal ones: `coverage-check.py`'s owners and keys, `mutation-check.py`'s killing tests and suspects, and `index-check.py`'s property families. Two spellings of one name count twice there. The sort sweep didn't change this.
- Step 9's property gaps: 36 `CrossCheck` survivors in branches the generators don't reach, and three in the syntax coupling builder and attribution (see Group 6). Widening `CrossCheckFactsGen` to reach them is the next calibration step.
- `receiversSumToFanOut` detects no operator mutant. Sums that stay equal while counts swap pass it by design, so its strength rests on the examples.
- `rowsRoundTrip` at 5.9 s and `classificationMatchesReference` at 1.15 s are over their caps.
