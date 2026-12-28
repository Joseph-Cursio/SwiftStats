# M7b results

**Date:** 2026-12-10 · **Toolchain:** Apple Swift 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1, Xcode 27.2, SDK 27.2) for SwiftStats, swift-collections and swift-argument-parser; SIP's `.swift-version` selects swift.org 6.4.1, so its T1 build and `libIndexStore.dylib` are 6.4.1's · **Machine:** Apple M3, 8 cores, 24 GB, macOS 27.2.1 · **Libraries:** SwiftCodeMetrics 0.3.0, swift-syntax 603.0.2, the platform table of SDK 27.2 read from `SwiftCodeMetrics_SwiftCodeMetrics.bundle`; indexstore-db's `IndexStore` at `64aa0b2`; SwiftLint 0.65.1 · **SwiftStats:** release build of tree `efc343e9`, step m7b-09's tree in this chain over `c281da7`; `swiftstats` 0.0.1, 50,796,552 bytes, sha256 `a0c6379d…d69b`. Steps m7b-09b and m7b-09c follow it and change sources, tests and scripts (design erratum E9, see "Audit fold"), and step m7b-10 rewords one doc comment in `Sources/SwiftStatsCore/Scan/ScanReport.swift`. After the done-when audits, coll's steps 1 to 4 were rerun with a release build that carries design erratum E9 (`swiftstats` 50,829,176 bytes, sha256 `c945d4cd…37af`, built from a tree whose sources, tests and scripts equal step m7b-09c's); see "Audit fold". Step 11 (`localTypePlacement`, §9) changes sources, tests and scripts; it reran the fixture, SIP, coll and SAP with a release build of its own tree (`swiftstats` 50,811,480 bytes, sha256 `3279cf58…cc04`, scratch tree `3deb4e8b`, which differs only in `Docs/` from step 11's tree as first built, before its review and the audit's fixes changed sources, tests and scripts). Step 11's review reran them, and three probe packages, with a release build of scratch tree `cb7c4342`, whose sources, tests and scripts equal step 11's before the audit's fixes (`swiftstats` 50,886,552 bytes, sha256 `e38dee42…6903`). The audit's fixes (§9) reran them, the three probes and a fourth with a release build of scratch tree `f90a3bf2`, which differs from this tree in `Docs/`, one comment in `Scripts/coupling-check.py`'s header and two test files (examples and sample keys a second review of the audit's fixes changed; no source file) (`swiftstats` 50,892,792 bytes, sha256 `4c0357ee…a1ee`).

M7b scope (design v2, from PRD §11's M7b row): T0 coupling from SwiftCodeMetrics in one walk over SwiftStats' own parse; per-function, per-type and per-module values, type edges, cycles and import pairs, stored (migration v7) and diffed (diff schema 5); the index's type edges and system modules under a new `edges:` rule; and the cross-check, which lists every difference between the syntax and index sides by kind. SwiftInferProperties (SIP) at `79908525` and swift-collections 1.7.7 (coll) at `1fafba02` gate; swift-argument-parser 1.8.2 (SAP) at `6a52f32` is a non-gating extra, for plugin targets and a cross-module index cycle. The design is `m7b-design-v2.md` with its errata and the decisions file of 2026-12-09, with additions on 2026-12-10; both are kept beside this file, as `Docs/m7b-design-v2.md` and `Docs/m7b-decisions.md`. Bare § numbers below are the design's; the PRD's are written "PRD §". `Docs/PRD.md` in this tree is v0.2.23: v0.2.21 with design §11's changes applied, plus step 11's `localTypePlacement` (v0.2.22) and the owner's confirmation of its owner rule (v0.2.23).

The design lists 28 kinds plus `unclassified`; it listed 27 when the runs up to §9 were made. For erratum E5, a local type's members, which came up during step 7, the owner chose a 27th kind, `localTypePlacement` (2026-12-10). It landed in step 11, after the build (§9 below, "`localTypePlacement`"): the Coupling fixture's 2 `unclassified` items, both E5's, are now `localTypePlacement`, and its `unclassified` count is 0. Rerun with step 11's build, SIP, coll and SAP give the same items as before, field for field, kinds included; none has an item of E5's shape. The sections before §9 report the build's runs, before the 27th kind; their tables gain a `localTypePlacement` row of zeros. A 28th kind, `attributeName`, came on 2026-12-16 (§10 below): it takes SAP's 11 `unclassified` items. Everything before §10 is as it was measured then, with 27 kinds, their row numbers and the `edges: v1` rule.

## Done-when

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | The syntax values are stored, and an independent checker re-derives every stored value through its own SwiftCodeMetrics probe (the one-call `analyzeModule` path, its own joins and identities) | Met | `coupling-check.py syntax` and `rows` pass on both packages with 0 differences (27 and 36 checks). SIP: 13,557 records, each with a coupling block, 2,589 syntax types, 2,049 edges, 16 cycles, 105 import pairs and 17 modules equal the probe's, and the 25 function columns of 13,557 rows. coll: 7,307 records (7,248 computed, 59 `throughAccessors`), 518 types, 564 edges, 15 cycles, 96 pairs, 27 modules. The probe's describe gives the scan's targets and files (17 and 1,955; 27 and 713). |
| 2 | Every difference from the index side is listed by kind, with none `unclassified`; the checker re-derives the index rows from the store through libIndexStore and every item and kind from the stored facts | Met | `edges` passes on both (4,223 and 859 `typeEdge` rows, 60 and 68 system-module pairs, 0 mention tokens not found); `crosscheck` passes on both, item for item, with `counts` and `countsBySide` equal. SIP 3,120 items, coll 1,307; **`unclassified` 0 on both**. The Markdown's `### Syntax and index` prints "No difference is unclassified." on both. |
| 3 | Each kind's labels are audited against the source, five items per non-zero kind, by an agent that wrote neither the rule nor the checker | Met, after the audit fold | 13 non-zero kinds on SIP (61 items read) and 13 on coll (62 items read); every item's label was right. A second, independent audit per package read 61 (SIP), 67 (coll) and 63 (SAP) items with its own samples, and checked every conditional and system-module pair on coll. It found one wrong label on coll, `InternalCollectionsUtilities → Builtin`, and the value item it fed, both `buildConfiguration` although the imports are in active branches. One wrong label fails the step, so the rule was fixed (erratum E9) and coll's steps 1 to 4 were rerun; every label is now right. Verdicts below. |

**Audit fold.** Three agents who wrote neither the rules, the checker nor this document each audited one package again (`$D/audit-{sip,coll,sap}.md`). Their one product finding: `InternalCollectionsUtilities → Builtin` comes from three `import Builtin`s under `#if compiler(>=6.3)` (`MutableRef.swift:14–15`) and `#if compiler(>=6.4)` (`UnsafePointer+Extras.swift` and `UnsafeMutablePointer+Extras.swift`, lines 14–15). Under the 6.4.2 build these branches are active: `MutableRef.swift`'s 5 functions have USRs, and all three files are in `indexFile`. The index has no pair because it never records `Builtin` (`indexSystemModule` for the module holds only `Swift` and `_SwiftConcurrencyShims`), so `systemModule` is the true reason, but rule 1 as E8 left it ("a conditional import of either is still `buildConfiguration`") took the pair first. Erratum E9 makes rule 1 leave a pair to `SwiftShims` or `Builtin`, with no target of that name, to rule 8, whatever its conditions; code, checker and reference changed together. On coll, four pairs (`ContainersPreview → Builtin` and `→ SwiftShims`, `InternalCollectionsUtilities → Builtin`, `SpanPreview → Builtin`) and two values (`InternalCollectionsUtilities.ceAll` and `SpanPreview.ceAll`) move from `buildConfiguration` to `systemModule`. The three pairs in inactive branches are right either way. All other 1,301 items are unchanged, field for field. SIP and SAP have no such pair, and the fixed checker's `crosscheck` passes on their stored step-1 results unchanged. The rerun of coll with the fixed build: T1 scan 38.69 s (`build` 26,387 ms, `index` 1,180 ms, `swiftstats` 3,712 ms; the T1 build was warm); all four checker modes PASS (27, 36, 17 and 33 checks; 6.85, 0.99, 4.26 and 0.63 s); 1,307 items, `unclassified` 0; scan JSON 37,660,824 bytes, blob 24,709,204 (1,430,645 compressed). Run against the old store, the fixed checker fails on exactly the four pairs and two values. The other findings corrected this document. coll's figures below are the rerun's where they changed (kinds, step 4's `report` sizes); step 1's times and steps 6 and 8 are the first build's, since a kind's label doesn't touch them.

Steps 0 and 4 to 8 of §10.4 also passed: the D5 refusal and migration, determinism and carry, the diff and trend, the 30 s bar (coll 6.56 s), and the missing bundle. SAP passed all four checker modes; its 11 `unclassified` items, all from one result builder, are reported below and don't gate.

## What M7b adds

- **One walk** over SwiftStats' own parse: SwiftCodeMetrics' `analyzeFile` per file (in parallel, in NFC byte order), `analyzeModule` per target (C99 names in, target names out) and a slim `analyzePackage`, giving complexity and coupling from the same pass. The platform table is read from the bundle beside the binary, never through SwiftCodeMetrics' `.bundled` accessor, and recorded as the `swiftstats` option `coupling platform table: <sdkVersion>`, or `missing` with a warning. `metrics` gains `couplingDefinition` (`coupling-2`), `platformTable` and `swiftSyntax`.
- **Per-function values** (`records[].coupling`): `couplingStatus`, fan-out with its implicit-member and chained counts, distinct base names, macro expansions, receivers by kind, parameter kinds and shared-state references.
- **Per-type values** (`syntaxCoupling.types`): sizes, WMC, LCOM4, `ce` split into package, family and external, `caWithinModule`, cycles; **type edges** with reference attribution and `aliasOnly`; **import pairs** with conditional and exported facts; **module values** from `analyzePackage`; unresolved extensions.
- **Store migration v7**: 25 nullable `function` columns and the tables `syntaxType`, `syntaxTypeEdge`, `syntaxModuleEdge`, `syntaxUnresolvedExtension`, `typeEdge` and `indexSystemModule`. Scan JSON `schemaVersion: 10`, diff 5; report 6, top 5 and trend 1 unchanged.
- **The index side**: every non-test referrer of a production type kept as a `typeEdge` row keyed by USR, with a mask (edge, same or other target, owner or foreign target, nested, implicit, type mention with its site class, enum-case member, other member), and each target's system modules, under the `index` option `edges: v1` (`v5` since 2026-12-28, erratum E17, with a bit for a plain mention in an extension abroad). M7 snapshots have no such option, so a plain rescan refuses with "`index` was collected without an `edges:` rule (before M7b)".
- **The cross-check** (`syntaxCoupling.crossCheck`, kept in the scan JSON only, recomputed by every scan from the stored facts, so a carried index classes as a fresh one does; `report` reprints it): module pairs, module values, edges, referrers and cycles compared, each difference an item with one of the 28 kinds (26 until step 11's `localTypePlacement`, §9, and 27 until `attributeName`, §10), or `unclassified`.
- **Diff schema 5**: per-function coupling deltas with directions, a per-type block (added, removed, changed; deltas and facts), and the `coupling.*` roll-ups; `trend` reads `coupling.*` metrics.
- **Markdown**: a "Coupling (T0)" section and, in "Build and index", a "Syntax and index" subsection with counts, three examples per kind and the unclassified list.
- **`Scripts/coupling-check.py`**, the independent checker (modes `syntax`, `rows`, `edges`, `crosscheck`, `diff`), with **`Scripts/coupling-probe/`**, its own SwiftCodeMetrics probe package; **`Scripts/record-coupling-fixture.sh`**; and the **Coupling fixture** (`Tests/Fixtures/Coupling`, 27 files in seven targets).

## Results on the two packages

### Setup

Everything ran in the session scratchpad (`m7b-done/`, "`$D`"), with `--store` and `--config` outside each package. Nothing was built or run in the owner's repositories.

- **SwiftStats.** Step 9's tree `efc343e9` (m7b-09's tree in this chain) was not committed when the build ran, so it was exported with `git archive` into `$D/swiftstats` and built with `swift build -c release --product swiftstats`: 337.34 s by SwiftPM's count (352.6 s wall, under load), 0 warnings. A copy of the binary alone, without its bundles, is `$D/bin/swiftstats`. The M7 build for step 6 is probe-index's release build of `c281da7`.
- **Packages.** Fresh detached clones made with `git clone --no-local`: SIP `7990852508` and coll `1fafba0208` from probe-index's clones, SAP `6a52f32511` from the critic's.
- **Configs.** probe-index's `sip.yml` and `collections.yml` and the critic's `sap.yml`, with periphery off. SwiftProjectLint, swift-infer and swift-clone-detector aren't on PATH, so those collectors were skipped "not found on PATH"; SwiftLint and SwiftEffectInference ran.
- **Stores.** Step 0 used copies of probe-index's M7 store of SIP (v6, 1 snapshot, sha256 `3ee99ef0…245a`). Steps 1 to 5 used new stores.
- **The checker's probe** was built for release from a copy of `Scripts/coupling-probe` (sources identical to the repository's) in `$D/tools`. The checker ran as `python3 -I -B`; it left no `__pycache__`.

The runs took place from 20:03 to 20:17 UTC. Other sessions were running SwiftMutator reviews on this machine: the load average was 15 to 18 before step 1 and fell to about 5 by step 6. Step 1's times are therefore indicative; step 6's alternating runs were taken at a load average of 4 to 7.

### What each package gives

| | SIP `79908525` | coll `1fafba02` | SAP `6a52f32` (non-gating) |
|---|---|---|---|
| Targets (test) | 17 (8): 6 library, 2 executable, 1 macro | 27 (13) | 21 (7): 3 library, 9 executable, 2 plugin |
| Records; with a coupling block; status | 13,557; 13,557; all `computed` | 7,307; 7,307; 7,248 `computed`, 59 `throughAccessors` | 1,546; 1,546; 1,543 and 3 |
| Syntax types (extension groups) | 2,589 (26): struct 1,774, enum 601, class 177, protocol 10, actor 1 | 518 (115) | 838 (64) |
| Syntax type edges; cycles (largest) | 2,049; 16 (9) | 564; 15 (10) | 853; 2 (42) |
| Import pairs; import facts; unresolved extensions | 105; 4,659; 0 | 96; 697; 0 | 55; 261; 0 |
| Index `typeEdge` rows; system-module pairs; production types; module edges | 4,223; 60; 1,148; 79 | 859; 68; 191; 65 | 1,106; 54; 245; 26 |
| Agreements: pairs, values, edges, referrers, cycles | 79, 71, 1,645, 1,645, 13 | 60, 92, 290, 290, 8 | 26, 90, 589, 589, 0 |
| Items: pairs, values, edges, referrers, cycles, test modules | 26, 14, 2,162, 903, 9, 6 (3,120) | 41, 43, 451, 749, 15, 8 (1,307) | 29, 15, 366, 436, 5, 3 (854) |
| `unclassified` | 0 | 0 | 11 |
| Scan warnings | none | 1: the known `FixtureFlavor` local-type warning (§3.7) in `Tests/HashTreeCollectionsTests/TreeHashedCollections Fixtures.swift` | none |

SIP's and coll's numbers equal step 7's review runs exactly (the audit fold relabels six coll items but changes no number in this table).

### 0. Migration and the D5 refusal

On a copy of the M7 store of SIP, a plain `scan` in the SIP clone exited 1 with:

> Error: the snapshot of SwiftInferProperties at 7990852508 holds index results from 2026-12-09T03:38:41Z that this scan can't keep (`index` was collected without an `edges:` rule (before M7b)); run scan --index to collect them again, or --drop-index to replace them

- The store migrated: `user_version` 6 → 7, migrations v1 to v7, the snapshot count 1 → 1. The six v7 tables hold 0 rows, and no `function` row has a `couplingStatus`.
- A second copy was migrated by `report`, which then refused ("this snapshot's report was written with schema 9 and this SwiftStats reads 10; rescan the commit to rebuild it"). Its 42 v6 tables' `.dump`s equal the refused store's, 42 of 42. Against the pristine v6 store, 41 tables' v6 columns are equal; the 42nd, `grdb_migrations`, differs only by the v7 row. The pristine copy's sha256 is unchanged. (Step 0's own script built its column list with `quote(name)`, which selects string literals, so its hashes compared row counts only, as in step 4's first comparison. The audit fold redid the comparison on the columns themselves, for the refused store and the `report`-migrated one: 41 of 42 tables' v6 columns equal, `grdb_migrations` differing by the v7 row; a changed `function.name` in a copy is caught. `$D/audit-fold/step0/`.)
- `scan --drop-index` on a third copy: exit 0, 19.34 s. The T1 tables (`indexScan`, `indexUnit`, `indexFile`, `typeIndex`, `moduleEdge`, `familyReference`, `buildScan`, `deadScan`, `typeEdge`, `indexSystemModule`) hold 0 rows; `syntaxType` 2,589, `syntaxTypeEdge` 2,049, `syntaxModuleEdge` 105; build, index and periphery skipped; 13,557 function rows with a `couplingStatus`, 0 with a USR.

### 1. T1 scans

`scan --index --no-history --store $D/stores/<pkg>.sqlite --format json`:

| | SIP | coll | SAP |
|---|---|---|---|
| Whole scan, `time` | **201.58 s** (cold T1 build) | **36.91 s** | 24.23 s |
| `build` collector | 170,450 ms | 23,883 ms | 19,200 ms |
| `index` collector | 5,599 ms | 1,099 ms | 342 ms |
| `swiftstats` collector | 6,351 ms | 3,843 ms | 734 ms |
| Peak RSS (`time -l`) | 2,180,792,320 bytes | 1,674,067,968 | 1,356,627,968 |
| Scan JSON | 76,292,584 bytes | 37,660,987 | 10,045,847 |
| Stored report blob (compressed) | 51,031,202 bytes (3,304,234) | 24,709,367 (1,431,810) | 6,437,747 (411,554) |

`git status --porcelain` stayed empty in every clone after every step.

### 2. The independent checker

| Mode | SIP | coll |
|---|---|---|
| `syntax` | PASS, 27 checks: 13,557 records joined (54 `property_initializer` with no SwiftStats kind skipped), complexity and coupling equal; 2,589 types, 2,049 edges, 16 cycles (sizes 9, 4, 3, 3, then twelve 2s), 105 pairs, 0 unresolved extensions, 17 modules; the 25 columns of 13,557 rows; 135 module metrics; 0 join or §3.7 warnings expected and none present. 9.74 s | PASS, 27 checks: 7,248 joined (2 skipped), 7,307 coupling blocks; 518 types, 564 edges, 15 cycles (10, 8, 4, 3, 3, then ten 2s), 96 pairs, 27 modules, 7,307 rows, 215 module metrics; 1 §3.7 warning expected and present. 6.93 s |
| `rows` | PASS, 36 checks: schema, columns, NULLs, keys and indexes of the six v7 tables and the 25 columns; 927 `coupling.*` roll-up metrics. 1.55 s | PASS, 36 checks. 0.77 s |
| `edges` | PASS, 17 checks: its own ctypes read of the index; 9,350 type mentions in 766 files classed by the probe's `sites` mode; 4,223 rows (4,207 owner, 16 container) and 60 system-module pairs equal store and JSON; every `typeIndex` row's referrer counts and cycle follow from the rows (1,148); `edges:` right after `types:`; 0 tokens not found. 17.37 s | PASS, 17 checks: 859 rows, 68 pairs, 191 `typeIndex` rows. 4.30 s |
| `crosscheck` | PASS, 35 checks: every item and field, `counts` and `countsBySide`; 0 unclassified. 1.33 s | PASS, 33 checks. 0.61 s |

The checker's information lines: on SIP one record has no USR (`topLevelCode`); on coll 1,784 records have none in inactive `#if` branches and 6 read `unexplained` (M7's reasons, unchanged by M7b).

### 3. The kinds, counted and audited

Counts per kind (`counts`, list order; the seven fan-out kinds are in `notProducedInM7b` and absent here):

| Kind | Group | SIP | coll | SAP |
|---|---|---|---|---|
| `buildConfiguration` | A | 0 | 414 | 10 |
| `pluginTarget` | A | 0 | 0 | 22 |
| `noIndexValue` | A | 0 | 0 | 0 |
| `noSyntaxValue` | A | 0 | 0 | 0 |
| `identityShared` | A | 2 | 0 | 0 |
| `crossModuleCycle` | B | 0 | 0 | 1 |
| `crossModule` | B | 1,686 | 45 | 168 |
| `systemModule` | B | 40 | 23 | 28 |
| `reexport` | B | 0 | 11 | 0 |
| `testScope` | B | 6 | 8 | 3 |
| `extensionPlacement` | C | 22 | 80 | 117 |
| `nestingFamily` | C | 578 | 409 | 82 |
| `localTypePlacement` | C | 0 | 0 | 0 |
| `qualifierReference` | C | 165 | 52 | 64 |
| `signatureExpression` | C | 34 | 2 | 0 |
| `ownerlessReferrer` | C | 16 | 147 | 110 |
| `inferredReceiver` | D | 401 | 104 | 148 |
| `implicitMemberCase` | D | 160 | 0 | 58 |
| `typealiasExpansion` | D | 6 | 6 | 0 |
| `implicitOnly` | D | 4 | 6 | 32 |
| `unclassified` | | 0 | 0 | 11 |

By side, SIP's 2,162 edge items are 2,151 index-only and 11 syntax-only (`extensionPlacement` 8, `typealiasExpansion` 3), §10.4's guides exactly; the index-only ones are mostly `crossModule` (1,681), then `inferredReceiver` (199), `nestingFamily` (86), `qualifierReference` and `implicitMemberCase` (80 each) and `signatureExpression` (17). Its cycles are 16 syntax against 20 index; one of the 16, {`SoundnessArmReachCensusMeasuredTests`, `TypeCostCollector`}, is in the test target `SwiftInferCoreTests`, outside the compared scope, so the compared figures are 15 production cycles against 20, the guide's (13 agreements plus 2 syntax-side cycle items). Only `ceAll` differs among the module values (`systemModule`). coll's syntax-only edges are `buildConfiguration` 180 and `extensionPlacement` 40 against §10.4's guides of about 112 and 108: the sum is 220 either way, and the 180 are the guide's 112 edges from nominal types plus 68 from extension groups under `#if`, which rule 1 (`buildConfiguration`) now takes before rule 11 (`extensionPlacement`), where compare.md placed them; 40 + 68 is the 108. Its 17 `buildConfiguration` module pairs are the guide's 15 conditional package pairs (13 to `Collections` under `COLLECTIONS_SINGLE_MODULE`, 2 under `UnstableSortedCollections`) plus 2 conditional pairs to modules that aren't targets (`_FoundationCollections`, `XCTest`). Five more conditional pairs to non-targets are `systemModule`: `_CollectionsTestSupport → Darwin` under `canImport`, since `indexSystemModule` holds it, and the four to `Builtin` (3) and `SwiftShims` (1), which the index records under no branch (erratum E9; one of them, `InternalCollectionsUtilities → Builtin`, is in active branches). Its 25 `qualifierReference` edges equal compare.md's 25 qualifier edges, which already counted a qualifier with members as a qualifier; 8 of them carry the `member` bit, the guide's "about 9". Cycles are 15 syntax against 16 index, the guide's. `crossModule` 41 is compare.md's 37 plus its 4 foreign-extension edges (coll has no index-only `extensionPlacement` edge), since cross-module now comes first. As §10.4 says, the checker's tallies decide, and they match the scan's. Its `reexport` items are `CollectionsModuleTests`' pairs through `Collections`' `@_exported import`s. The `countsBySide` tables are in `$D/out/<pkg>/summary.txt`.

**Three examples per kind** (the first three items in item order, as the Markdown shows them):

| Kind | Package | Family, side | First three items |
|---|---|---|---|
| `buildConfiguration` | coll | modulePairs syntax | `BasicContainersTests` → `Collections`; `BitCollectionsTests` → `Collections`; `ContainersPreview` → `Collections` |
| `buildConfiguration` | SAP | modulePairs syntax | `ArgumentParser` → `Android`; `ArgumentParser` → `Bionic`; `ArgumentParser` → `C` |
| `pluginTarget` | SAP | modulePairs syntax | `GenerateDoccReference` → `Foundation`; `GenerateDoccReference` → `PackagePlugin`; `GenerateManual` → `Foundation` |
| `identityShared` | SIP | edges index, referrers index | `SwiftInferCore::EqualityBodyClassifier` → `SwiftInferCore::Collector` at `EqualityBodyShape.swift:170`, as an edge and as a referrer (the only two) |
| `crossModuleCycle` | SAP | cycles index | the 46-type cycle {`AnyOptionGroup`, `Argument`, `ArgumentDecoder` and 43 more} across `ArgumentParser` and `ArgumentParserToolInfo` (the only one) |
| `crossModule` | SIP | edges index | `SwiftInferCLI::AcceptCheckResult` → `SwiftInferCore::DecisionRecord` and → `SwiftInferCore::PostAcceptanceOutcomeKind` at `SwiftInferCommand.AcceptCheck.swift:12` and `:13`; `SwiftInferCLI::ActionAlphabetScanner` → `SwiftInferCore::SwiftSourceFiles` at `ActionAlphabetScanner.swift:147` |
| `crossModule` | coll | edges index | `BasicContainers::RigidArray` → `_CollectionsTestSupport::ArrayLayout` at `ArrayLayout.swift:89`; `BasicContainers::UniqueArray` → the same at `:101`; a third into `_CollectionsTestSupport` |
| `crossModule` | SAP | edges index | `ArgumentParser::CompletionsGenerator` → `ArgumentParserToolInfo::ToolInfoV0` at `CompletionsGenerator.swift:127`; `ArgumentParser::DumpHelpGenerator` → the same at `DumpHelpGenerator.swift:15`; a third |
| `systemModule` | SIP | modulePairs syntax | `SwiftInferCLI` → `Foundation`; `SwiftInferCLITests` → `Foundation`; `SwiftInferCLITests` → `Testing` |
| `systemModule` | coll | modulePairs syntax | `BasicContainersTests`, `BitCollectionsTests` and `CollectionsModuleTests` → `XCTest` |
| `systemModule` | SAP | modulePairs syntax | `ArgumentParser` → `Darwin`, → `Foundation`, → `os` |
| `reexport` | coll | modulePairs index | `CollectionsModuleTests` → `BitCollections`, → `DequeModule`, → `HashTreeCollections` |
| `testScope` | SIP | testModules syntax | `SwiftInferCLITests` (141 syntax edges), `SwiftInferCoreTests` (150), `SwiftInferIntegrationTests` (68) |
| `testScope` | coll | testModules syntax | `BasicContainersTests` (9), `ContainersTests` (1), `DequeTests` (3) |
| `testScope` | SAP | testModules syntax | `ArgumentParserEndToEndTests` (166), `ArgumentParserPackageManagerTests` (17), `ArgumentParserUnitTests` (17) |
| `extensionPlacement` | SIP | edges index | `SwiftInferCore::EffectAnnotationAdvice` → `SwiftInferCore::FunctionSummary` at `SwiftInferTemplates/EffectAnnotationAdvice+Build.swift:9`; `FunctionSummary` → `Evidence` at `SwiftInferTemplates/FunctionSummary+Evidence.swift:41`; a third |
| `extensionPlacement` | coll | edges syntax | `BasicContainers::Range` (extension group) → `_HTable.Bucket` at `_HTable+Bucket.swift:165`; `UnsafeMutableBufferPointer` (extension group) → `_HTable.Bucket`; a third |
| `extensionPlacement` | SAP | edges index | `ArgumentParserToolInfo::ArgumentInfoV0` → `CommandInfoV0` at `ArgumentParser/Completions/CompletionsGenerator.swift:246`; `CommandInfoV0` → `ArgumentInfoV0.CompletionKindV0`; a third |
| `nestingFamily` | SIP | edges index | `ActionSequenceStubEmitter.Inputs` → `ActionSequenceStubEmitter.SeedTrace` at `ActionSequenceStubEmitter+Types.swift:29`; `CorpusManifest.Entry` → `CorpusManifest.Measurement`; a third |
| `nestingFamily` | coll | edges index | `_HTable.Bitmap` → `_HTable.Bucket` at `_HTable+Bitmap.swift:24`; `_HTable.BucketIterator` → `_HTable.Bucket` at `_HTable+Iteration.swift:43`; a third |
| `nestingFamily` | SAP | edges index | `Mutex._Buffer` → `Mutex._Lock` at `Mutex.swift:96`; `SplitArguments.Element` → `SplitArguments.Index` at `SplitArguments.swift:103`; a third |
| `qualifierReference` | SIP | edges index | `AssociativityStubEmitter` → `RoundTripStubEmitter` at `AssociativityStubEmitter.swift:33`; `BuildDiagnostics` → `VerifierSubprocess` at `BuildDiagnostics.swift:29`; a third |
| `qualifierReference` | coll | edges index | `TreeSet` → `TreeDictionary` at `TreeSet+SetAlgebra Initializers.swift:71`; `_UnmanagedHashNode` → `_RawHashNode`; a third |
| `qualifierReference` | SAP | edges index | `ArgumentArrayParsingStrategy` → `ArgumentDefinition` at `Argument.swift:111`; `ArgumentDefinitionContainer` → `ArgumentDefinition`; a third |
| `signatureExpression` | SIP | edges index | `BaselineLoader`, `ConfigLoader` and `DecisionsLoader` → `DefaultFileSystemReader`, each in a default argument (`BaselineLoader.swift:38`, `ConfigLoader.swift:49`) |
| `signatureExpression` | coll | edges index, referrers index | `Rope.Builder` → `BigString._Chunk` at `BigString+Builder.swift:44`, as an edge and a referrer (the only two) |
| `ownerlessReferrer` | SIP | referrers index | the free function `indexSummaryLine(merged:indexPath:counts:diff:dryRun:)` → `IndexDiff`, → `IndexFreshCounts`, → `IndexStore` (`SwiftInferCommand.Index.swift:103` to `:106`) |
| `ownerlessReferrer` | coll | referrers index | `type:BasicContainers\|RigidArray\|` → `RigidArray` at `RigidArray+Replacements.swift:104`; the same for `UniqueArray`; a third |
| `ownerlessReferrer` | SAP | referrers index | a function in `extension BidirectionalCollection where Element == …` → `ArgumentDefinition` at `HelpGenerator.swift:510`; two more |
| `inferredReceiver` | SIP | edges index | `ActionSequenceStubEmitter` → `ActionCaseSpec` at `ActionSequenceStubEmitter+TraceMining.swift:27`; `BaselineLoader` → `JSONArtifactStore.Result` at `BaselineLoader.swift:46`; a third |
| `inferredReceiver` | coll | edges index | `Deque` → `_UnsafeDequeSegments` at `Deque+Collection.swift:113`; `Deque` → `_UnsafeMutableDequeSegments` at `:702`; a third |
| `inferredReceiver` | SAP | edges index | `ArgumentDefinition` → `ExpressibleByArgument` at `ArgumentDefinition.swift:270`; `ArgumentSet` → `ArgumentDefinition.Kind` at `ArgumentSet.swift:90`; a third |
| `implicitMemberCase` | SIP | edges index | `CorpusRunPlan` → `CorpusCheckout` at `CorpusRunPlan.swift:107` (`case let .missing(path)`); `CuratedStdlibCatalog` → `CuratedEntryKind`; a third |
| `implicitMemberCase` | SAP | edges index | `Argument` → `ArgumentDefinition.Kind` at `Argument.swift:341`; `Argument` → `ArgumentDefinition.ParsingStrategy`; a third |
| `typealiasExpansion` | SIP | edges syntax | `StrategistDispatchEmitter.Inputs` → `RoundTripStubEmitter.SeedHex` at `StrategistDispatchEmitter+Inputs.swift:52`; → `RoundTripStubEmitter.TrialBudget`; a third |
| `typealiasExpansion` | coll | edges syntax | `TreeDictionary.Values` → `_HashNode` at `TreeDictionary+Values.swift:23`; `BigString.Index` → `Rope` at `BigString+Index.swift:17`; a third |
| `implicitOnly` | SIP | edges index, referrers index | `SpeculativeRefactorRunner` → `SettingOverride` at `SpeculativeRefactorRunner+Machinery.swift:68` (`includePossible: true`); `SwiftInferCommand.ScaffoldKitSuites` → `SettingOverride`; a third |
| `implicitOnly` | coll | edges index | `_HashNode` → `_Bitmap.Iterator` (`for (bucket, slot) in …itemMap`); `_HashNode.Builder` → `_Bitmap.Iterator`; a third |
| `implicitOnly` | SAP | edges index | `HelpCommand` → `NameSpecification` at `HelpCommand.swift:16`; `generate-manual`'s `ArgumentSynopsis` and `Author` → `MDocBuilder` |

**The audit** (§10.4 step 3). For each non-zero kind on SIP and coll, five items spread evenly through the kind's items (all, if fewer) were read against the source in the clones: the item's position, both declarations, and for cycles every edge item inside the overlap group's union (`$D/out/audit-cycles.txt`). The auditor wrote neither the rules nor the checker. **Every label is right.** Per kind:

| Kind | Package: items read | Verdict and what the source shows |
|---|---|---|
| `identityShared` | SIP: 2 of 2 | Right. `Collector` is a local class in six functions of `EqualityBodyShape.swift` (lines 158 to 307); their 6 USRs share M7's identity `(SwiftInferCore, Collector, "")`, and the reference at `EqualityBodyShape.swift:170` (`let collector = Collector(viewMode: .sourceAccurate)`) can't be told apart by identity. |
| `crossModule` | SIP: 5; coll: 5 | Right, all ten. Each edge crosses targets (`SwiftInferCLI` → `SwiftInferCore`, `SwiftInferTemplates` → `SwiftInferCore`, `BitCollections` → `InternalCollectionsUtilities`, `HashTreeCollections` → `InternalCollectionsUtilities` through `extension TreeSet: _UniqueCollection {}`), where SwiftCodeMetrics' `ce` is module-local. Two are extensions in another target (`extension VerifyEvidenceLog: JSONArtifact` in `SwiftInferCLI`; `RigidArray`'s `init(layout:)` in `_CollectionsTestSupport`), which the list's precedence puts before `extensionPlacement`; the syntax side lists the same extensions as `extensionPlacement`. |
| `systemModule` | SIP: 5; coll: 5 | Right. Pairs to `Foundation`, `Testing` and `XCTest` (first lines of the files, no `#if`); the `ceAll` values differ by exactly the system-module pairs `explainedBy` names (`SwiftInferCoreTests`: 12 against 8 with `CryptoKit`, `Darwin`, `Foundation`, `Testing`). Audit fold: the six items E9 moves here are right; the index records `Builtin` and `SwiftShims` under no branch (`InternalCollectionsUtilities.ceAll` 2 against 0, explained by its `Builtin` and `SwiftShims` pairs; `SpanPreview.ceAll` 2 against 1, by `Builtin`). |
| `testScope` | SIP: 5; coll: 5 | Right. Every module is a target of type `test` with syntax edges, outside the index's production scope. |
| `extensionPlacement` | SIP: 5; coll: 5 | Right. Members of `extension EffectAnnotationAdvice` in `SwiftInferTemplates` (index: foreign target); `extension Array where Element == LayoutNode`; `extension VerifyEvidenceLog: JSONArtifact` and `extension InteractionDecisions: JSONArtifact` (`JSONArtifactStore.swift:246`, `:256`); `extension Range where Bound == _HTable.Bucket`; `extension Sequence where Element: _RopeItem`. SIP's index cycle `{FunctionSummary, Signal}` is closed by two edges from extensions in `SwiftInferTemplates` (`FunctionSummary+Signals.swift:15`, `FunctionSummary+NonDeterministicVeto.swift:38`), both `extensionPlacement`. |
| `nestingFamily` | SIP: 5; coll: 5 | Right. Sibling edges in one family (`ActionSequenceStubEmitter.Inputs` → `.SeedTrace`; `_HTable.Bitmap` → `_HTable.Bucket` through `package typealias Bucket = _HTable.Bucket`; `Rope._UnmanagedLeaf` → `Rope._Item`) and outer-to-nested referrers (`InteractiveTriage` → `.ArityFreeLaw`, `MembershipTest` → `.Kind`, `OrderedDictionary` → `.Values`). coll's syntax cycle over `BigString` and `BigSubstring` and their views sits inside a 13-type index group whose extra edges are `nestingFamily`, `qualifierReference` and `inferredReceiver`, all classed. |
| `qualifierReference` | SIP: 5; coll: 5 | Right. The type is named only before a dot: `RoundTripStubEmitter.SeedHex`, `IndexStore.Index`, `CorpusManifest.Entry`, `SwiftInferCommand.Verify.SurveyOutcome`, `TreeDictionary<Element, Value>.Keys`, `BigSubstring.UnicodeScalarView`, `_RawHashNode.UnsafeHandle`, `BigString.UTF8View.Iterator`. The two syntax cycles (`{StrategistDispatchEmitter, SwiftInferCommand.Verify}`; `{TreeDictionary.Keys, TreeSet}`) sit in larger index groups closed by qualifier edges only. |
| `signatureExpression` | SIP: 5; coll: 2 of 2 | Right. Default arguments (`fileSystem: FileSystemReader = DefaultFileSystemReader()`, `diagnostics: … = PrintDiagnosticOutput()`, `isolation: … = TargetIsolation.defaultIsolation(forFile:)`) and an extension's generic argument (`extension Rope<BigString._Chunk>.Builder`). |
| `ownerlessReferrer` | SIP: 5; coll: 5 | Right. A free function (`indexSummaryLine`, `checkSetAlgebra`), top-level code (`SoundnessProbe.run()` in `main.swift`), and extensions of types the package doesn't declare (`extension Array where …`, `extension Sequence where …`, `extension Slice: _SortedCollection`, `extension UnsafeMutableRawBufferPointer: TestPrintable`), none of which has an owner type on the syntax side. |
| `inferredReceiver` | SIP: 5; coll: 5 | Right. Members reached on values whose type is never written: `inputs.actionAlphabet.first(where:)` (an `ActionCaseSpec`), `build.exitCode`, `ViewModelRefintResolver.resolve(candidate)?.predicate`, `segments.first.count`, `__storage!.header.reservedScale`, `startSlot.position`, `it.advanceToNextUnoccupiedBucket()`, `leaf.read { $0.children[…] }`. SIP's 9-type syntax cycle sits inside an 11-type index group whose extra edge, `InteractiveTriage` → `ReceiverConstructionSource` (`InteractiveTriage+AcceptSetup.swift:181`), is `inferredReceiver`. |
| `implicitMemberCase` | SIP: 5 | Right. `case let .missing(path)` (`CorpusCheckout` is an enum with `case missing(path:)`), `carrierKind: .tca`, `kind: .kitEqualityOracleRefuted`, `harness: .swiftTesting`. |
| `typealiasExpansion` | SIP: 5; coll: 5 | Right. Syntax-only edges through aliases: `StrategistDispatchEmitter`'s `typealias SeedHex = RoundTripStubEmitter.SeedHex` and `TrialBudget`; `public typealias InteractionPostAcceptanceOutcomeKind = PostAcceptanceOutcomeKind` (`aliasOnly`); `typealias _Node = TreeDictionary._Node`; `typealias _Rope = BigString._Rope`; `var path: _Path`. SwiftCodeMetrics expands the alias; the index stops at it. |
| `implicitOnly` | SIP: 4 of 4; coll: 5 | Right. Only implicit references: `includePossible: true` builds a `SettingOverride`, an `ExpressibleByBooleanLiteral` enum; `for … in` loops call `_Bitmap.Iterator` and `Rope.Iterator`. |
| `buildConfiguration` | coll: 5 | Right. `import Collections` under `#if COLLECTIONS_SINGLE_MODULE`; `ContainerIterator` → `ContainerFilter`, `ContainerDrain` → `Drain` and the 3-type cycle `{Container, ContainerFilter, ContainerIterator}` under `#if compiler(>=6.4) && UnstableContainersPreview`; `SortedSet.Iterator` → `_BTree.Iterator` under `#if UnstableSortedCollections`. The T1 build defines none of these flags. The second audit checked all 21 pairs and found `InternalCollectionsUtilities → Builtin` wrong (active `#if compiler(>=6.3)`/`(>=6.4)` branches), with the `ceAll` value it fed. E9 moved it, the other three toolchain pairs and two values to `systemModule`; the 17 pairs left are in branches that really are inactive. |
| `reexport` | coll: 5 | Right. `CollectionsModuleTests` imports `Collections`, whose `Collections.swift:15–19` (inside `#if !COLLECTIONS_SINGLE_MODULE`, lines 14–20) `@_exported import`s five modules, `BitCollections`, `DequeModule`, `HashTreeCollections`, `HeapModule` and `OrderedCollections`; the index's five package edges from `CollectionsModuleTests` to them have no importing file, and each of the five modules' `caTests` values, and `CollectionsModuleTests.cePackage`, differ by exactly those five pairs. |

The sampled items and their source lines are in `$D/out/{sip,coll}/audit-sample.txt`.

**The Markdown** (`report --format markdown`): both packages' `### Syntax and index` show the counts table, the examples table and "No difference is unclassified.".

### 4. Determinism and carry

- **Scan JSON.** Two `scan --no-history --no-store --format json` runs on each package were byte-identical: SIP 51,977,520 bytes (14.73 and 14.38 s), coll 27,183,243 bytes (7.25 and 6.85 s). The scan JSON has no timing field to delete (no collector milliseconds, no start or end time), so the `jq` deletion §10.4 asks for removed nothing, and the files compare raw.
- **`report`** byte-identical twice in each format: SIP JSON 81,105,025 bytes, Markdown 58,545; coll 40,251,263 and 81,038 with the first build, and 40,251,099 and 81,380 in the audit fold's rerun, whose Markdown again says "No difference is unclassified.". The rerun's T0 scan JSON is byte-identical twice too (27,183,243 bytes; 6.51 and 6.57 s), and its carry (9.25 s) keeps one snapshot, with all seven tables equal on their columns, the cross-check equal (1,307 items), and `rows` and `crosscheck` passing on the carry snapshot.
- **Carry.** A plain `scan` after `scan --index` on the same tree, on a copy of each T1 store (19.82 s and 9.30 s), kept one snapshot; `build`, `index` and `periphery` read "carried from the scan of …", and the carried `index` options include `edges: v1: …`. `typeEdge` (4,223 and 859 rows), `indexSystemModule` (60 and 68), `typeIndex`, `moduleEdge`, `syntaxType`, `syntaxTypeEdge` and `syntaxModuleEdge` are equal, column for column, against the T1 snapshot; the cross-check, `index.typeEdges` and `index.systemModules` in the JSON are equal too. (The first comparison script selected quoted column names as string literals, so it compared only row counts; the comparison was rerun on the columns themselves, each package's T1 snapshot against the carry snapshot.)
- `git status --porcelain` empty after every step.

### 5. Diff and trend

SIP's parent `0b97706d` and the commit before it `d6b5a225`, scanned at T0 into the T1 store (17.31 and 16.08 s), so three snapshots by one build (`swiftstats` identity `sha256:a0c6379d…`) exist.

- **`diff 0b97706d 79908525`**: exit 0. The `types` block has 50 entries: 2,568 older and 2,589 newer syntax types, 21 added, 0 removed, 29 changed (facts: `lcom4` 1; deltas: `nom` 16, `wmcCognitive` 10, `wmcDecisions` 19, `ceTotal` 6, `caWithinModule` 7, `ceFamily` 7, `noa` 6), for example `SwiftInferCommand.Verify`: `ceFamily` 40 → 41, `ceTotal` 52 → 53, `nom` 77 → 80. **`coupling-check.py diff` passes** (25 checks), with 74 `coupling.*` roll-up deltas and every function coupling delta and direction equal.
- **`diff d6b5a225 0b97706d`**: 0 types added or removed, 2 changed; the checker passes (13 roll-up deltas).
- **`trend coupling.module.instability --module SwiftInferCore`**: three points (0, 0, 0; `SwiftInferCore` depends on no other package module), `offLine` 0, no break.

### 6. Performance (PRD §12 criterion 1)

`scan --no-history --no-store` (T0), warm, M7b's build against M7's (`c281da7`), same command, clone and config, one warm-up each, then three alternating runs each, at a load average of 4 to 7:

| | M7 runs (median) | M7b runs (median) | Delta | Peak RSS, M7 → M7b (median) |
|---|---|---|---|---|
| coll | 6.61, 6.57, 6.54 s (**6.57 s**) | 6.56, 6.52, 6.57 s (**6.56 s**) | −0.01 s | 414.3 → 461.8 MB (+47.5 MB) |
| SIP (no bar) | 14.13, 14.01, 14.56 s (14.13 s) | 14.94, 14.64, 14.60 s (14.64 s) | +0.51 s | 830.9 → 1,013.6 MB (+183 MB) |

coll stays under 30 s, and M7b adds no measurable time there: the coupling calls run on the parse and walk complexity already paid for. Both memory deltas are inside §1.7's +300 MB, so the fallback wasn't needed. The configs skip SwiftProjectLint, swift-infer and swift-clone-detector (not on PATH), which M7's done-when had in its 14.28 s run at `a807eb67`; M7b doesn't touch those collectors, so that figure plus this delta is the full shape's estimate.

### 7. SAP, non-gating

Steps 1 to 3 on SAP. All four checker modes pass: `syntax` 27 checks (1,546 records, 838 types, 853 edges, 21 modules), `rows` 36, `edges` 17 (1,106 rows, 54 pairs, 0 tokens not found), `crosscheck` 35. Against §10.4's expectations:

- **21 modules, 14 production**: yes (7 test targets).
- **`pluginTarget` items for the 2 plugin targets**: 22 (4 module pairs, 2 module values, 8 syntax-only edges and 8 referrers), over 10 syntax-only types by identity, with 6 names: `GenerateDoccReferencePlugin`, `GenerateManualPlugin`, and `GeneratePlugin`, `GeneratePluginError` and the extension groups `ArgumentExtractor` and `URL`, these four in both plugin targets (`GenerateDoccReference` and `GenerateManual`), which share the `GenerateCommon` sources.
- **The 46-type index cycle as `crossModuleCycle`**: yes, across `ArgumentParser` and `ArgumentParserToolInfo`. It overlaps the 42-type syntax cycle in `ArgumentParser`, which is `crossModule`.
- **The three other index-only cycles**: two are `qualifierReference` (4 and 5 types in `ArgumentParser`); the third, 5 types in `generate-manual` (`Container`, `Empty`, `MDocASTNodeWrapper`, `MDocBuilder`, `MDocComponent`), is `unclassified`.
- **Module pairs 26/26 equal**: yes (26 agreements).

**The 11 `unclassified` items** are 5 edges, the same 5 as referrers, and that cycle, all from `generate-manual`'s result builder `MDocBuilder`:

- `Tools/generate-manual/DSL/Core/ForEach.swift:18:6`: `@MDocBuilder builder: @escaping (C.Element, C.Index) -> MDocComponent`
- `Tools/generate-manual/DSL/List.swift:15:9`: `init(@MDocBuilder content: () -> MDocComponent) {`
- `Tools/generate-manual/DSL/Core/MDocComponent.swift:14:4`: `@MDocBuilder` (on a protocol requirement)
- `Tools/generate-manual/DSL/Section.swift:16:24`: `init(title: String, @MDocBuilder content: () -> MDocComponent) {`
- `Tools/generate-manual/DSL/SinglePageDescription.swift:19:27`: `var body: MDocComponent {`, the item's first position; the explicit mention that makes the item unclassified is `@MDocBuilder` on `var core` at `SinglePageDescription.swift:25:4`, which gives the merged mask its `typeMention` and `sitePlain`

The index files a plain type mention for a custom attribute's name, and SwiftCodeMetrics records no type edge for it (it lists custom attributes on their own, which SwiftStats doesn't store, §2.6). No listed kind covers it: `signatureExpression` covers an attribute's arguments, not its name, and step 11's `localTypePlacement` doesn't explain these either (SAP has no production local type, and none of the five referrers names `MDocBuilder` through one). Where the builder is only inferred, with no explicit mention in the referrer, the edge is `implicitOnly`: 15 of SAP's 16 `implicitOnly` edges go to `MDocBuilder` (such as `ArgumentSynopsis` and `Author`). Neither gating package has an item of this shape: both have 0 `unclassified`. A fix was left to the owner, who chose a 28th kind, `attributeName`, on 2026-12-16 (§10).

Times: scan 24.23 s, peak RSS 1,356,627,968 bytes; `build` 19,200 ms, `index` 342 ms, `swiftstats` 734 ms.

### 8. The missing bundle

In one store, `$D/stores/coll-bundle.sqlite`:

- `$D/bin/swiftstats scan --no-history` (the binary alone) at coll's parent `ea11add6`: exit 0, no crash, with the warning "SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in …/m7b-done/bin): platform types count as external, and coupling records "platform table: missing", so it doesn't compare with a scan that found the table. Copy SwiftCodeMetrics_SwiftCodeMetrics.bundle from the build's products folder beside the binary." `metrics.platformTable` is `missing`, and the `swiftstats` options end with `coupling platform table: missing`.
- The release build, bundle in place, at `1fafba02`: `platformTable` `27.2`, option `coupling platform table: 27.2`, no warning. Both snapshots have the same `swiftstats` identity (`sha256:a0c6379d…`).
- `diff ea11add6 1fafba02`: `swiftstats` is `not-comparable`, "different options"; the `types` block is empty, and the Markdown says under its heading "Functions and roll-ups: not compared, since SwiftStats' own results don't compare: different options", so complexity drops out too, not only coupling. Every collector SwiftStats maps that ran in both goes with it: `dependencies` is `not-comparable`, "SwiftStats' build differs, and its own code reads the graph", and `swifteffectinference` "SwiftStats' build differs, and its own code maps the side effects" (`$D/out/step8/diff.md`), although both snapshots have the same `swiftstats` identity. Those two reasons came from `Comparability.needingOwnBuild` (`Sources/SwiftStatsCore/Diff/Comparability.swift`), which named a build difference whenever `swiftstats` didn't compare; a different option, such as the platform table or, before M7b, a `generated:` pattern, was enough. Since 2026-12-15 they say "SwiftStats' own results don't compare" there instead (PRD v0.2.24).

### 9. `localTypePlacement` (step 11, erratum E5)

The 27th kind is §6.3's row 13, in group C after `nestingFamily` and before `qualifierReference`, so the rows that were 13 to 27 are now 14 to 28. An index-only edge A → B is `localTypePlacement` when a nominal local type L whose owner is A has a production syntax edge to B, read by full identity before §6.2's merge. M7 counts a local type's stored properties from the code that declares it, so it credits the type around that code; SwiftCodeMetrics credits the local type. L's owner is the type M7 credits: the type of L's `localTo` record when that record has a type path (a method of A); else the innermost type record holding L's own record in its file, when it is a type's and not an extension's (a method of another local type, which M7 credits; a stored property's initial value, whose `localTo` is a SwiftCodeMetrics key that no function record has); else the first record up the `localTo` record's `parentKey` chain with a type path (a function nested in a method, an extension's included); else, when the innermost record is an extension's, the type the extension names in L's target, as M7 credits an extension's head (the initial value of an extension's static stored property, directly or in a function nested there; added by the audit's fixes, below). A local type in a free function has no owner and explains nothing, nor does one under an extension of another target's type or of a type outside the package, and holders of one identity whose owners differ give it none. The syntax-only twin, an edge L → B from such a local type, takes the kind when L's key is held by that one type alone and L's owner has an index edge to B. A referrer takes it through its edge item. Step 11 first built only the first of these steps; its review widened the owner (finding 1), after a probe showed M7 crediting the enclosing type in the other cases (see "Step 11's review" below). The code (`CrossCheck+LocalTypes.swift`), the checker (`coupling-check.py crosscheck`) and the PBT reference changed together; the scan JSON, the store and their schemas did not (scan `schemaVersion: 10`, migration v7, the same key paths and tables).

Each package was scanned again with `scan --index --no-history` into a fresh store, with step 10's configurations, and the checker's `crosscheck --all` and `rows --all` run on it. Every run passed. Items were matched on every field but the kind against step 10's scans (the fixture's against step 8b's):

| | Fixture | SIP | coll | SAP |
|---|---|---|---|---|
| Items (same items, field for field) | 73 | 3,120 | 1,307 | 854 |
| Items whose kind changed | 2 | 0 | 0 | 0 |
| `localTypePlacement` | 2 | 0 | 0 | 0 |
| `unclassified` | **0** (was 2) | 0 | 0 | 11 |
| Agreements: pairs, values, edges, referrers, cycles | 5, 29, 37, 37, 3 | 79, 71, 1,645, 1,645, 13 | 60, 92, 290, 290, 8 | 26, 90, 589, 589, 0 |
| `crosscheck`, `rows` checks | 35, 36 | 35, 36 | 33, 36 | 35, 36 |
| Scan (under load); peak RSS | 16.43 s; 0.58 GB | 399.01 s; 1.71 GB | 55.20 s; 1.65 GB | 36.88 s; 1.29 GB |

The fixture's two changes are `CouplingCore.Locals → CouplingCore.Ledger`, the index-only edge and its referrer (`Sources/CouplingCore/Locals.swift:7:25`), both `unclassified` → `localTypePlacement`: the two local `Collector`s in `Locals.first()` and `Locals.second()` hold `let ledger: Ledger` and `var ledgers: [Ledger]`. The fixture's kinds are now: `buildConfiguration` 4, `pluginTarget` 8, `identityShared` 6, `crossModuleCycle` 1, `crossModule` 4, `systemModule` 6, `reexport` 3, `testScope` 1, `extensionPlacement` 7, `nestingFamily` 5, `localTypePlacement` 2, `qualifierReference` 8, `signatureExpression` 4, `ownerlessReferrer` 6, `inferredReceiver` 2, `implicitMemberCase` 2, `typealiasExpansion` 2, `implicitOnly` 2, `unclassified` 0, so §9.1's fixture gate is met. SIP's, coll's and SAP's counts are §3's, with `localTypePlacement` 0. SAP's 11 `unclassified` items are the same 11 (§7), which rule 13 doesn't explain. The SIP scan ran a T1 build under load average 19 to 37, so its time isn't comparable with §1's. The runs are in `$D/s11/out/`.

**Step 11's review** widened the owner (above); the owner confirmed the widened owner, with the audit's fourth step below, on 2026-12-10, after the merge (`Docs/m7b-decisions.md`). As first built, the owner was only the `localTo` record's type, and a probe package scanned with step 11's build showed M7 crediting the enclosing type where that record has no type path: a local type in a function nested in a method (`Nested`, credited for `Deep`), in a method of a local type (`Middle`, for `Leaf`), in a stored or `lazy` property's initial value (`Initialised`, `Lazy`), and in a nested function in an extension's method (`Ext`). Those edges and their referrers were `unclassified`, and the checker passed because it had the same narrow reading. The code, the checker and the reference now take the owner rule; eight `CrossCheckTests` examples and four new pool types in `CrossCheckFactsGen` cover it (`Docs/pbt-results.md`). Three probe packages (`m7b-done/s11/rev-fix/probes/`) give, with step 11's build (before) and the review's (after):

| Probe | Items | `unclassified` before → after | `localTypePlacement` before → after |
|---|---|---|---|
| 1: nested function, closure, direct, `private` type | 16 | 4 → 0 | 12 → 16 |
| 2: a local type's method, initial values | 14 | 12 → 0 | 0 → 12 |
| 3: extension method, a `private` type's nested function, chains, open cases | 35 | 22 → 6 | 8 → 24 |

The checker's `crosscheck --all` and `rows --all` pass on all three (35 and 36 checks). Probe 3's 6 `unclassified` items are three edges and their referrers, each left open: `Loose → Tally` (a free function's nested function, no owner), `Ctx → Maker` (rule 12's narrow reading, fixed on 2026-12-25) and `Deeper → Tally` (SwiftCodeMetrics records no `Kept`, the local type in a local type's initial value). The fixture, SIP, coll and SAP, rescanned with the same build and step 10's configurations, give cross-check blocks equal to step 11's in every field, kinds included (73, 3,120, 1,307 and 854 items); the checker passes on each (`crosscheck` 35, 35, 33 and 35 checks, `rows` 36). Scans, under load average 6 to 15: fixture 9.25 s, 0.35 GB; SAP 27.42 s, 0.62 GB; coll 47.96 s, 0.77 GB; SIP 195.49 s, 2.04 GB. The runs are in `$D/s11/rev-fix/out/`.

**The audit's fixes.** An independent audit of step 11 found that the widened owner still missed one case M7 credits: a local type in the initial value of an extension's static stored property, directly or in a function nested there (findings 1 and 5). Its `localTo` is a SwiftCodeMetrics key that no function record has, of the form `Core::Ext::static let value: Int = <initializer>` (an instance property's key has a `<context>` token, a static one's doesn't), or a function record with no type path and no parent, and the only record holding it is the extension's, so no step gave an owner. M7's `ReferenceResolver.enclosing` stops at the static property, and `TypeOwnership` credits the extension's head. The code, the checker (reading 103) and the reference now take a fourth step: when the innermost record holding L's is an extension's and the earlier steps give nothing, the owner is the type the extension names in L's target, file-scoped in the extension's file first. The checker also compares type records by value, as the product and the reference do (finding 4), and each owner step's census label now counts only when that step gave the owner (finding 3; `Docs/pbt-results.md`). Five `CrossCheckTests` examples cover the new step and step 2's "no single key, no walk" branch (finding 2); a second review made them also pin step 2's single-key guard and step 4's "not local" filter, and `CrossCheckFactsGen` gained `Core.Spark` in an extension of `Beta`. A fourth probe package (`m7b-done/s11/audit-fix/probes/pkg4`) declares local types in the static initializers of extensions of `Ext`, `Nested` (in a nested function), the `private` `Hidden` and `Outer.Inner`, of `Int`, and, from a second target, of `Core.Remote`, plus a plain type's static initializer as a control. With the review's build it gives 4 `localTypePlacement` and 28 `unclassified` items; with the audit fixes' build, 20 and 12, and the checker passes (35 and 36 checks); run against the review's scan, the fixed checker fails, as it should. The 16 items that move are the four extended types' index edges and referrers and their local types' syntax twins and referrers. The 12 left are, for each of the five static initializers, the type's index edge to its own local type and its referrer (rule 12's narrow `localTo` reading, fixed on 2026-12-25), and `Stray → Gauge` on the syntax side with its referrer: `Int` is outside the package, and M7 credits no one there either (an ownerless referrer). `Core.Remote`'s items from `App`'s extension are `extensionPlacement` and `crossModule`, before and after, though rule 13 gives that local type no owner. Probes 1 to 3, the fixture, SIP, coll and SAP, rescanned with the same build and step 10's configurations, give cross-check blocks equal to the review's (probes) and step 11's (packages) in every field, kinds included (16, 14, 35, 73, 3,120, 1,307 and 854 items); the checker passes on each (`crosscheck` 35, except coll's 33; `rows` 36). Scans, under load average 5 to 12: fixture 6.71 s, 0.35 GB; SAP 19.10 s, 0.85 GB; coll 49.41 s, 0.77 GB; SIP 206.44 s, 2.16 GB. The runs are in `$D/s11/audit-fix/out/`.

### 10. `attributeName` (2026-12-16, issue 40, erratum E10)

The 28th kind is §6.3's row 16, in group C after `signatureExpression`, so the rows that were 16 to 28 are now 17 to 29. An index-only edge is `attributeName` when the type is named in an attribute's name and nowhere at a plain site. The name's place is a new site class, mask bit 16, `siteAttributeName`, which read `sitePlain` before; the rule is `edges: v2`.

Each package was scanned with `scan --index` into a fresh store by the version before this change (main at `4f5e826`) and by this one, at the commits above, with SwiftLint, SwiftProjectLint, swift-infer and periphery off. Items were matched on every field but the kind and the mask:

| | Fixture | SIP | coll | SAP |
|---|---|---|---|---|
| Items (same items in both versions) | 79 | 3,120 | 1,307 | 854 |
| Items whose kind changed, all `unclassified` → `attributeName` | 6 | 0 | 0 | 11 |
| `unclassified` | 0 | 0 | 0 | **0** (was 11) |
| `typeEdge` rows, and those with bit 16 | 68, 4 | 4,223, 0 | 859, 0 | 1,106, 38 |
| Agreements: pairs, values, edges, referrers, cycles | 5, 29, 38, 38, 3 | 79, 71, 1,645, 1,645, 13 | 60, 92, 290, 290, 8 | 26, 90, 589, 589, 0 |
| Checker `syntax`, `rows`, `edges`, `crosscheck` checks, all passing | 27, 36, 17, 35 | 27, 36, 17, 35 | 27, 36, 17, 33 | 27, 36, 17, 35 |

- **The fixture** gained `LineBuilder` (a result builder, used by `Receipt`), `DeskActor` (a global actor, used by `Teller`) and `Clamped` (a property wrapper, on a stored property of `Gauge` and a local variable of `Dial`). Before the change, the edges from `Receipt`, `Teller` and `Dial` and their referrers were `unclassified`. `Gauge → Clamped` agrees, so it gives no item. The recording was made again, with Swift 6.4.4 in place of 6.4.2.
- **SAP's 11** are the 5 edges of §7, their 5 referrers and the 5-type cycle in `generate-manual`. 28 more items there, `crossModule` before and after, only have the new site in their mask.
- **A carried index.** On a T1 snapshot of the fixture from the version before, a plain `scan` stops: "holds index results from … that this scan can't keep (`index` was collected under another `edges:` rule); run scan --index to collect them again, or --drop-index to replace them". After one `scan --index`, plain scans carry on. `report` still reads the old snapshot, with its 6 items `unclassified`, as its stored masks say.
- **A probe package** of 31 uses of attributes (on types, functions, properties, accessors, parameters, closures, function types, subscripts, initialisers and protocol requirements, generic and qualified names, inside `#if`) had 46 `unclassified` items before and none after, all 46 `attributeName`.
- **The review** scanned four more packages, one with macros, and found no item wrongly named `attributeName`. The only attribute uses still `unclassified` are the module selectors under Known limits.

## Times and memory

| | SIP | coll | SAP |
|---|---|---|---|
| First `scan --index` (under load) | 201.58 s, 2.18 GB | 36.91 s, 1.67 GB | 24.23 s, 1.36 GB |
| `swiftstats` collector in that scan | 6,351 ms | 3,843 ms | 734 ms |
| `index` collector in that scan | 5,599 ms | 1,099 ms | 342 ms |
| T0 `--no-store`, M7b, median of 3 | 14.64 s, 1,013.6 MB | **6.56 s**, 461.8 MB | — |
| T0 `--no-store`, M7, median of 3 | 14.13 s, 830.9 MB | 6.57 s, 414.3 MB | — |
| T0 scan into the store (step 5) | 17.31 and 16.08 s | — | — |
| `scan --drop-index` (step 0) | 19.34 s | — | — |
| Checker `syntax`, `rows`, `edges`, `crosscheck` | 9.74, 1.55, 17.37, 1.33 s | 6.93, 0.77, 4.30, 0.61 s | 1.9, 0.3, 1.4, 0.3 s |

## Known limits

- **E5, local types' members**, is settled: the owner chose a 27th kind, `localTypePlacement` (2026-12-10), and step 11 built it (§9). A local type's owner is the type M7 credits (§9): a method's type, another local type whose method declares it, a stored property's type for an initial value (that type's own owner when it is local, and outside every function and type the outermost local type, design erratum E16), the type of the method a nested function sits in, or the extended type for an extension's static stored property's initial value (the audit's fixes). Readings that stay open: a local type whose records aren't known, or whose code is a free function, explains nothing; an extension of another target's type gives no owner, though M7 credits that type (in probe 4, rule 11 and `crossModule` class those items anyway), and neither does an extension spelled through a typealias or a module qualifier, since the extension record's name finds no type of L's target; an extension of a type outside the package gives none, as in M7; and rule 12 read only the `localTo` record until 2026-12-25, and so missed an edge from a type to a local type declared in its stored property's initial value (it reads the local type's owner too now, and gives `nestingFamily`), whose `localTo` is a SwiftCodeMetrics key that no function record has: the `<context>` form for an instance property (a probe's `Ctx → Maker`) and `Module::Type::static let name: T = <initializer>` for a static one (probe 4's five such edges, four of them in extensions). No real package here has a production local type with a syntax edge: SIP's 6 production local types have none, coll's one edge from a local type is in a test target, and SAP has no production local type.
- **A custom attribute's name** is settled: the owner chose a 28th kind, `attributeName` (2026-12-16, issue 40), and §10 gives what it changed. This entry used to say that a package using its own property wrappers in production would show `unclassified` items. That was true only of a wrapper on a local variable or a parameter: an attribute on a stored property is an edge on both sides, so it agrees. One thing stays open. The mask doesn't say what carries the attribute, so one on a stored property that SwiftCodeMetrics misses reads `attributeName` too; it misses names that start with a lower-case letter or a backtick. And a name with a module selector (`@Core::Desk`), in an attribute or anywhere else, wasn't found in SwiftStats' parse; it is since 2026-12-24, and reads as `@Core.Desk` does.
- **A type named at home where SwiftCodeMetrics doesn't read it, and plainly in an extension in another target** (2026-12-26, issue 174) is settled on 2026-12-28. With

  ```swift
  struct Lamp {}
  struct Shelf { func take(_ kind: Any.Type = Lamp.self) {} }  // in Core, beside Lamp
  extension Shelf { func light(_ lamp: Lamp) {} }              // in Ext
  ```

  the index-only edge `Shelf → Lamp` and its referrer are `extensionPlacement`. Before, they were `unclassified`: M7 keeps one row for the two mentions, and its mask is the OR of both, so it didn't say which mention was where. A plain mention abroad now has its own bit (`siteForeignPlain`, `edges: v5`, design erratum E17). The same goes when the mention at home is a qualifier, an attribute's name, an inferred member, an enum case, an implicit reference or an extension's head in the generic argument form, `extension Box<Lamp>`; `CrossCheckMixedPlacementTests` holds the seven, and scans of small packages give the same. A plain mention at home that SwiftCodeMetrics has no edge for stays `unclassified`, whatever is abroad. A snapshot collected before needs `scan --index` again.
- **A local type inside a type that shares its name with another** (2026-12-28, erratum E17). A dependency of a local type on a type around it, at any depth, is `nestingFamily`. The steps outwards stop at a type whose key several syntax types share, because nothing says which of them is meant. So with an `Outer` in the initial value of a property of `Host` and another `Outer` in a property of `Side`, a type in a method of the first that names `Host` gives an `unclassified` edge.
- **A type that a local type names in a method and also in a form without a plain mention** (2026-12-28, erratum E17). `struct F { func go() { struct Pad { let a: Mode = .on; func q(_ e: Kind) {} } } }`, where `Mode` is an alias of `Kind`: the owner's edge `F → Kind` is `implicitMemberCase`, as if `F` had used the case itself. The index has `Pad`'s own edge because of the method, and nothing in the mask says whose the case is. The same goes for a type `Pad` names only as a qualifier, or in an enum case's default value, beside such a method.
- **Two types starting on one line.** The stored file and line can name several type records, and the cross-check takes the one named as the type's path, and local exactly when the type is (erratum E11, 2026-12-16). A type nested in an extension that spells its type another way (`extension Core.One`, `extension Box<Int>`, a typealias) has no record of that name, so the leftmost one of its last name component is taken, which can be another type's. Two local types of one path on one line both take the leftmost. Either way a local type declared in one of the two can have no owner, and its items stay `unclassified`.
- **One type spelled with and without backticks.** A syntax type is stored in its primary record's spelling (erratum E12, 2026-12-18), and M7 names a type by the record it finds in the build. When the branches of an `#if` declare ``struct `Flip` `` and `struct Flip`, or an extension leaves out the backticks of its type's declaration, the two can differ. The items then read `noSyntaxValue` on the index side and `buildConfiguration` or `noIndexValue` on the syntax side. Two cases can stay `unclassified`, so such a package may not reach 0: a local type in a method of such an extension, which has no owner, as under an extension with a module qualifier; and two types that both compile but that SwiftCodeMetrics merges, such as `` struct `Slot` `` and `struct Slot` in sibling scopes of one function, or a plain `Écho` beside an escaped one whose letters are spelled in the other canonical form. With plain names the second case's items are `identityShared`. Until 2026-12-24 M7 also read `Loose.Pin`, from `extension Loose`, as not nested in ``struct `Loose` ``, and counted edges and a cycle between them; it takes nesting from the index now.
- **Raw names that hold a dot** (2026-12-18, erratum E12). SwiftCodeMetrics splits the name of another module's type at each dot, one between backticks too. A type nested in `` extension `v1.0` `` is stored under its own name, but a reference to it from another type isn't resolved, so the index's edge and its referrer are `unclassified`.
- **Two local types of one name in two stored properties' initial values** (2026-12-18) is settled on 2026-12-25, for enum cases' default values and attributes too. With

  ```swift
  struct Alpha {}
  enum FarOne { static let value: Int = { struct Distant { let here = 1 }; return 1 }() }
  enum FarTwo { static let value: Int = { struct Distant { let alpha: Alpha }; return 1 }() }
  ```

  both `Distant` are stored, the second with its edge to `Alpha`. Before, SwiftCodeMetrics' second `Distant` joined no record, its edge wasn't stored, and the index's edge and referrer `FarTwo → Alpha` were `unclassified`. The join now looks for the initial value, default value or attributes a type's `localTo` names, and takes the records inside. `coupling-check.py syntax` failed on such a package; it now pairs the types and records of one name in source order when there are as many of each. Three things stay open. Two types of one name in two default values of one enum case are one type, since their `localTo` is the same: SwiftCodeMetrics' key names the case and not the value, as a function's names the function and not the default value, and it gives the two one set of values, so SwiftStats can't split them. The cross-check says `identityShared` of them. And where SwiftStats and SwiftCodeMetrics write the place in two ways that differ in more than spacing, as after a `where` clause ending in a comma, the records in no function are taken, as before, so a second type of the name can still be lost, with the same warnings. And when one initial value holds two types of a name and another place holds a third, there are three records for two types, so `coupling-check.py syntax` can't pair them and fails, although the scan is right: with `let one: Int = { struct Kept { let k: Beta }; return 1 }()` and `let two: [Int] = [{ struct Kept { let k: Alpha }; return 1 }(), { struct Kept { let k: Alpha }; return 1 }()]`, SwiftStats stores both `Kept` types, each with its edge. That failure is the checker's, not the product's.
- **A module's name in two canonically equal spellings** (2026-12-18). A type's name and a container's description are written in one spelling whatever the facts' order (erratum E14); a module's name in the module families isn't. Given two module edges from `Core` to one target, its name in NFC in one and in NFD in the other, the cross-check lists one `modulePairs` item; given two edges inside a test target whose types spell it both ways, one `testModules` item. Each has the spelling of the fact read first, so the same facts in another order give other text. No item, kind or count depends on it, and a pair spelled one way on each side agrees. The facts were built by hand: no real scan is known to give them, because the names come from one manifest.
- **A type in an extension that spells its file's private type another way** (2026-12-18). With this in one file, and the same with `OtherB` in a second,

  ```swift
  struct OtherA {}
  private struct Same {}
  extension Core.Same { struct Deep { var other: OtherA? } }
  ```

  each `Deep` is stored without its file, though its type is private. SwiftStats and SwiftCodeMetrics both decide whether an extension's type is file-scoped by the text the extension is written with, and only `extension Same` is the private type's. For the path SwiftCodeMetrics does find the type. So the syntax side has one `Same.Deep` for the two, with `ceTotal` 2, one from each file, and M7 has two `Core.Same.Deep` with two USRs and no file. A private typealias (`extension Alias`) and generic arguments (`extension Same<Int>`) do the same, and M7 then names the types `Alias.Deep` and `Same<Int>.Deep`. In those three forms the cross-check's items for `Deep` are `noSyntaxValue` and `noIndexValue`, and none is `unclassified`. When the extension leaves out the backticks of ``private struct `Same` ``, both sides write `Same.Deep` with no file, and the cross-check agrees. The identity of such a type is what is affected, with its values and edges, which can be two types' together. No warning names the type, and `coupling-check.py` passes, since it reads the types alike. The functions in such a type are recorded without the file too, and as `internal` where Swift makes them `fileprivate`. Since 2026-12-24 M7 does nest `Deep` in `Same`, as the index does, so it counts no edge or cycle between the two. What reads nesting from the types' paths alone, hidden coupling and dead code, still doesn't see through a module name, a typealias or generic arguments. Only when both types have a function of one signature does the scan warn, that a key is shared, and it adds each file to its key.
- **One `typeEdge` row for two containers spelled in two canonically equal ways** (2026-12-18; its spelling settled on 2026-12-24). A dependency declares two types named `Écho`, one in NFC and one in NFD, and a target extends both:

  ```swift
  extension Écho: Marked { typealias Other = Alpha }  // in one file, in NFC
  extension Écho: Marked { typealias Other = Alpha }  // in another, in NFD
  ```

  No type of the package owns either extension, so each is a container, and M7 takes their descriptions (`type:Core|Écho|`) as one text. `Alpha` gets one row and counts one referrer for the two, with both masks and the first place. The row is spelled as the first of the two in code point order, and so is the one extension group the syntax side has for them, so swapping the two files' contents changes neither. Until 2026-12-24 both took the spelling of the file read first. The names in a function's `testReferrers` still depend on that order. The cross-check's referrer takes the row's spelling. `coupling-check.py edges` merges the two as M7 does and checks that spelling. `index-check.py usr` counts the two as one as well, since 2026-12-19.
- **Two Objective-C types given one name by `@objc(Name)`** (2026-12-19; narrowed on 2026-12-22, issue 71). A target declares both in one file:

  ```swift
  @objc(Twin) class First: NSObject { var held: Alpha? }
  @objc(Twin) class Second: NSObject { var held: Alpha? }
  ```

  The compiler gives both the USR `c:@M@Core@objc(cs)Twin`, byte for byte, so the index has one symbol for the two and M7 has one type. No warning says so. It has one `typeIndex` row, with the first definition's identity, by file and place, and the two classes' referrers and edges together. Members of one Objective-C name share a USR too, and each such record is a `disagreement` (`sharedUSR`). The second class's type record has no type on it, but what is nested in the second class is nested in the one type, as in the index (since 2026-12-24), and a method in the second class's body has no owning type in hidden coupling. Because the Swift names differ, `Second`'s edges are counted as `First`'s and those items of the cross-check are `unclassified`. Two such classes in two files don't link (`duplicate symbol '_OBJC_CLASS_$_Twin'`), so the scan warns that its index build failed and has no index results; two protocols or enums in two files do build, and are one type.

  Two Objective-C types whose names differ in canonical form alone (`Écho` in NFC and in NFD) were one type in the same way until 2026-12-22. They are two now: M7 tells USRs apart by their bytes. outskirts keeps USRs as Swift's `String`, so what it lists as unused in such a package can still differ from one run to the next, and dead code follows what it lists.
- **Index results stored before 2026-12-22** (issue 77) hold two structs, or other types with Swift USRs, whose names differ in canonical form alone as they were read then: edges between one and a type nested in the other are `nested`, a cycle they make is missing, and a function that names both has one family type reference, so `report` can list it in hidden coupling with a method of the other. Results stored before issue 71 was fixed, on the same day, also hold two such Objective-C types as one. A plain `scan` carried such results on until 2026-12-23; since then the recorded rules' texts differ, so it stops and asks for `scan --index`, which reads them again.
- **A private and a visible type in one file whose names differ in canonical form alone** (2026-12-22, issue 77). SwiftCodeMetrics compares names with `String`'s `==`, so within that file it takes one of the two for the other:

  ```swift
  private struct Écho { func one() -> Int { 10 } }                       // in NFC
  struct Écho { var parts: [Part] = []; struct Part {}; func two() {} }  // in NFD
  ```

  Each type has its own syntax values, but the one declared first counts both types' methods in that file (`nom` 2 and 0 here, where two plainly different names give 1 and 1), and the same goes for two nested types of one name, one in each. When the private type comes first and nests no type of that name, as here, a type nested in the visible one is also taken for the private one's: the visible type then has an edge to it, which counts in `ceTotal` and is `unclassified` in the cross-check. The index's values and the law checks tell the two apart. `coupling-check.py` takes these values from the same library, so it doesn't fail.
- **Files left out by `excluded:`** (2026-12-18) are fixed on 2026-12-26 (issue 54): the index side's module edges and system modules now come from the scanned files' units alone, as its types and references did. Before, the syntax side never read those files, but the build compiles and indexes them, so what they import was on the index side alone. With `excluded: ["Sources/Ext/**"]` and `import Core` in `Ext`, the pair `Ext → Core` was `unclassified`, and so were the values it feeds: `Core`'s `caDirect` and instability, and `Ext`'s `ceAll`, `cePackage` and instability. That package now has no item. An index stored before needs one new `scan --index` (rule `edges: v4`).
- **Index fan-out and call targets** are not compared (D3, option c): the seven fan-out kinds are listed in `notProducedInM7b`. Abstractness and distance from SwiftCodeMetrics are not stored (D8).
- **The reason when only SwiftStats' options differ.** When `swiftstats` doesn't compare because an option differs (a missing platform table, a different `generated:` pattern), the collectors SwiftStats maps still gave "SwiftStats' build differs, …" (step 8). The text predated M7b, so it was left as a follow-up, not part of this tree. Fixed on 2026-12-15 (PRD v0.2.24): they now read "SwiftStats' own results don't compare" in that case.
- **Times under load.** Step 1 ran while other sessions loaded the machine (load average 15 to 18); only step 6's alternating runs compare builds.
