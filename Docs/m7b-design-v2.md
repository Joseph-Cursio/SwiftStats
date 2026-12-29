# M7b design, v2: T0 coupling through SwiftCodeMetrics, stored and diffed, and the cross-check against M7's index

> **Kept as written during the M7b build** (PR 34, merged 2026-12-10), errata E1–E9 included, errata E10 (2026-12-16, issue 40), E11 (2026-12-16), E12 (2026-12-18, §3.6), E13 (2026-12-18, §6.2.2), E14 (2026-12-18, §6.2), E15 (2026-12-23, §6.3), E16 (2026-12-28, §6.3), E17 (2026-12-28, §5.2 and §6.3) and E18 (2026-12-27, §5.3) added after it, with the owner's confirmation of rule 13's owner, after the merge, added to §6.3 row 13 and erratum E5. Clarifications of its wording made after it are dated where they stand. It cites working files that were not kept in the repository: the research under `m7b-research/` (`scm-api.md`, `fit.md`, `index-side.md`, `probe-syntax.md`, `probe-index.md`, `compare.md`, `critic.md`, `decisions-needed.md` and their scripts), design v1 (`m7b-design.md`), M7's design (`m7-design-v2.md`), the step notes under `m7b-notes/` and the runs under `scratchpad/` and `m7b-done/`. §9 plans hand-written JSON under `Tests/Fixtures/Coupling/Synthetic/`, which was not made: the tests edit the fixture's analysis in code instead (`Tests/SwiftStatsCoreTests/Support/SyntaxCouplingHarness.swift`). Its `decisions.md` is `Docs/m7b-decisions.md`. What M7b measured is in `Docs/m7b-results.md`.

Base: SwiftStats `c281da7` (PRD v0.2.20), read only, and SwiftCodeMetrics 0.3.0 (`ee99260`, the checkout under `.build/checkouts/SwiftCodeMetrics`). Research is in `m7b-research/`: `scm-api.md`, `fit.md`, `index-side.md`, `probe-syntax.md`, `probe-index.md`, `compare.md` and the scripts under `compare/`. Where `critic.md` (C1–C9 and §2) differs from those reports, it wins. The user's decisions are in `m7b-research/decisions.md` (D1–D12). All 17 designer defaults in `decisions-needed.md` are adopted as critic.md corrects them, except where stated at the point of use: default 16's `Index`/`IndexDep` fixtures give way to a new Coupling fixture (§9.1), and default 17's single-file probe becomes a multi-file package (§10.2). v1's departure from default 15 is withdrawn (§7.4).

This v2 replaces v1 (`m7b-design.md`) whole. It answers four critiques (correctness C1–C14, contract K1–K16, testability T1–T15, output and scope O1–O12). Appendix A lists every finding with its verdict and where it is addressed.

The shape follows `m7-design-v2.md`. M7's lessons are folded in:
- placeholders bridge the steps;
- every recording is made once, early, and checked before it is frozen;
- checkers are written from this design's words, by another agent, before the real run of their rule is accepted;
- no bytecode lands in `Scripts/`;
- Markdown reads only stored facts.

Facts settled by probes (`scratchpad/m7b-design-work/` and the SwiftCodeMetrics checkout, read only):
- under Swift Build, the resource bundle sits at `.build/out/Products/<Config>/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json`, beside the binary (§1.4);
- `swiftstats`' build identity is `inputs:` plus a hash of `Sources/`, `Package.swift`, `Package.resolved` and `Plugins/` (`Plugins/BuildInfoPlugin/BuildInfoPlugin.swift:6-7`). It covers everything compiled in, but not a resource bundle read at run time (§4).

Paths are relative to `Sources/SwiftStatsCore/` unless they start with `Sources/`, `Tests/`, `Scripts/` or `Docs/`. `SCM/` means `.build/checkouts/SwiftCodeMetrics/Sources/SwiftCodeMetrics/`. Abbreviations:
- **packages:** SIP = SwiftInferProperties, coll = swift-collections, SAP = swift-argument-parser;
- **tools and sides:** SCM = SwiftCodeMetrics; "syntax side" = SCM's values on SwiftStats' parse; "index side" = M7's `index` collector;
- **placeholders:** `<C99>` = a target's C99 module name, `<target>` = its target name.

**Two orders, used as the repository already uses them** (`Index/CodePointOrder.swift:3-14`, `Scan/NFC.swift:50-58`):
- **`CodePointOrder`** (Unicode scalars) wherever an order decides a result: ordinals, numbering, "the first" of anything, a tie-break; except §3.2's primary record, which follows the walk's file order.
- **`NFC.precedes`** (NFC bytes) for lists that only list: warnings, Markdown lists, JSON item lists. Where two texts are canonically equal, `CodePointOrder` breaks the tie, so no list order depends on `Set` order.

JSON is encoded with `.sortedKeys` (`Scan/ScanReportEncoder.swift:17`). Key order inside a JSON object therefore carries no meaning. Every ordered collection in this design is an array.

**Settled before this design (decisions.md), designed to as given.**
- D1: SIP (`79908525`) and coll 1.7.7 (`1fafba02`) gate. SAP 1.8.2 (`6a52f32`) is an extra, non-gating run, for plugin targets and the cross-module index cycle.
- D2: function, type and module values are all stored and diffed:
  - v7 `function` columns, in diff's per-function metrics;
  - a per-type table and a per-type block in `diff` (diff schema 4 → 5);
  - module values as module-scope roll-ups, plus an import-edge table.
- D3: an index `typeEdge` table (from, to, and a mask of reference kinds and implicitness). No per-record call targets. Fan-out, parameter counts, statics, singletons, WMC and LCOM4 have "no index counterpart".
- D4: the cross-check covers module pairs, module Ce/Ca/I, cycle membership, type edges, and `ce` and `caWithinModule` as referrer sets.
- D5: the carry refusal is accepted. Existing T1 snapshots refuse to carry onto a same-commit rescan, because the index rule changed: rerun `scan --index`, or `--drop-index`.
- D6: every difference item gets a kind from one fixed, ordered list: compare.md's 22, plus `pluginTarget` and cross-module cycles. M7b is done when 0 items are `unclassified`. Markdown shows counts per kind, with a few examples; the JSON lists every item.
- D7: `#if` is not evaluated. SCM's union of clauses stands, and inactive-code differences are kind `buildConfiguration`.
- D8: abstractness and distance are deferred. PRD §7.6 is amended: SCM 0.3.0 doesn't compute them, and its spec calls them "experimental at most".
- D9: no new signal and no `top` sort. The values appear in report, diff and trend only.
- D10: no backfill work. Older snapshots read "predates M7b".
- D11: a restrained Markdown "Coupling (T0)" section, with a module table, the syntax cycles, the top N types by ce and by WMC, and the types with LCOM4 > 1. The cross-check goes under "Build and index", as counts per kind with examples. There is no per-function table.
- D12: the values belong to the `swiftstats` collector, like complexity. `MetricsInfo` gains `couplingDefinition`, `platformTable` and `swiftSyntax`.

**Choices this design makes** (each is argued where it is used):
1. **One walk.** `SCM.analyzeFile` replaces `SCM.functionMetrics`. Complexity and coupling come from the same module-pass records, joined to SwiftStats' records once, by position (§1.6, §3.1).
2. **C99 names in, target names out.** SCM is given C99 names, so its import matching works. Every name it returns that is a package module is mapped back to a target name by one `ModuleNames` value (§1.2).
3. **`PlatformTable.bundled` is never touched.** Its generated bundle accessor calls `fatalError` when the bundle is missing (C9). SwiftStats finds and decodes `PlatformTable.json` itself, passes the table explicitly, and records `platform table: missing` with a warning when it can't (§1.4).
4. **SCM-facing code never spells the four clashing names** (§1.5), and uses no module selectors.
5. **The scan JSON block is `syntaxCoupling`.** Report JSON already uses `coupling` for hidden coupling's payload, and Markdown uses it for M7's index coupling.
6. **Index references are classed when they are counted.** Each `typeEdge` row carries an OR-ed mask of reference classes, site classes and placement bits. That makes the cross-check a pure function of stored facts, so a carried index classifies exactly as a fresh one (§5).
7. **`typeEdge` rows are keyed by USR, as M7 counts.** They also hold referrer-only rows (ancestor/descendant pairs and ownerless containers), so `typeIndex`'s counts and cycles are re-derivable from the rows, and the `caWithinModule` referrer sets can be listed (§5.1).
8. **The index also stores each target's system-module dependencies** (`indexSystemModule`), so a syntax-only import of a system module is classed from stored facts, not guessed from `#if` conditions (§5.4, §6.3 rules 1 and 8).
9. **The cross-check lives only in the scan JSON** (the stored report blob). It has no tables and no roll-ups: it is a diagnostic over two collectors, and its counts move with either rule (§6.8).
10. **The platform table is a `swiftstats` option** (`coupling platform table: 27.2`). It is the only coupling input the build identity doesn't cover (§4).
11. **Every stored value round-trips.** No coupling field is JSON-only. Module values live only in the roll-ups. Facts that duplicate `TypeRecord` (conformances, superclass) are not repeated (§2.6, §7.2).
12. **SCM's own keys decide syntax identities.** Same-key declarations SCM merges are variants of one syntax type, and extension groups are keyed by SCM's resolved path. There is no `occurrence` (§3).

---

## 1. The scan change

### 1.1 Where it runs (`Scan/PackageScanner.swift` `measure`)

`measure` keeps its order:
1. `parseFiles`;
2. `collect`;
3. `KeyCollisions.resolve`;
4. the SwiftLint setting;
5. `parsed`.

`ComplexityScorer.score(…)` (step 6 today) is replaced by:

```
let syntax = SyntaxWalk.run(targets: targets, parsedByTarget: parsedByTarget, names: moduleNames,
                            options: options(ignoresCases), table: platformTable)                 // §1.3
let (records, joinWarnings) = SyntaxRecordJoin.join(resolved, syntax: syntax, files: parsed)      // §3.1
let (coupling, couplingWarnings) = SyntaxCouplingBuilder.build(syntax, records: records, types: collected.types,
                            fileScopedTypes: collected.fileScopedTypes, parsed: parsed, names: moduleNames)  // §2, §3
```

The rest of `measure` is unchanged (sitrep, `TestInventory`). `ScanMeasurements` gains `syntaxCoupling: SyntaxCouplingReport`. `metrics` becomes `ComplexityScorer.metricsInfo(ignoresCaseStatements:platformTable:)` (§4). The warnings append `joinWarnings + couplingWarnings` where `scoreWarnings` stood, so existing warnings keep their order.

The changed signatures:
- `measure(_:root:configuration:moduleNames:platformTable:)`. Its only caller is `measured(…)` (`Scan/PackageScanner+Effects.swift:59`), which threads the two new values from `PackageScanner+Run.swift:99`, where `package` (the `DescribedPackage`) is in hand.
- `platformTable` is a `PlatformTableSource` stored on `PackageScanner` (§1.4).

SwiftStats' own parse is reused: `SourceFileInput(path: file.path, tree: file.tree)`, as `ComplexityScorer` builds it today. Nothing is parsed twice.

### 1.2 Module names (`Coupling/ModuleNames.swift`)

`ModuleNames(targets: package.targets)` holds `c99 → target` and `target → c99`, built from `DescribedTarget.name` and `.c99name`. `c99name` is decoded from describe, else computed by `C99Identifier.moduleName(of:)`. SwiftPM rejects two targets with one C99 name, so the map is a bijection. A clash, should one appear, makes the scan warn (`targets <a> and <b> share the C99 name <c99>; coupling uses <a>`) and keep the first target in `CodePointOrder`. Said on 2026-12-28, as built: when more than two share a name, each later one has a warning of its own that names the first, and the warnings are in the order of their whole messages, by `NFC.precedes`, with `CodePointOrder` breaking ties.

- **In:** `analyzeFile(_:module:)` and `analyzeModule(name:isTest:files:)` get `<C99>`. The probe's 3 key differences on SIP came from mixing the two forms (C3). Imports name C99 modules (`import generate_manual`), and `PackagePass` matches import names against the scanned module names (`SCM/Coupling/Package/PackagePass.swift:13-24`). So target names would lose every edge to a dashed target.
- **Out:** these values pass through `names.target(of:)` when the name is a package C99 name, and keep it when it isn't (`Foundation`, `ArgumentParser` seen from SIP):
  - `TypeKey.module`, `MemberKey.module`, `ModuleAnalysis.module`, `ModuleCoupling.module`;
  - `ImportFact.module` (the import-edge source, §2.5).

  (`ExtensionFact` carries no module; its module is the `ModuleAnalysis`'s.)

  This matches M7's module edges: a target name for `package` edges, the C99 name for `dependency` edges (`Model/IndexModuleEdge.swift:14-26`). Nothing stored or compared carries a C99 name of a package target. A test asserts the stored pair `CouplingCore → coupling-base` (target name out) and SCM's own `ImportFact.module == "coupling_base"` (C99 in) on the fixture.

### 1.3 Order, parallelism and determinism (`Coupling/SyntaxWalk.swift`)

SCM's output depends on input order (scm-api §4): a merged type's kind and inheritance come from its first declaration (`SCM/Coupling/Module/SymbolTable.swift:140-151`). The canonical order is the one SwiftStats already has:
- targets sorted by name in `CodePointOrder`;
- each target's files sorted by `NFC.precedes`, as `TargetResolver.resolve` returns them (`Discovery/TargetResolver.swift:15-38`). Two paths that are canonically equal can't both exist in one target's file list on APFS, so this order decides nothing a tie could change.

The walk is per target, in that order:
1. **File pass, in parallel.** `DispatchQueue.concurrentPerform(iterations: files.count)` calls `SwiftCodeMetrics.analyzeFile(input, module: <C99>, options: options)`. Each result goes into a preallocated array at the file's index, guarded by one `NSLock` around the store only, never around the analysis. The result order is the canonical order whatever the scheduling. scm-api §5 found `analyzeFile` safe in parallel, and the trees are immutable `Sendable` values. **Seam:** `SyntaxWalk.run(…, fileConcurrency: .parallel | .serial)`, default `.parallel`; tests compare the two.
2. **Module pass.** `SwiftCodeMetrics.analyzeModule(name: <C99>, isTest: target.isTest, files: fileAnalyses, options: options, platformTable: table)`. It runs one module at a time, because the module pass dominates memory (§1.7).
3. **Per-file record counts.** `ModulePass` emits function records file by file in input order (`SCM/Coupling/Module/ModulePass.swift:22-46`). The walk records `fileAnalyses[i].functions.count` per file, so the module pass's records can be given their files by counting (K2). A check in the walk asserts that the counts sum to `analysis.functions.count` and that each module-pass record's `lines` equal its file-pass record's; a failure is a scan warning (`SwiftCodeMetrics' module pass reordered the records of <module>; its coupling isn't joined`) and that module's records get no coupling.
4. **Reduction.** The `ModuleAnalysis` is reduced at once to what §2 stores, called `ModuleSyntax`: the joined function values, the types, edges and cycles, the per-edge reference attribution (§2.4), the unresolved extensions and the imports. The `FileAnalysis` array and the full `ModuleAnalysis` (calls lists, `typeReferences`, raw references) are released before the next module.
5. **Package pass**, once, after the last module: `SwiftCodeMetrics.analyzePackage(slim)`. `slim` is each `ModuleAnalysis` with `functions`, `types`, `typeEdges`, `typeCycles` and `unresolvedExtensions` emptied. `PackagePass` reads only `module`, `isTest`, `imports` and `version` (`PackagePass.swift:13-79`), so the result is identical and the peak stays per-module.

**Every target is analysed**: production, test, executable, macro and plugin, generated files included (defaults 8 and 9; generated code is scored for complexity, and signals filter at report time). Excluded files are never parsed, so their types are absent from SCM's symbol table, and references to them read as external or unresolved. That is a stated limit (PRD §7.6), as for complexity.

**Determinism.**
- Every list the scan JSON holds is sorted by stated keys (§2, §6.7).
- Sets SCM returns as `Set` (`TypeCoupling.kinds`) are encoded sorted by raw value. SwiftStats' own models store arrays.
- `FanOut.byReceiver` becomes eight named fields (§2.1), so no dictionary order reaches the JSON.
- `MetricsOptions` are the scan's: `complexity.swiftLintIgnoresCaseStatements` from `.swiftlint.yml`, everything else at SCM's defaults. That is the same value `ComplexityScorer` passes today.

### 1.4 The platform table (`Coupling/PlatformTableLocator.swift`)

`PlatformTable.bundled` reads `Bundle.module`. In a copied binary without `SwiftCodeMetrics_SwiftCodeMetrics.bundle` beside it, the generated accessor calls `fatalError("unable to find bundle named SwiftCodeMetrics_SwiftCodeMetrics")` (C9). Every `scan` would crash. SwiftStats therefore never evaluates `.bundled`. Both `analyzeModule` calls take `platformTable:` explicitly (`SCM/SwiftCodeMetrics.swift:73-124`), and no other SCM code reads `Bundle.module` (`grep` of `SCM/`: `PlatformTable.swift:16` only).

`PlatformTableSource` is an enum:
- `.located`: the default, which the CLI uses;
- `.candidates([URL])`: the same search over a given directory list (the test seam for the layout tests);
- `.file(URL)` and `.table(PlatformTable)`, for tests.

`.located` is `.candidates` over, in order, the directories the generated accessor tries:
1. `Bundle.main.resourceURL`;
2. `Bundle(for: PlatformTableLocator.Anchor.self).resourceURL`, where `Anchor` is a one-line class in SwiftStatsCore. It names the same image the SCM code is linked into, as the accessor's `BundleFinder` does;
3. `Bundle.main.bundleURL`, which is the executable's directory for a plain executable;
4. the directory holding `Bundle(for: Anchor.self).bundleURL`. Under `swift test`, SwiftStatsCore is linked into `SwiftStatsCoreTests.xctest`, whose parent is the products folder where SCM's bundle sits (`.build/out/Products/Debug/` holds both).

In each directory it reads `SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json` (the Swift Build layout), then `SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json` (the native build system's flat layout). It decodes with `JSONDecoder` into SCM's public `PlatformTable` (`Codable`), and the first that decodes wins.

When none does, the table is `PlatformTable(sdkVersion: "missing", types: [], protocols: [], freeFunctions: [], xcTest: [], xcTestFreeFunctions: [])`, exactly SCM's own fallback (`PlatformTable.swift:19-27`), and the scan warns:

> `SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in <dir1>, …, <dir4>): platform types count as external, and coupling records "platform table: missing", so it doesn't compare with a scan that found the table. Copy SwiftCodeMetrics_SwiftCodeMetrics.bundle from the build's products folder beside the binary.`

The warning has no file (corrected 2026-12-28: this said `""`). A table file that was there but didn't decode is named too, so the message tells it from one that wasn't there: after the directories, inside the parentheses, comes `; couldn't decode <file1>, …`, the files in the order they were tried (added 2026-12-28, as built). The located table's `sdkVersion` (27.2 for 0.3.0) becomes `MetricsInfo.platformTable` and a `swiftstats` option (§4).

Unit tests that assert platform-name counts pass `.file(<Tests/Fixtures/Coupling/PlatformTable.json>)`, a small committed table with `sdkVersion: "fixture"` listing only the names the fixture uses. A future SCM table then can't move their numbers. Step 1 records which candidate `.located` used under `swift test` (SCM's own tests find the bundle there too). A test asserts that `.located` found a table whose `sdkVersion` isn't `missing`, so a layout change fails loudly instead of quietly adding the warning to every test scan. If no candidate works on one of the two build systems, step 1 adds that layout's path as a fifth candidate. It doesn't change the 35 test files that construct `PackageScanner`.

### 1.5 Name clashes (`Coupling/`)

Four public SCM types share a module-scope name with a SwiftStatsCore type (K9):

`DeclarationFacts`, `FunctionKind`, `FunctionRecord`, `TypeKind`

Other shared names are nested on one side and don't clash: `Metric` (`SCM/Model/Increment.swift:12`, `Store/RollupMetrics.swift:15`), `ModuleDependency` (`Index/IndexUnitFact.swift:32`), `Provenance` (`Model/LawCheck.swift:19`), `Resolution` (`Laws/LawTypeResolver.swift:53`, `Effects/StrictBodyInference.swift:32`).

In a file that imports SwiftCodeMetrics, an unqualified clashing name means SwiftStatsCore's own type. `SwiftCodeMetrics.TypeKind` doesn't work either: `SwiftCodeMetrics` resolves to SCM's `enum SwiftCodeMetrics` namespace, not the module. Module selectors (`SwiftCodeMetrics::TypeKind`) compile on Swift 6.4.2, but M7b doesn't use them: the CI runner's toolchain may lag, SwiftLint 0.65.1 and SwiftStats' own swift-syntax 603 parse must read the files, and the rule is simple without them.

The rule for code that imports SwiftCodeMetrics (only files under `Coupling/` and `Complexity/ComplexityScorer.swift`):
- Never write one of the four names.
- Reach those values through properties and type inference: `analysis.types` and `type.kind.rawValue`.
- Map each one into a SwiftStatsCore model in the same file, by its `rawValue` string (`"extension_group"`, `"class"` and so on).

A wrong list is a compile error, never a silent misreading: a missed clash makes an unqualified name ambiguous or resolve to the wrong type, which fails the build of the file that writes it. Step 1 confirms the list with a compile probe in scratch (a file importing both modules that writes each of the eight shared names unqualified: the four must fail, the four nested ones must compile), and records the result in its report. If the compiler reports another ambiguity, the name joins the list.

Each mapping `switch`es over the raw value with a `default` that records a warning (`unknown SwiftCodeMetrics <type kind|edge kind|…> "<raw>"`). A new SCM case therefore shows up instead of trapping. The tests that pin every raw value a mapper knows land with that mapper (steps 3 and 4), through `CaseIterable` where SCM provides it (`ReceiverKind`) and a literal list otherwise. Mappers take raw strings, so the unknown-value warnings are tested by driving a mapper with a string no SCM case has (T13).

### 1.6 What happens to `ComplexityScorer`

- It keeps `metricsInfo(…)`, which gains its new fields (§4), and `complexity(of: ComplexityScores)`.
- Its position join, with the BOM shift, the `accessorParents` exemption and the two warning texts, moves verbatim into `Coupling/SyntaxRecordJoin.swift`, generalised to carry coupling as well (§3.1).
- `score(…)` is deleted, along with its call to `functionMetrics`.

The complexity scores are unchanged. scm-api §5 found `analyzeFile`'s records equal to `functionMetrics(of: SourceFileInput)`'s on every file of five packages: the same collector with `includesTopLevelCode: true` (`SCM/SwiftCodeMetrics.swift:48-58, 90-100`). The module pass changes only coupling fields. A test runs both entry points over the AllKinds and Coupling fixtures and expects equal `ComplexityScores` for every record. The AllKinds golden is unchanged by steps 2a and 2b (§9.3).

### 1.7 Time and memory

Measured by the probes on this M3 (scm-api §5, probe-syntax §6):
- SCM module passes take about 0.7–1.1 s on SIP and 0.5 s on coll.
- `analyzePackage` takes about 1 ms.
- The file pass costs about what `functionMetrics` costs today, plus the raw-reference capture.

coll's T0 scan today is 14.3 s against PRD §12's 30 s. M7b adds roughly a second there, with the parallel file pass recovering part of it.

Memory was not measured with the passes inside SwiftStats (critic §2.5). The probe's peaks held every tree and every full result at once: SIP 433–520 MB, coll 195–229 MB. SwiftStats already holds every tree. The per-module release of §1.3 keeps one module's `FileAnalysis` and `ModuleAnalysis` alive at a time. On SIP the largest is `SwiftInferCLI`, about half the records.

Peak RSS of `scan --no-history --no-store` (`/usr/bin/time -l`, "maximum resident set size") and the T0 time (`swiftstats` collector milliseconds, and `time -p`) are recorded on SIP and coll, against the `c281da7` build, three times (T6):
- **step 2b**, after the walk alone;
- **step 4**, once attribution and the `syntaxCoupling` block exist;
- **step 7**, once the cross-check exists (`scan --index`).

The design accepts up to +300 MB on SIP at each. Past that, the step applies the fallback: drop parallelism across files within a module (`fileConcurrency: .serial`), so at most one file's raw references are live beside the module's results. The numbers go in each step report.

---

## 2. The values

Every value is computed for every target (default 8) and stored as SCM returns it, apart from the mappings stated here: names (§1.2) and subscript placement (§2.2). A value SCM didn't compute is null. Null never means 0.

### 2.1 Per function (`Model/FunctionCoupling.swift`; `FunctionRecord.coupling`, JSON key `coupling`)

The source is the module pass's `FunctionRecord` joined to the SwiftStats record (§3.1). The fan-out meanings are SCM's Spec §8.1 (`SCM/Model/Coupling/FanOut.swift:10-12`, `SCM/Coupling/Module/FunctionResolver+Calls.swift:24-35`, Spec.md:1458-1461):

| Column / JSON | SCM source | Meaning | Null when |
|---|---|---|---|
| `couplingStatus` / `status` | `couplingStatus` | `computed`; `throughAccessors` (a subscript whose parameters SCM puts on an accessor, §2.2); `notApplicable` (SCM `not_applicable_kind`: kept as a defensive value only, since only property initialisers carry it and they join no record) | no SCM record joined (the existing "no complexity score" warning names it), or the row predates M7b |
| `fanOut` / `fanOut.headline` | `fanOut.fanOut` | distinct call keys, **excluding** implicit-member (`.member(…)`) and chained (`a.b().c()`) calls | status ≠ `computed` |
| `fanOutImplicitMember` / `fanOut.implicitMember` | `fanOut.fanOutImplicitMember` | distinct implicit-member call keys, counted apart from the headline | as above |
| `fanOutChained` / `fanOut.chained` | `fanOut.fanOutChained` | distinct chained call keys, counted apart from the headline; they "name no new collaborator" | as above |
| `distinctBaseNames` / `fanOut.distinctBaseNames` | `fanOut.distinctBaseNames` | distinct callee base names among the **headline** keys | as above |
| `macroExpansions` / `fanOut.macroExpansions` | `fanOut.macroExpansionCount` | freestanding macro expansions | as above |
| `receiverSelf`, `receiverSuper`, `receiverType`, `receiverFree`, `receiverImplicit`, `receiverImplicitMember`, `receiverChain`, `receiverUnknown` / `fanOut.byReceiver.{self, super, type, free, implicit, implicitMember, chain, unknown}` | `fanOut.byReceiver[.self/.super/.type ("T")/.free/.implicit/.implicitMember (".")/.chain/.unknown ("?")]` | call keys by receiver kind, over **every** call site; a missing dictionary key is 0, because SCM omits zero counts. Σ byReceiver = `fanOut` + `fanOutImplicitMember` + `fanOutChained` | as above |
| `defaultedParameters`, `variadicParameters`, `inoutParameters`, `closureParameters`, `escapingClosureParameters` / `parameters.{defaulted, variadic, inout, closure, escapingClosure}` | `parameters.defaultedParameterCount`, `…variadic…`, `…inout…`, `…closure…`, `…escapingClosure…` | the five counts SwiftStats lacks (C2). They overlap: escaping ⊂ closure, and one parameter can be defaulted and a closure | `parameters` nil (no parameter list: accessors other than placed ones, top-level code, `deinit`) |
| `globalRefs`, `mutableGlobalRefs`, `staticRefs`, `mutableStaticRefs`, `singletonRefs` / `common.{globals, mutableGlobals, statics, mutableStatics, singletons}.count` | `commonCoupling.globalRefs` … `.singletonRefs` (each list's `count`) | distinct shared-state names the body reaches | `commonCoupling` nil |
| `commonCouplingNames` / `common.{globals, mutableGlobals, statics, mutableStatics, singletons}` | the five lists | the names, each list sorted by `NFC.precedes`, stored as JSON text | as above |

**Status mapping (K13).** After the module pass every record whose `raw` isn't nil is `computed` (`SCM/Coupling/Module/ModulePass.swift:24-38`); only property initialisers keep another status, and they join no record. So stored rows hold `computed` and `throughAccessors`. A joined record whose SCM status is `needs_module_pass` gets no coupling and the warning `SwiftCodeMetrics left <key> at needs_module_pass after the module pass`; one with any other unknown raw value gets §1.5's warning.

`parameterCount` stays SwiftStats' own column (default 4). SCM's equal count isn't stored (§2.2). A test asserts Σ byReceiver = `fanOut` + `fanOutImplicitMember` + `fanOutChained` on every computed fixture record (K1).

### 2.2 Parameter counts and subscript placement

C2 found SCM's `parameters.parameterCount` equal to SwiftStats' `parameterCount` on every SIP record (13,557) and on every coll record where both sides have a value (7,189). The remaining 59 coll records are the placement case: a subscript with explicit accessors has no SCM record, and SCM puts its parameters on the first accessor that has a body (`SCM/Discovery/AccessorOwner.swift`; Spec §8.3). A shorthand subscript is one record on both sides: SCM's `subscript_getter` kind maps to `subscript` through `swiftStatsKind`.

The mapping, in `Coupling/FunctionCouplingMapper.swift` (K5). An SCM accessor's `parentKey` is its nearest *SCM* record (`SCM/Discovery/RecordOrdering.swift:38`), so it never names the subscript. The placement therefore starts from SwiftStats' records:
- For a SwiftStats `subscript` record `S`, take the SwiftStats accessor records whose `parentKey` is `S.key` (the set `accessorParents` is built from, `Complexity/ComplexityScorer.swift:64`).
- Join each to its SCM record by §3.1's position join.
- The first of them in source order (start line, then column) whose SCM `parameters` is non-nil gives `S` its five parameter extras.
- `S`'s status is `throughAccessors`. Its `fanOut` and `common` stay null, because the accessors hold those.
- The accessor record keeps its own `fanOut` and `common`, and its parameter extras are null. SwiftStats gives accessors no `parameterCount`.

A unit test asserts `SCM parameterCount == SwiftStats parameterCount` for every record where both are present after placement, on the AllKinds and Coupling fixtures. A property walk (§9.4) checks the same over `SourceCorpus`.

### 2.3 Per type (`Model/SyntaxTypeValues.swift`; table `syntaxType`)

One row per syntax type: each SCM `TypeResult` that joined (§3), nominal or extension group, keyed by §3.6's identity.

| Column | SCM source | Meaning | Null when |
|---|---|---|---|
| `kind` | `kind.rawValue` | `class`, `enum`, `protocol`, `struct`, `actor`, `extension_group` | never |
| `isTest` | the target | test target | never |
| `file`, `line` | the primary type record's (§3.2), or for a group its first `ExtensionFact`'s, first in (file in `CodePointOrder`, offset) | where to look | never |
| `nom` | `sizes.nom` | members, `#if` variants merged (for a protocol, its requirements other than associated types). Markdown labels it "NOM", since it isn't `TypeRecord.memberCount` | never |
| `instanceMembers`, `staticMembers`, `initialisers`, `computedProperties`, `subscripts` | `sizes.*` | partition and overlaps as SCM defines them | never |
| `noa` | `sizes.noa` | own stored instance properties | never |
| `caseCount` | `sizes.caseCount` | enum cases | not an enum |
| `wmcCognitive`, `wmcDecisions`, `wmcIsDefaults` | `wmc.cognitive`, `.decisions`, `.isDefaults` | weighted methods per class, by cognitive complexity and by decision count; whether it is a protocol's defaults | never |
| `lcom4` | `cohesion.lcom4` | connected components of members over shared state | `cohesion.nullReason` set |
| `lcom4NullReason` | `cohesion.nullReason.rawValue` | `not_applicable_kind`, `no_stored_properties`, `fewer_than_two_members`, `no_state_use`, listed in that order wherever reasons are listed | `lcom4` set |
| `ceTotal`, `ceConcrete`, `ceProtocol`, `ceView`, `ceNamespace` | `coupling.*` | `ce`: distinct module types named outside the nesting family, split by the **target's** class. `ceTotal` = the sum of the four, since every edge gets a target class (`SCM/Coupling/Types/TypeEdges.swift:70-80`) | never |
| `ceFamily` | `coupling.ceFamily` | targets of the type and its nested types, collapsed to outermost types | never |
| `internalRefs` | `coupling.internalRefs` | own-family types named | never |
| `externalNameCount`, `platformNameCount` | `coupling.*` | distinct external and platform names | never |
| `caWithinModule` | `coupling.caWithinModule` | distinct module types with an edge to it | never |
| `unresolvedTypeRefs`, `ambiguousTypeRefs` | the two lists, sorted by `NFC.precedes`, stored as JSON arrays | names SCM couldn't resolve, or found several targets for | never (empty list) |
| `hasKnownAttachedMacro` | `hasKnownAttachedMacro` | a known or module-declared attached macro on the type or a member | never |
| `cycle` | §2.4 | the syntax cycle number | not in a cycle |

**Not stored** (§2.6): `conformances`, `superclass` and `possibleSuperclass` (they repeat `TypeRecord.conformances`, `Model/TypeRecord.swift:40`); the extension list (the type records hold it); `cohesion.components`, `isolatedMembers` and `excludedMembers`; `declarationTypeReferences`; `protocolFacts`; `customAttributes`; `storedProperties` facts.

### 2.4 Syntax type edges and cycles (`Model/SyntaxTypeEdge.swift`; table `syntaxTypeEdge`)

One row per SCM `TypeCoupling` whose two endpoints joined (§3), keyed by the endpoints' `syntaxType` ordinals. SCM edges are module-local (Spec §9.4).
- `kinds`: the sorted raw `EdgeKind`s (`body`, `case_payload`, `conformance`, `constraint`, `inheritance`, `refinement`, `signature`, `stored_property`, `typealias`, `wrapper`), as JSON text.
- `targetClass`, `weakOrUnowned` (`isWeakOrUnowned`).
- `references`: the number of type references credited to the edge.
- `aliasOnly`: 1 when `references > 0` and every credited reference spells through a typealias.
- `file`, `line`: the first credited reference that has a position, in (file in `CodePointOrder`, offset) order; null when none has one.

`provenance` (always `syntax`) and `resolution` (always `exact`, `TypeEdges.swift:80`) are constant in 0.3.0 and aren't stored (K14). `usr` is always nil on the syntax side and isn't stored.

**Edges with an unjoined endpoint** (C7). An SCM edge whose source or target `TypeResult` joined no type record (§3.7: types SCM sees that SwiftStats doesn't, such as types inside macro arguments) isn't stored. The scan warns once per module: `<n> SwiftCodeMetrics type edges in <module> name a type that joins no type record; they aren't stored`. The count is kept in the warning text only. §9's invariants (`ceTotal` = stored out-edges, `caWithinModule` = distinct stored in-edge sources) are stated over types none of whose edges was dropped; the fixture tests assert the dropped count is 0.

**Reference attribution** (`Coupling/TypeReferenceAttribution.swift`, in the module reduction of §1.3) supplies `references`, `aliasOnly`, `file` and `line`. These are the only facts the cross-check needs from SCM's references. The 34 MB of calls lists and `typeReferences` (scm-api §4) are not kept.

Every `TypeReference` with `bucket == .module` and a `target` is gathered. `TypeReference` has no file (`SCM/Model/Coupling/TypeReference.swift`), so the two sources are treated differently (C6, K2):
- **Function references** (`FunctionRecord.typeReferences`). The record's file is known by §1.3's per-file counting. The reference is placed by `(file, utf8Offset)` on the innermost syntax type declaration whose byte range holds it: a SwiftStats type record (nominal or extension), its range turned into tree byte offsets by §3.9's conversion. An extension resolves to the syntax type its `ExtensionFact` belongs to (the extended module type, or the group). A reference inside no type declaration (a free function) credits no edge.
- **Declaration references** (`TypeResult.declarationTypeReferences`). `TypePass.draft` concatenates the references of every declaration and every merged extension, across files (`SCM/Coupling/Types/TypePass.swift:123-143`). Each is credited to its own `TypeResult` as source, without placement. Its position is found by matching `utf8Offset` against that result's candidate ranges: the byte ranges of its joined type records (§3.9) and its `ExtensionFact.range`s, each in its own file. When exactly one candidate range holds the offset, that file and offset are the reference's position. When none or several do, it has no position: it still counts in `references` and in `aliasOnly`, but can't be an edge's `file`/`line`.

A reference counts for the edge (source syntax type → the reference's target) when that edge is stored. A reference "spells through an alias" when `spelling`'s last dotted component isn't the target's last path component and isn't `Self` (a component may itself hold dots, erratum E12 in §3.6). An edge whose `kinds` contain `typealias` is decided by the kind instead (§6.3 rule 25; rule 24 before erratum E10's renumbering and 23 before step m7b-11's).

**Cycles.** These are SCM's `typeCycles`: Tarjan SCCs of size ≥ 2 per module, over all edge kinds, with the nesting family excluded. Each is mapped to member ordinals (a member that joined no type record is left out and counted in the edge warning above). Cycles are numbered largest first, then by first member, each cycle's members compared in identity order (§3.6) in `CodePointOrder`: the rule `Index/TypeCycles.swift` uses for USR cycles, so the two numberings read alike (K8, C11). The number goes in `syntaxType.cycle`, and the JSON lists `typeCycles: [{number, members: [identity]}]`, members in identity order.

SIP has 2,049 edges including tests, and SAP 853 (fit.md §7.2, critic §2.11).

### 2.5 Per module, and import edges (`Model/SyntaxModuleValues.swift`, `SyntaxModuleEdge.swift`)

**Module values** come from `PackageAnalysis.modules` (`ModuleCoupling`), one per target, mapped to the target name. They are stored only as module-scope roll-up fields, `Rollup.coupling.module` (§8.3), so they diff and trend without new code (`Store/RollupMetrics.swift:5-7`). RollupBuilder makes one module-scope roll-up per target (`Types/RollupBuilder.swift:14-20`), so every target has them.
- `ceAll`: distinct imported modules other than itself, `Swift`, `_Concurrency` and `_StringProcessing`;
- `cePackage`: those that are scanned modules, the package's targets with Swift sources (erratum E13);
- `ceWithReexports`;
- `caDirect`: production importers;
- `caWithReexports`;
- `caTests`: test importers;
- `instability`: `cePackage / (caDirect + cePackage)`, a `Double`, null when both are 0.

**Import edges** (K11). The source is `ModuleAnalysis.imports` (`ImportFact`: module, isExported, condition, file), which the slim package pass keeps. `ModuleDependency` has no file and isn't read. Facts are deduplicated by (from, to) into table `syntaxModuleEdge`, every fact kept, self-imports and the implicit modules included (they are what SCM read):
- `facts`, `conditionalFacts` (with `condition != nil`) and `exportedFacts` (`isExported`);
- `conditions`: the distinct condition texts, sorted by `NFC.precedes`, as JSON;
- `files`: the number of distinct importing files.

`to` is the target name for a package module, else the module as imported. §6.2.1 says which pairs the cross-check compares. SIP has 4,659 facts in 105 pairs.

**Unresolved extensions** (`ModuleAnalysis.unresolvedExtensions`): `extension A.B` where `A` is a module type with no nested `B` (`SCM/Coupling/Module/SymbolTable+Settling.swift:103-108`). They are stored in table `syntaxUnresolvedExtension` (module, extended type as written, file, line), listed in the JSON and counted in the roll-up. There were 0 on every probed package.

**Not computed:** abstractness and distance (D8).

### 2.6 What is deliberately not stored

| Not stored | Why |
|---|---|
| `FanOut.calls` (call keys) and `FunctionRecord.typeReferences` | 34 MB on SIP (scm-api §4); counts and §2.4's attribution keep what any reading needs |
| SCM `parameters.parameterCount` | equal to SwiftStats' own after placement (C2); a test keeps it so |
| SCM `FunctionRecord.complexity` beyond today's fields | unchanged §7.3 contract |
| SCM's property-initialiser and macro-argument records | no SwiftStats record (SIP 54 initialisers); skipped as today, and no warning for initialisers (the existing "joins no record" warning still names macro-argument records) |
| `conformances`, `superclass`, `possibleSuperclass`, the extension list | the type records already hold them (O12) |
| `cohesion.components` and members, `protocolFacts`, `storedProperties`, `customAttributes`, `declarationTypeReferences` | explanatory detail; recomputable by rerunning the scan |
| `ModuleDependency` per declaration | the pairs come from `ImportFact`, with fact counts |
| `TypeCoupling.provenance`, `.resolution`, `.usr` | constant on the syntax side in 0.3.0 |
| edges and cycle members whose endpoint joined no type record | no identity to key them by; counted in a warning (§2.4) |

---

## 3. Joins and identities

### 3.1 Functions (`Coupling/SyntaxRecordJoin.swift`)

This is the M7-era complexity join, unchanged in its key: `"\(file)|\(line)|\(column)|\(kind)"`:
- on the SwiftStats side, the record's file, `range.start` and `kind.rawValue`;
- on the SCM side, the file given by §1.3's per-file counting (K2), `lines.startLine`, `lines.startColumn` plus 3 when it is line 1 of a file with a byte order mark (`ParsedFile.byteOrderMarkLength`), and `kind.swiftStatsKind`.

SCM records with `swiftStatsKind == nil` (property initialisers) are skipped.

One join now fills both `complexity` and `coupling`, from the module pass's records. Those equal the file pass's records plus coupling (`SCM/SwiftCodeMetrics.swift:69-71`). The warnings keep their exact texts:
- `no complexity score for <key>`, except a subscript scored through its accessors;
- `complexity of <name> at line <n> (inside a macro's arguments?) joins no record`.

A record that joins gets both blocks, so there is no separate coupling warning.

### 3.2 Nominal types (`Coupling/SyntaxTypeJoin.swift`)

The join is between SCM `TypeResult`s with kind ≠ `extension_group`, and SwiftStats `TypeRecord`s with kind ≠ `extension`, by `(target, expected path, file scope, localTo)`:
- `names.target(of: key.module)` = `record.module`;
- `key.path` = the record's **expected SCM path** (below), name by name, without backticks (erratum E12, §3.6);
- when `key.file` is set (SCM's file-scoped types), only records in that file qualify;
- names compare as `String` does, so when a file declares a private and a visible type whose names differ in canonical form alone, SCM's two types can both qualify for each record; a record goes to those spelled as it is, when there are any (2026-12-22; before, both records went to the private type and the visible one had no values). SCM's own values for the two still mix (a Known limit in `Docs/m7b-results.md`);
- `key.localTo` and the record's local-type context match by §3.4.

**Expected SCM path** (C7). SwiftStats names a type nested in an extension by the extension's rendered extended type (`Types/TypeCollector.swift:115, 178-183`), while SCM keys it by the extension's resolved group path or module type: qualifiers stripped, typealiases expanded, sugar mapped (`SCM/Coupling/Module/SymbolTable+Groups.swift:10-30`). So `extension Swift.String { struct X }`, `extension [Int] { struct Y }` and `extension CouplingCore.Ledger { struct Note }` would miss a plain name join. For a non-local record:
- If no extension record encloses it (by range, in its file), the expected path is `record.name`.
- Otherwise let `E` be the outermost enclosing extension record and `F` the `ExtensionFact` it joins (§3.3). The expected path is the path of the `TypeResult` that holds `F` (the extended module type's `key.path`, or the group's `key.path`), followed by the components of `record.name` after `E`'s rendered name.

`#if` variants and same-key declarations: SCM merges every declaration that shares a `TypeKey` into one `TypeResult` (`SCM/Coupling/Module/SymbolTable.swift:131-151`; `TypeEntry.declarations`, "one per `#if` variant"). SwiftStats keeps one record per declaration. One SCM type may therefore join several records. The **primary** record is the first in (file in the walk's order: `NFC.precedes`, with `CodePointOrder` breaking ties; start line; start column) order, the declaration SwiftCodeMetrics reads first (§1.3), and the others are its variants, with no warning.

The kinds must agree, with SwiftStats' `classType` matching SCM's `class` and so on. A mismatch warns: `SwiftCodeMetrics reads <module>.<path> as <scmKind> and SwiftStats as <kind>`. None is expected, since both read the same first declaration in the canonical order.

### 3.3 Extensions and extension groups

- SCM folds every extension of a module-declared type into that type's `TypeResult.extensions`.
- It gathers the extensions of any other type, external or declared in another package module, into one `extension_group` result per (module, **resolved** extended path) (`groupPath`, `SymbolTable+Groups.swift`; Spec §2.2). `extension Swift.String`, `extension String` and `extension Text` with `typealias Text = String` are one group.
- SwiftStats keeps one `TypeRecord` (kind `extension`) per extension declaration.

The join is by position only (K4). Each `ExtensionFact` (`file`, `range: ByteRange`) joins the SwiftStats extension record in the same file whose range, turned into tree byte offsets by §3.9, starts at `range.start`. Attributes are included on both sides, so the starts agree. Otherwise the join is the innermost record whose range contains `range.start`.

An extension group's identity is (target, `key.path` joined with `.`, `typeFile` `''`, kind class `extensionGroup`, `localTo` `''`). Its `file` and `line` are its first fact's. Because the identity is SCM's resolved key, it doesn't churn when an extension's spelling changes.

### 3.4 Local types

A local type is an SCM type with `key.localTo` set, matched to a SwiftStats `TypeRecord` with `isLocal`.

`localTo` is the `MemberKey` of the enclosing function. Key text drifts between the two sides (the `where`-comma rule is SwiftStats-only, C3), so the join doesn't compare key texts. It finds the SCM function record in the same module whose `key == localTo`, takes that record's joined SwiftStats record by §3.1's position join, and calls its key the type's **`localTo`** (a SwiftStats key). The local type then joins every SwiftStats local type record with the same module, path and file whose range lies inside that record's range.

Same-key local types in sibling scopes (`if … { struct A } else { struct A }`) share one `TypeKey`, so SCM merges them (C5, K3). They join as §3.2's variants: one primary record, the first in source order, and its variants.

If the SCM function record has no SwiftStats record, `localTo` falls back to SCM's `localTo.text` with its module part mapped to the target name, and the scan warns: `local type <path> in <file>: its enclosing function joins no record, so its identity uses SwiftCodeMetrics' key`. It then joins the local type records inside SCM's function record. SCM has none for a stored property's initial value, an enum case's default value or a declaration's attributes that don't branch, only a key that starts with `<context> `; since 2026-12-25 the type joins the records inside the code with that key, compared without spacing and the file, and only when none is found those in no function record.

### 3.5 Identities shared on M7's three-part key

M7's `TypeIdentity` is (module, typePath, typeFile). Several syntax types can share it while their full identities differ: local types of one name in different functions (SIP's six `Collector` types sit in six functions, with six different `localTo` keys, `probe-syntax/out/sip.run1.json`), or a nominal type and a local type of one path. M7 also gives several USRs one identity (SIP holds 6 `typeIndex` rows for `SwiftInferCore.Collector`). The syntax side stores each with its full identity (§3.6). The cross-check maps through the three-part key and classes such endpoints `identityShared` (§6.3 rule 5). No warning is given: nothing is lost on the syntax side.

Since 2026-12-27 (issue 146) the cross-check tells types local to different functions apart when both sides name the function. The compiler builds a local type's USR on its function's (`s:4Core4HostV5firstSiyF`, then `9CollectorL_V`), and the function's record holds that USR. So an index type's function is the one with the longest stored USR (a subscript's getter's too) that the type's begins with. When a syntax type of the same three-part key has that function's key as its `localTo`, and no other USR of the key has that function, the two are compared under the three-part key and the function. Every other type goes by the three-part key, as before: two in one function, or in two default values of one enum case, which SCM merges; those in initial values, enum cases' default values and attributes, which are no records; and those in a function with no USR or an Objective-C one.

### 3.6 The type identity key (stored, diffed)

```
(module: target name, typePath: String, typeFile: String, kindClass: "nominal" | "extensionGroup", localTo: String)
```

- `typePath`: SCM's `key.path` joined with `.`, a nominal type's names spelled as its primary record spells them (erratum E12 below). For nominal types this equals the primary record's expected path (§3.2), which for types not nested in an extension is `record.name`, M7's `TypeIdentity.typePath` (`Index/TypeIdentity.swift:32-37`).
- `typeFile`: the file when the type is file-scoped, else `''`. For nominal types it is computed with `TypeIdentity(record, fileScopedTypes:)` on the primary record, so for types not nested in an extension it is M7's `typeIndex` key exactly. SCM's `key.file` must agree. When it doesn't, the scan warns `SwiftCodeMetrics and SwiftStats disagree on whether <path> is file-scoped` and the SwiftStats reading is kept.
  A local type's `typeFile` is set only when the local type itself is `private` or `fileprivate`, as SCM's `key.file` (Spec §2.2); a local in a `private` family's method has `typeFile` `''`, so rule 12 matches it by 'one is empty'.
- `kindClass`: separates `SwiftInferCLI.Evidence` (a group) from `SwiftInferCore.Evidence` (critic §2.4).
- `localTo`: `''` for non-local types; §3.4's SwiftStats key otherwise.

SCM's `TypeKey` (module, path, file, localTo) is unique per result, and each part maps one to one, so identities are unique within a scan. Should two results still map to one identity (a file-scope disagreement could cause it), the second in SCM's order is dropped with the warning `SwiftCodeMetrics types <…> and <…> map to one identity; the second isn't stored`, and the `UNIQUE` constraint of §7.1 holds. The second type's edges, from it and to it, aren't stored either: they aren't given to the first, and they count in the edge warning of §2.4 (added 2026-12-28, as built).

The cross-check maps a nominal syntax type to the index through `(module, typePath, typeFile)`, M7's `TypeIdentity`. Groups never map (they have no USR).

**Erratum E12 (2026-12-18, the owner's ruling): escaped type names.** SwiftStats' type record writes a name as its declaration does, so ``struct `Default` {}`` has the record name `` `Default` ``, backticks included. SCM's path holds the name alone, `Default`. §3.2 and this section took the two to be equal, and the join compared them as texts, so a type with an escaped name joined nothing, nor did a type nested in one: no values were stored, its edges were dropped, and the scan warned of the type, of its record and of the edges. Such a type now joins as any other does, and its stored `typePath` has the record's spelling.

- **The join compares names without backticks**, component by component: the record's name is split into its components, each component that stands between backticks loses them, and the list must equal SCM's `key.path` (for a type nested in an extension, the holder's `key.path` followed by the names after the extension's). Comparing lists and not joined texts matters for a raw identifier (Swift 6.2), whose name may hold a dot: `` `v1.0`.Part `` and ``v1.`0`.Part`` are two types. A dot between backticks never splits a path.
- **The stored `typePath` is SCM's path with the primary record's spelling.** Going back from the last component, each is written as the record's name writes it, for as long as the two name the same: `` `Default` ``, `` `Default`.Inner ``, ``Outer.`default` ``. No type record's name changes.
- **A type nested in an extension** is spelled by its own record too, so `` extension Core.`Default` { struct Inner {} } `` gives `` `Default`.Inner ``. Where the extension names its type another way (a typealias, `` `Bag`<Int> ``), the components its record doesn't give are spelled as the extended type's own stored path, or as SCM writes them when the extended type is a group. SCM splits the name of another module's type at every dot, one between backticks too, so `` extension `v1.0` { struct `Tag` {} } `` in a module that imports `` `v1.0` `` gives it the path `v1`, `0`, `Tag`. The names the extension gives, when splitting them at their dots gives SCM's, stand for those, and the type is stored as `` `v1.0`.`Tag` ``, its record's name and M7's.
- **An extension group** has no nominal record, and keeps SCM's path (`Default`). Its identity doesn't change with an extension's spelling (§3.3), but for one case: when its extensions write the name in canonically equal spellings, it has the first of them in code point order (2026-12-24), not the first file's.
- **Records whose names differ only by backticks** (the two branches of an `#if`, or sibling scopes) are variants of one SCM type, as §3.2 has it, and the primary record's spelling is stored. In two files, `` private struct `Hidden` `` and `private struct Hidden` stay two types, by `key.file`.
- **`localTo`** is the function record's key and the warnings name a type by SCM's path, both as before.
- **§2.4's alias test** compares the reference's spelling with the target's whole last name. SCM writes both without backticks, so cutting the spelling at its last dot read a reference to ``Outer.`a.b` `` as a typealias's. The other way round stays wrong, as it was: a typealias whose own raw name ends in a dot and the target's name (`` typealias `t.Foo` = Out.Foo ``) can't be told from a qualified `Foo` by the spelling, so its references count as no alias's, and an edge made of them alone is `unclassified` where it would be `typealiasExpansion`. (Fixed on 2026-12-22, issue 70: `Docs/m7b-decisions.md`.)
- **The cross-check** (§6.2, §6.3) compares keys as stored. A nominal type that isn't nested in an extension has its record's name on both sides, so the two agree; a type nested in an extension agrees wherever a plain name would. A path's first component (rule 12) and its last (the primary record's lookup, erratum E11) are taken at dots outside backticks, as `FileScopedTypes` now finds a private type's enclosing paths (`` `a..b` `` lost its file scope on both sides), and rules 12 and 25 compare names without backticks, so that `Loose.Pin`, from `extension Loose`, belongs to the family of ``struct `Loose` ``.
- **Known limit: one type spelled both ways.** When the records of one type differ by backticks, or an extension leaves out (or adds) the backticks of its type's declaration, M7's identity has the spelling of one record and can differ from the one stored here. Where the build holds one type, the items take an existing kind: the index's side is `noSyntaxValue`, and the syntax side is rule 1's or rule 3's kind. Two cases can stay `unclassified`. A local type in a method of such an extension has no owner for rule 13, as under an extension with a module qualifier. And two types that both compile and that SCM merges, so that a plain name's items would be `identityShared`: `` struct `Slot` `` and `struct Slot` in sibling scopes of one function, or a plain `Écho` beside an escaped one whose letters are spelled in the other canonical form. M7 keeps two keys for them, the syntax side has one, and the primary record's key then holds the edges of both.
- **Known limit: another module's type with a dot in its name.** SCM looks such a type's nested types up by the split name, so it doesn't resolve a reference to `` `v1.0`.`Tag` `` from another type, and the index's edge is `unclassified`, where a plain name's agrees. An extension of `` `v1.0`.Plain ``, itself declared in an extension of `` `v1.0` ``, makes an extension group of its own for the same reason. Both are SCM's.
- **Stored identities that change.** A type nested in an extension of an escaped type was stored before this erratum, under SCM's path: `Default.Nested` is now `` `Default`.Nested ``. So was a type declared both with and without backticks, which joined through its plain record: it has its primary record's spelling, and line, now. And a private type whose raw name has an empty part between dots (`` `a..b` ``) gains its file in M7's identity too, in the index tables and in its findings' owners. No rule version changes for it, so an index stored by an earlier build is carried with the old identity, and the cross-check gives items for such a type until `scan --index` runs again. `swiftstats diff` compares no such values between the two builds, whose versions differ.

The join and identities (`Coupling/SyntaxTypeJoinState+Paths.swift`, `Coupling/EscapedPath.swift`), the file-scope lookup, the cross-check, the checker (`coupling-check.py`, its `syntax` and `crosscheck` modes) and the reference (`CrossCheckReference+Paths.swift`) change together. The index rule, the schemas and the stored rows of types that none of this names are unchanged. A scan of a package with escaped type names stores more types and edges, and its module roll-ups count them; a snapshot shows it after a rescan.

### 3.7 Unjoined results are scan warnings

Every warning below goes into the scan JSON `warnings` (file, message) and is counted in the Markdown's warnings line. None stops the scan.

| Case | Warning text |
|---|---|
| SCM type with no type record | `SwiftCodeMetrics type <module>.<path>[ local to <key>] in <file> joins no type record (inside a macro's arguments?)` |
| Type record (non-extension) with no SCM type | `type <module>.<path> in <file> has no SwiftCodeMetrics type` |
| Extension record no fact joins | `extension of <name> at <file>:<line> joins no SwiftCodeMetrics extension` |
| Extension fact no record joins | `SwiftCodeMetrics extension of <name> at <file>:<line> joins no extension record` |
| Edges with an unjoined endpoint | §2.4's text |
| Local type whose enclosing function joins no record | §3.4's text |
| Two results, one identity | §3.6's text |
| Kind or file-scope disagreement | §3.2's and §3.6's texts |
| Records out of order after the module pass | §1.3's text |
| `needs_module_pass` after the module pass | §2.1's text |
| Unknown SCM raw value | §1.5's text |
| C99 name shared by two targets | §1.2's text |
| Platform table missing | §1.4's text |

Each list is sorted by (file, line, message) in `NFC.precedes`. Unjoined SCM types aren't stored, and unjoined records simply have no syntax values. The fixture tests expect none of these warnings except the ones its cases are built to raise (§9.1).

### 3.8 Key equality as an invariant

C3 found SCM's `module::text[ @ file]` equal to SwiftStats' key on every coll record, and on every SIP record once C99 names are mapped. A unit test on the Coupling fixture asserts that every joined record's SCM key, with its module mapped to the target name, equals the SwiftStats key. The one exception is the `where`-comma extension member, which differs by the trailing comma's rendering, and the test names it as expected. The join never uses this equality, so a future drift fails one test and doesn't move a value.

### 3.9 Ranges into tree offsets (`Coupling/TreeOffsets.swift`)

The tree is decoded without the byte order mark (`Scan/SourceDecoding.swift:37, 64`), while SwiftStats' columns on line 1 of a BOM file carry +3 (C12). One helper turns a SwiftStats (line, column) into a tree `AbsolutePosition`: subtract `ParsedFile.byteOrderMarkLength` from the column on line 1, then call `SourceLocationConverter.position(ofLine:column:)`. (Corrected 2026-12-28: the build keeps each file's line starts and adds the column to its line's, which gives the converter's offset for every place in the file. They differ outside it: for a line the file doesn't have the helper gives nil and the converter the file's start or end, and for a column outside its line the helper counts past the line's edge and the converter stops at it.) §3.3's extension join, §2.4's attribution and §5.3's index sites all use it. The fixture's BOM file has an extension, a type, a function and a qualifier site on line 1 (§9.1).

---

## 4. Identity and comparability (D12)

`Model/MetricsInfo.swift` gains three optional fields, decoded with `decodeIfPresent`, so a stored pre-M7b report blob still decodes and reads them as nil:
- `couplingDefinition: String?`, from `SwiftCodeMetrics.version.couplingDefinition` (`coupling-2` in 0.3.0);
- `platformTable: String?`, the located table's `sdkVersion` (`27.2`, or `missing`). `MetricsVersion.platformTable` is set only in `ModuleAnalysis.version`, so the table SwiftStats passed is authoritative;
- `swiftSyntax: String?`, from `SwiftCodeMetrics.version.swiftSyntax` (`603.0.2`).

`ComplexityScorer.metricsInfo(ignoresCaseStatements:platformTable:)` fills them. They appear in the scan JSON's `metrics`, and in the first line of the Markdown's `## Coupling (T0)` section (§8.5). The Markdown header has no metrics line today and gains none (O11).

**Presence.** `couplingDefinition != nil` marks a scan made by an M7b build. `syntaxCoupling` is present exactly then, even with zero types and zero imports, and a stored snapshot reads it from the rows on the same rule, never from row counts (C9).

How each field reaches `Comparability` (`Diff/Comparability.swift`):

| Field | Reaches comparability through | A change means |
|---|---|---|
| `couplingDefinition` | `swiftstats`' build identity: SCM is pinned `exact: "0.3.0"` in `Package.swift`, which with `Package.resolved` is a hashed build input | a new SwiftStats build, so `swiftstats` isn't compared ("different builds"): no per-function, per-type or roll-up deltas, as for any SwiftStats change today |
| `swiftSyntax` | the same (swift-syntax pinned `exact: "603.0.2"`, PRD D3) | the same |
| `platformTable` | a **`swiftstats` option**, `coupling platform table: <sdkVersion>`, appended by `SwiftStatsCollector.options` (`Snapshot/SwiftStatsCollector.swift:19-23`) after `swiftlint ignores case statements: …`. The bundle is read at run time, so the build identity doesn't cover it | two scans by one build, one with the bundle and one without, have "different options". `swiftstats` isn't compared, which is the honest outcome, since platform names were counted as external in one of them. The scan's warning (§1.4) says why before any diff does |

The `swiftstats` collector's options live in the snapshot's collector rows, not in the scan JSON (the AllKinds golden has no `swiftstats` collector entry). The option is therefore tested at the snapshot level (T9).

So `couplingDefinition` and `swiftSyntax` are recorded for the reader and need no comparability code. Every pre-M7b snapshot was made by another SwiftStats build, so adding an option never makes two otherwise-comparable snapshots incomparable. `trend` breaks where `swiftstats`' identity or options change (the existing rule), which includes a platform table change.

`index` isn't affected by these fields. Its options change with §5.5's new `edges:` rule.

---

## 5. The index additions (D3, D5)

### 5.1 Which rows (`Index/ReferenceCounting.swift`, `Index/TypeEdges.swift`)

`ReferenceCounting.countType(_:container:isTest:sourceFamily:)` already decides, for each counted reference to a production type with USR `u` (`Index/ReferenceCounting.swift:87-128`):
- the referrer: `.owner(ownerUsr)` or `.container(identity)`, added to `typeReferrers[u].sameModule` or `.otherModules` by `container.target == type.module`, with tests apart and the type's own members excluded;
- whether the owner → referenced pair is an edge: a production owner, not a test, not ancestor/descendant (`ownership.isNested`). Edges are `typeEdges[ownerUsr]`, keyed by USR (`ReferenceCounting.swift:31-34`).

M7b keeps every one of those decisions and also accumulates, per (referrer, referenced USR) pair of the **non-test** branch, one `TypeEdgeEvidence`:
- the OR of §5.2's bits;
- the first reference's position in (file in `CodePointOrder`, line, column) order.

A pair becomes one `typeEdge` row, keyed as M7 counts (C3):
- **to:** `toUsr`, with its identity (`toModule`, `toTypePath`, `toTypeFile`) for reading;
- **from:** for `.owner`, `fromUsr` with its identity (`fromModule`, `fromTypePath`, `fromTypeFile`); for `.container`, `fromContainer`, the container identity's description: `record:<key>`, `symbol:<usr>`, `type:<module>|<typePath>|<typeFile>` or `file:<path>` (`Index/ReferenceContainer.swift:15-23`).

M7 tells containers apart by `String`'s `==`, so two whose descriptions are canonically equal are one referrer of a type and give one row (2026-12-18, a Known limit in `Docs/m7b-results.md`), spelled as the first of them in code point order (2026-12-24, as erratum E14 has it; before, as the first one read). Files are read in `CodePointOrder`, and each file's occurrences in the store's order. A function's referrers merge in the same way, and so do for the names in its `testReferrers`, where two such containers give one name, still the last one read. Both checkers count so (`index-check.py usr` since 2026-12-19). A symbol container is the exception: it is its USR, told apart by its bytes (2026-12-22, issue 71), so two `@objc` properties of two extensions of `NSObject`, named alike in two forms, are two referrers with a row each.

USRs are told apart by their bytes (2026-12-22, issue 71; `SpelledName` in the code). A Swift USR is ASCII, but an Objective-C one holds its name as written, so two `@objc` classes, actors, protocols or enums, or two classes that inherit from `NSObject`, can have USRs that `String`'s `==` reads as equal when their names differ in canonical form alone. They are two types, with a `typeIndex` row each. Before, M7 kept USRs as `String`s and took the two as one type. Whether one type is nested in another (the `nested` bit) comes from the index (2026-12-24): the first package type the inner type's definition's `childOf` leads to, an extension leading to the type it extends and a type with no type record (one a macro wrote) to its own parent, in the same target, then that type's own, and so on out. So a type in `extension OpenAPI.Error.Decoding`, where `Error` is a typealias of another target's type, isn't nested in `OpenAPI`, as its path said (8 rows in OpenAPIKit). A local type whose path is one name lies straight in a body or an initial value and is nested in none, though the index gives one in a stored property's initial value the property's type as its parent. Before, it was read from their type paths' bytes (2026-12-22, issue 77). Two types that `@objc(Name)` gives one name have the same USR byte for byte and are still one type (a Known limit in `Docs/m7b-results.md`).

The rows are exactly the members of M7's `typeReferrers[u]` `sameModule` ∪ `otherModules` sets. Edge pairs are all owner referrers too, since `countType` adds the owner to the referrer set before checking the edge condition. So these invariants hold, per USR, and are tested on the recorded fixtures and checked by the checker (§10):
- `typeIndex.referrersSameModule` (row `u`) = rows with `toUsr == u` and bit `sameTarget`;
- `typeIndex.referrersOtherModules` = rows with `toUsr == u` and bit `otherTarget`;
- M7's `TypeCycles` over the (`fromUsr`, `toUsr`) pairs of rows with bit `edge` gives each USR its `typeIndex.cycle`.

Test referrers aren't rows. `referrersTests` stays a count, and test containers are out of the cross-check's scope (§6.2).

**Site lookups that fail.** `TypeEdges` counts the explicit type mentions whose token §5.3 couldn't find. When the count isn't 0, the scan warns, on no file: `index: <n> type mentions had no token at their position in SwiftStats' parse; their site class is plain`. The warning is led by `index: `, so a carry keeps it with the results (`IndexCarry.describesResults`, `Snapshot/IndexCarry.swift:60-70`). Tests and §10 expect no such warning (T5).

### 5.2 The mask (`Index/TypeEdgeMask.swift`, an `OptionSet` of `Int`)

| Bit | Name | Set when, for some counted reference of the pair |
|---|---|---|
| 0 | `edge` | the pair is one of M7's `typeEdges` (owner production, not nested) |
| 1 | `sameTarget` | the container's target is the referenced type's module |
| 2 | `otherTarget` | it isn't |
| 3 | `ownerTarget` | (owner rows) the container's target is the owner type's module |
| 4 | `foreignTarget` | (owner rows) it isn't: an extension of the owner declared in another target |
| 5 | `nested` | owner and referenced type are ancestor/descendant (`isNested` either way); such a row never has `edge` |
| 8 | `implicit` | the occurrence has the implicit role (`1 << 8` in the index's roles) |
| 9 | `typeMention` | a non-implicit occurrence whose USR is the referenced type itself |
| 10 | `siteQualifier` | (with 9) the mention qualifies a nested type (§5.3) |
| 11 | `siteSignature` | (with 9) the mention is in a parameter's default value or an attribute's arguments |
| 12 | `siteExtensionHead` | (with 9) the mention is a generic argument of an extension's extended type, or in its `where` clause |
| 13 | `sitePlain` | (with 9) any other site (an attribute's name too, before erratum E10; a mention in an extension of the owner in another target too, before erratum E17) |
| 14 | `memberCase` | a non-implicit occurrence of a member of the type whose symbol kind is enum constant (index kind 15) |
| 15 | `member` | a non-implicit occurrence of any other member of the type |
| 16 | `siteAttributeName` | (with 9) the mention is in an attribute's name (§5.3, erratum E10) |
| 17 | `siteForeignPlain` | (with 9, and with 4) any other site, in an extension of the owner declared in another target (erratum E17) |

Bits 6, 7 and 18 onwards are reserved (16 onwards before erratum E10, 17 onwards before E17); a stored mask with a reserved bit is damaged (§7.2). Each row's mask is the OR over its references, so a row can carry several site bits. Placement bits 3 and 4 are left unset on container rows.

### 5.3 Site classes (`Index/ReferenceSite.swift`)

The site classes are decided from SwiftStats' own parse while the index is read, never later.

`IndexAdapter.Scan` gains `parsed: [String: ParsedFile]`, keyed by path, taken from `measured.parsed`. Those trees are already in memory, and `exportedImports(of: measured.parsed)` reads them today. For a type mention at index (line, column) in a scanned file:
1. **Find the token.** Turn (line, column) into a tree position with §3.9's helper (the index, like SwiftStats, counts the BOM's bytes on line 1, M7 step 2a), then call `tree.token(at:)`. A position outside the parsed text, or a token whose text isn't the mention's name (for a module selector's module, `Core` in `Core::Desk`, the name after `::` is the token, since 2026-12-24), counts in §5.1's not-found warning and is classed `sitePlain`.
2. **`siteQualifier`.** The token's nearest `IdentifierTypeSyntax` is the `baseType` of a `MemberTypeSyntax` (`A.B` in a type position). Or the token's `DeclReferenceExprSyntax`, possibly inside a `GenericSpecializationExprSyntax`, is the `base` of a `MemberAccessExprSyntax` whose member name token has, in the same file and at its position, an occurrence whose USR is a package type or a constructor of one (`A.B(…)`, `A.B.self`). The file's occurrences are indexed by position once per file for this lookup. `A.f()` and `A.shared` are not qualifiers.
3. **`siteSignature`.** An ancestor is the `defaultValue` (`InitializerClauseSyntax`) of a `FunctionParameterSyntax` or `EnumCaseParameterSyntax`, or the `arguments` of an `AttributeSyntax`.
4. **`siteExtensionHead`.** An ancestor is the `genericArgumentClause` inside an `ExtensionDeclSyntax.extendedType`, or the extension's `genericWhereClause`. The extended type's own name is not this class: its occurrence is the `extendedBy` container, as today.
5. **`sitePlain`** otherwise.

Classes 2–4 are disjoint for one token, checked in that order. They replace compare.py's text heuristics with syntax, so a few items may move between neighbouring kinds against compare.md's tallies. The checker's probe classifies sites with its own code written from these words (§10.2).

**Erratum E6 (2026-12-09, step 6a's review).** Step 2's words cover only a chain's first part. A chain's middle part (`Middle` in `Outer.Middle.Inner`) also qualifies a nested type, which is what §5.2 says bit 10 means and what compare.md counted as a qualifier (its heuristic: a type name followed by `.Name` or `<…>.Name`). Under the words as first written it was `sitePlain`, giving index-only edges such as SIP's `X → SwiftInferCommand.Verify` (from `SwiftInferCommand.Verify.SurveyRecord`, 9 SIP edges in `compare/out/sip-compare.json`) and coll's `BigSubstring.UTF8View.Iterator → BigString.UTF8View` (4 coll edges) a mask that no rule 1–25 classes. Step 2 therefore also reads:
- **in a type:** the token is the `name` of a `MemberTypeSyntax` that is itself the `baseType` of a `MemberTypeSyntax`;
- **in an expression:** the token's `DeclReferenceExprSyntax` is the `declName` of a `MemberAccessExprSyntax` that, possibly inside a `GenericSpecializationExprSyntax`, is itself the `base` of a `MemberAccessExprSyntax` whose member name token has, in the same file and at its position, an occurrence whose USR is a package type or a constructor of one.

The chain's last part is never a qualifier by these words (`Inner` in `Outer.Middle.Inner()` or `.self`), nor is a middle part followed by a static member (`Outer.Middle.shared`). The fix landed in step 6a, before the `edges: v1` rule token was first written (step 6b), so the token needs no bump. The checker's `sites` mode reads step 2 with this erratum.

**Erratum E7 (2026-12-09, step 6a's review).** Step 1 assumed the index files a type mention only on a token that spells it. It doesn't always: for an enum case pattern with a written type, `catch VerifyError.suggestionNotFound`, the index files the non-implicit reference to `VerifyError` once at `VerifyError` and **a second time at `suggestionNotFound`**, alongside the case's own occurrence there. SIP has 9 such mentions, all in `Sources/SwiftInferCLI/SwiftInferCommand.AcceptCheck.swift:283-300` (step 6a review's real run with a scratch debug build); the fixture and coll have none. Under the words as first written they were 9 tokens not found, so §5.1's warning would have read `index: 9 type mentions…` on SIP, against T5 and §10. Step 1 therefore also reads: when the token at the position doesn't spell the mention's name but is the member name (`declName.baseName`) of a `MemberAccessExprSyntax` that has an `ExpressionPatternSyntax` ancestor, and the access's `base` is a `DeclReferenceExprSyntax` whose base name spells the mention's name, or a `MemberAccessExprSyntax` whose member name does (`Outer.Failure.gone`), the mention's token is that base token, and steps 2–5 class it there. It is not a not-found. Any other mismatch still is. The base of such a pattern is followed by an enum case, so it is `sitePlain` unless it sits under a default value or an attribute, and the masks of every probed edge are unchanged by this; only the not-found count moves (SIP 9 → 0). The fix landed before the `edges: v1` token was first written, so it needs no bump. The checker's `sites` mode reads step 1 with this erratum.

Corrected on 2026-12-27: "the base of such a pattern is `sitePlain`" didn't hold in the build. The type's second occurrence, at the case name, is a package type's at the member's place, so step 2 as it was read took the base for a qualifier (`Plain` in `catch Plain.missing`), and under a default value the edge was `qualifierReference` for `signatureExpression`. Step 2 therefore also reads: a member place that holds an occurrence of an enum case (index symbol kind 15) names a case, not a nested type, and qualifies nothing. The `edges:` rule's token is `v6` for it (§5.5), and `coupling-check.py` leaves those places out of step 2. In an extension of the owner in another target such a plain base has bit 17, as any plain mention there (erratum E17).

**Erratum E18 (2026-12-27, the owner's rulings).** Preparing the property test of the site classes turned up shapes that steps 1 and 2 class against what §5.2's bit 10 means, or don't class at all.

- **An explicit initialiser.** The index files the constructor at `init`, so by step 2's words `Ledger` in `Ledger.init(count: 1)` was a qualifier, where in `Ledger(count: 1)` it isn't. In step 2, a member written with the keyword `init` names no nested type: `Ledger` is classed by steps 3 on, as in `Ledger(count: 1)`. In `Outer.Ledger.init(count: 1)`, `Outer` is still a qualifier and `Ledger` isn't. A name in backticks spelled init is a name like any other.
- **An enum case pattern's base that spells another name.** The index files the type at the case name also when the base has generic arguments (`catch Boxed<Int>.missing`) or is a typealias (`catch Plainly.missing`). E7 names only a base that spells the type, so these were not-found mentions, warned of and classed `sitePlain`. In step 1, when the token at the position is the member name of a member access in an enum case pattern, and an occurrence of an enum case is filed at that place, the mention's token is the last name of the access's base, whatever that name spells, read through the base's generic arguments: `Boxed` in `catch Boxed<Int>.missing`, `Plainly` in `catch Plainly.missing`, `Away` in `catch Outer.Away.missing`. Steps 2 on class it there. E7's own reading, for a base that spells the name, stays.
- **A nested typealias.** In the type `Depot.Away`, with `typealias Away = Tile` in `Depot`, `Depot` is a qualifier: step 2 asks nothing of the member there. In an expression it asked for a package type at the member, so `Depot` in `Depot.Away.make()` was `sitePlain` and its edge `unclassified`. In step 2, an occurrence of a typealias (index symbol kind 11) at the member place counts as a package type's does, whatever the alias stands for: `Depot` in `Depot.Away.make()`, `Depot.Away.self` and `catch Depot.Away.missing` is a qualifier. The same holds for a chain's middle part (E6).
- **A pattern's case after a module selector** (added 2026-12-28; it follows from E7 and the second point, and is no ruling of its own). In `catch Plain.Core::missing` the index files the type again at the selector's module, `Core`, as it does any type written after a selector, but the case at its name, `missing`. A member place's enum case, in steps 1 and 2, is therefore looked for at the member's name, after a selector if there is one. `Plain` is `sitePlain` there, and so are `Boxed` in `catch Boxed<Int>.Core::missing` and `Plainly` in `catch Plainly.Core::missing`.

The rulings are part of the `edges:` rule `v6` (§5.5), and the checker reads steps 1 and 2 with them. They say which step classes a mention. Which bit a plain one gets, `sitePlain` or, in an extension of the owner in another target, `siteForeignPlain`, stays erratum E17's.

**Erratum E10, the site (2026-12-16, issue 40).** The steps had no class for an attribute's name, so `@LineBuilder var lines: [String]` filed its mention of `LineBuilder` as `sitePlain`, and the edge it made was `unclassified` (§6.3, erratum E10). A new step goes between steps 3 and 4:

- **`siteAttributeName`.** An ancestor (or the token's own type node) is the `attributeName` of an `AttributeSyntax`. The name's generic arguments are part of it: both `Boxed` and `Tag` in `@Boxed<Tag>`. So is the last part of a qualified name, `Inner` in `@Space.Inner`.

The steps before it still win: `Space` in `@Space.Inner` is a `siteQualifier` by step 2, and an attribute written inside a default value or inside another attribute's arguments is a `siteSignature` by step 3. The new step wins over step 4: `Desk` in `extension Crate where Element == @Desk () -> Void` is a `siteAttributeName`. So "classes 2–4 are disjoint" above holds for the old three only, and the order decides for this one. An attribute's arguments stay `siteSignature`. It makes no difference what the attribute is (a result builder, a global actor, a property wrapper) or what carries it (a declaration, a parameter, an accessor, a closure, a function type). The mask's bit is 16, so a mask spells `siteAttributeName` last.

### 5.4 The tables and the JSON

```
typeEdge(snapshotId, ordinal, toUsr, toModule, toTypePath, toTypeFile,
         fromUsr NULL, fromModule NULL, fromTypePath NULL, fromTypeFile NULL, fromContainer NULL,
         mask, file NULL, line NULL, column NULL,            -- the first reference
         PK(snapshotId, ordinal),
         UNIQUE(snapshotId, toUsr, fromUsr, fromContainer))
INDEX typeEdge(snapshotId, toModule, toTypePath, toTypeFile)
indexSystemModule(snapshotId, module, systemModule, PK(snapshotId, module, systemModule))
```

- **Constraints.** Exactly one of (`fromUsr`, `fromModule`, `fromTypePath`, `fromTypeFile`) or `fromContainer` is set. `fromTypeFile` and `toTypeFile` are `''` when not file-scoped, as in `typeIndex`. SQLite treats NULLs as distinct in `UNIQUE`, so `IndexRows` also checks the pair's uniqueness on write.
- **Order** (C3, total). Rows are ordered in `CodePointOrder` by the list `[toModule, toTypePath, toTypeFile, toUsr, fromKind, fromModule, fromTypePath, fromTypeFile, fromUsr, fromContainer]`, where `fromKind` is `"0"` for owner rows and `"1"` for container rows, and absent parts are `""`. `ordinal` follows that order. It extends the order `IndexCoupling` gives `typeIndex` rows (`identity.parts + [usr]`).
- **System modules** (choice 8, C10). `ModuleEdges` already reads each unit's module dependencies and drops those with `isSystem` (`Index/ModuleEdges.swift:70`; `IndexUnitFact.ModuleDependency` has `module` and `isSystem`). M7b keeps, per target, the distinct `module` of every dependency with `isSystem` set, from the same units `ModuleEdges` reads, as `indexSystemModule` rows. A few dozen rows per package.
- **JSON.** The `index` block gains:
  - `typeEdges: [{ordinal, to: {usr, module, typePath, typeFile}, from: {usr, module, typePath, typeFile} | null, fromContainer: String | null, mask: [names], file, line, column}]`, in row order. The mask is spelled as its bit names in bit order;
  - `systemModules: [{module, systemModule}]`, sorted by `NFC.precedes` on both.
- **Presence** (C9). The two are present (possibly empty) when the `index` run's options hold §5.5's `edges:` rule; absent otherwise. A carried run decides by the held options, never by row counts.
- **Carry.** A fresh and a carried scan build the block from the rows (M5's rule), with `IndexRows` extended.

### 5.5 The rule option and its consequences (D5)

`TypeEdges.rule` is the `index` collector's new option, `edges: <rule>`, appended to `IndexAdapter.options` (`Index/IndexAdapter.swift:88-95`) after `types:`. It carries a version token, bumped whenever §5.1–§5.4's rules change, even where the words don't (C14):

> `"v1: every non-test referrer of a production type by USR, with the OR of: edge, same or other target, owner or foreign target, nested, implicit, type mention (qualifier, signature, extension head, plain site, from SwiftStats' parse), enum case member, other member; and each target's system-module dependencies"`

Erratum E10 changed §5.3, so the token is now `v2`, and the words "(qualifier, signature, extension head, plain site, …)" read "(qualifier, signature, attribute name, extension head, plain site, …)". A T1 snapshot stored under `v1` refuses a plain same-commit rescan, as consequence 1 says of an M7 one, with M7's wording for a rule that changed ("collected under another `edges:` rule"). It is `v3` since 2026-12-24, when nesting came from the index, names after a module selector were found, and a container's spelling stopped following the files' order (§5.1, §5.3); the words didn't change. It is `v4` since 2026-12-26, when a file `excluded:` leaves out stopped counting for the system modules and the module edges (issue 54), and the words end "and each target's system-module dependencies and its module edges' importing files, among the scanned files": no other option names the module edges' rule, and a carried index would keep the old edges. It is `v5` since 2026-12-28, when a plain mention in an extension abroad got its own bit (erratum E17), and the site classes read "(qualifier, signature, attribute name, extension head, plain site, foreign plain site, …)". It is `v6` since 2026-12-29, when an enum case pattern's base stopped being a qualifier (§5.3, corrected under erratum E7) and erratum E18's rulings of 2026-12-27 were taken; the words didn't change.

The same option joins `IndexCarry.rules` (`Snapshot/IndexCarry.swift:50-59`) as `(IndexAdapter.name, "edges: " + TypeEdges.rule)`. The rule count becomes 9.

`stateRefusal` (`Snapshot/IndexCarry.swift:104-121`) refuses a held run whose options lack it. The wording improves for a lead the held run has no option for at all:
- **Today, for any missing option:** "`index` was collected under another `<lead>` rule".
- **New, when no held option starts with `<lead>:`:** "`index` was collected without an `<lead>` rule (before M7b)". (`edges:` is the only lead an M7 run lacks.)

The refusal text is otherwise M7's:

> `the snapshot of <package> at <commit10> holds index results from <date> that this scan can't keep (`index` was collected without an `edges:` rule (before M7b)); run scan --index to collect them again, or --drop-index to replace them`

Consequences, all accepted by D5:
1. Every T1 snapshot stored before M7b refuses a plain same-commit rescan by an M7b build. `scan --index` collects afresh, and `--drop-index` replaces without T1. This follows the `where`-comma precedent.
2. `index` doesn't compare across the boundary. That already follows from `swiftstats`' identity, since any two SwiftStats builds differ and `index` needs SwiftStats' own build (`needingOwnBuild`). With `index` not compared, diff's `usr` match rule doesn't run (`Diff/SnapshotDiff.swift:42`). Nothing new is lost, but the PRD says it.
3. Backfill keeps T1 snapshots and never rescans them (M7 §9.6). Their blobs are scan schema 9, which `report` refuses (`Store/SnapshotStore+Report.swift:24-25`), and they hold no `syntaxCoupling`. Wherever such a snapshot surfaces (diff, trend), §8.2 and §8.4 say what it reads (K16).

The carry model in the property tests follows (T8): `CarryGen.IndexPerturbation` gains `indexEdgesRule`, `CarryGen.otherRule` learns the missing-lead wording, the census and `rules.count == 9` (`PBT/IndexCarryPBT+Examples.swift:219`) are updated, and the carried-rows law covers `typeEdge` and `indexSystemModule`.

### 5.6 Cost

The rows are the referrer pairs: SIP's referrer sets sum to about 2,536 same-module plus the other-module referrers, about 4.4k rows on SIP. Each row is about 150 bytes of JSON with the USRs.
- **Store.** A few hundred kB per T1 snapshot.
- **Read time.** The extra work is one `OptionSet` OR per counted reference, plus a token lookup, `O(log n)` in the file's tokens, for each explicit type mention: about 10⁴–10⁵ on SIP, against M7's 1.05 M occurrences read. Step 6b records `index`'s milliseconds before and after on SIP (6.7 s in probe-index) and coll. The design expects under +10%.

---

## 6. The cross-check (D4, D6)

### 6.1 Where and from what (`CrossCheck/CrossCheck.swift`)

`CrossCheck.make(_ facts: CrossCheckFacts) -> CrossCheckReport` is a pure function of stored facts. `CrossCheckFacts` is built from a `ScanReport` by `CrossCheckFacts(report:)`, and tests build it by hand. `ScanReport.with(index:status:)` calls it and sets `syntaxCoupling.crossCheck`. Every scan calls that method:
- a scan without `--index` attaches a skipped group (`Scan/PackageScanner+Index.swift:79-95`);
- a T1 scan attaches its own;
- a carry attaches held rows (`Snapshot/IndexCarry.swift:268`).

So a fresh and a carried report can't differ, and T0 is recomputed every scan (critic §2.3).

Inputs (every one stored, §6.8):
- **Syntax:** `syntaxCoupling`'s types (identities, kind class, `isTest`), edges (with `kinds`, `aliasOnly`, `references`, `file`/`line`), cycles and import pairs; the module values from the module-scope roll-ups (`rollups[].coupling.module`).
- **Index:**
  - `index.types` (`typeIndex`: identity, USR, the three counts, `cycle`);
  - `index.typeEdges` and `index.systemModules` (§5.4);
  - `index.moduleEdges` (from, to, kind, references, files);
  - each record's `usrReason`, for the "no index row" reasons.
- **The scan's own facts:** type records (`ifConfig`, primary identity) and targets (`type`, `isTest`).

### 6.2 What is compared

Endpoint keys. A nominal syntax type is compared through its three-part key (module, typePath, typeFile), M7's `TypeIdentity`; an extension group through its full identity, which no index key equals. An index type is compared through its three-part key. Since 2026-12-27 a local type whose function both sides name is compared with that function too (§3.5). Where several syntax types or several USRs share a three-part key, their facts are merged under it (edges OR-ed, kinds united, `references` summed, `aliasOnly` AND-ed), and the key is `identityShared` (rule 5). A merged syntax edge's `targetClass` is the class of the first edge in identity order (§3.6; spelled out 2026-12-18: two functions' local types can share a key and be of unlike kinds, and the item's place can be the other's; the code and the checker already gave the first's class).

1. **Module pairs** (every target, test targets included).
   - The syntax pairs are `syntaxModuleEdge`'s (from, to), **less** self pairs (from = to) and pairs to `Swift`, `_Concurrency` and `_StringProcessing`, the modules SCM's `ceAll` leaves out (`SCM/Coupling/Package/PackagePass.swift:13-23`). The left-out pairs are counted in `excluded`, not compared (K11).
   - The index pairs are `moduleEdge`'s, both kinds.
   - A pair on one side only is one item.

   Both sides use target names for package modules and import names for others (§1.2).
2. **Module values**, per target: `ceAll`, `cePackage`, `caDirect`, `caTests` and `instability`. The index side derives them from `moduleEdge` with SCM's definitions:
   - `ceAll`: distinct `to` of the module's edges, both kinds;
   - `cePackage`: its `package` edges to a target of the scan, so not to one with no Swift source (erratum E13);
   - `caDirect`: production modules with a `package` edge into it;
   - `caTests`: test modules with one;
   - `instability`: `cePackage / (caDirect + cePackage)`, nil when both are 0, computed by the same expression on both sides and compared as `Double` bit patterns.

   A differing value is one item. `ceWithReexports` and `caWithReexports` have no index counterpart (§6.4).
3. **Type edges**, between production types.
   - Index edges: the distinct (from key, to key) pairs of `typeEdge` rows with bit `edge`, each with the OR of its rows' masks, the number of rows merged and the first position among them.
   - Syntax edges: `syntaxTypeEdge` rows whose endpoints are production types, by endpoint key.
   - An edge on one side only is one item.
   - Syntax edges with a test-target endpoint are not items. Each test target with syntax edges is one `testModules` item (rule 10), with its edge count, so the scope is visible without thousands of rows.
   - **`ce`** is compared as each production type's target set. Its differences are exactly the edge items, so it adds no items and no separate summary (O12).
4. **`caWithinModule` referrers**, per production nominal type `T` of module `M`.
   - **Syntax referrers:** the sources of syntax edges into `T`, by endpoint key. These are module-local, and extension groups are included. A unit test checks their count equals `caWithinModule` for every type whose key isn't shared and none of whose sources' keys is shared (amended 2026-12-10, step 7's review, finding 3: `caWithinModule` counts sources by full identity, so two local types sharing a key, the fixture's `Collector`s naming `Ledger`, are two sources but one key: `Ledger` has 6 against 5).
   - **Index referrers:** the `typeEdge` rows to `T`'s USRs with bit `sameTarget`: owner rows by the owner's key, container rows by `fromContainer`.
   - A referrer on one side only is one item. A same-module edge item and the referrer item it implies are both listed, as two families; §8.5 never adds counts across families (O6).
5. **Cycles.**
   - Syntax cycles' member sets are taken by endpoint key; index cycles' member sets come from `typeIndex.cycle`, each USR by its key. Cycles of one side with the same member set are one cycle, as edges with the same keys are one edge (spelled out 2026-12-17: the code listed one item per stored cycle). A syntax cycle with a member in a test target isn't compared, as its edges aren't (4); it is no item (spelled out 2026-12-18).
   - Two cycles on opposite sides **overlap** when they share a member. An **overlap group** is a connected set of cycles under that relation.
   - Within a group, a cycle with an equal member set on the other side matches. Every other cycle of the group is one item, whose `side` is the side that has the cycle, and whose `overlapping` lists the other side's cycles in the group (C1).

`agreements` counts, per family, the equal pairs, values, edges, referrers and cycles.

**Erratum E14 (2026-12-18, the owner's ruling): how a key in two spellings is written.** Swift compiles `Écho` spelled with one scalar for `É` (NFC) and `Écho` spelled with an `E` and a combining accent (NFD) as two types, so a package can hold both. Swift's `String` takes the two texts as equal, so the cross-check gives them one key, and merges their facts as it merges those of any types that share one. Nothing above said which spelling the key is then written in. As built, each item wrote it as one of the facts it came from spelled it, so one block could write one key in two ways, and the same facts in another order gave other text. `coupling-check.py` compared texts by their scalars, and kept two keys.

- **One key.** Two texts of a key that are canonically equal are one text, in each part: the target, the type path (any of its components) and the file.
- **One spelling.** The block writes a key in the spelling that comes first in `CodePointOrder` among the key's holders: the target, the type path and the file are compared in turn, and the three are written together as one holder has them. So no item shows a spelling, or a mix of two, that no fact has.
- **The holders** are every fact of either side that names a type by the key: the syntax types, both ends of the stored syntax edges, the members of the syntax cycles, the `typeIndex` rows (an index cycle's members are these) and both ends of the `typeEdge` rows, whatever their mask. Both sides count together: a type spelled in NFC in the source and in NFD in the index is written in NFD by the items of both. Type records and function records are no holders: the cross-check looks types up by them and never writes their names.
- **Backticks are part of the text.** `` `Écho` `` in two spellings is one key and is written as above, backticks included; `` `Écho` `` and `Écho` are two keys, however their letters are spelled (erratum E12's Known limit). Rules 12 and 25, which leave the backticks out, take canonically equal names as one.
- **Each key for itself.** `Écho.Inner` has its own holders, so it can be written in NFD beside an `Écho` that every fact spells in NFC.
- **Everywhere.** An edge's and a referrer's two ends, a cycle's members and those of the cycles it lists as overlapping all write it so, and §6.7 sorts by what is written. A syntax type's `localTo` is written as stored: it shows only where one syntax type holds the key.

The first spelling is neither form as such. It is mostly the NFD one, whose plain letter comes before the accented one, but `Kelvin` with a `K` comes before the same name with the Kelvin sign (U+212A), and `Å` (U+00C5) before the Angstrom sign (U+212B) where nothing spells it in NFD. No item is added or lost by the rule, and no kind or count changes: the keys merged already. The stored tables keep every spelling as it is. The code (`CrossCheck.spellings`), the references and the checker change together. The checker's `syntax` mode compared names by their scalars too, so it looked for a second SwiftCodeMetrics type where SwiftCodeMetrics and the join have one; it compares them in NFC now, and each stored spelling, §3.6's, by its scalars as before.

**A container's description (2026-12-18, the owner's ruling on what this erratum first left open)** follows the rule too. The cross-check merges the container rows that make one referrer by `String`'s `==`, and wrote the description the first of them read had, so it followed the facts' order.

- **One spelling.** The item's `fromContainer` is the spelling that comes first in `CodePointOrder` among the rows merged into that one referrer, and §6.7's key uses it. The masks and the first place are merged as before, so the place shown can be another row's than the spelling's.
- **Whose rows count:** the container rows into the referenced type's key with bit `sameTarget`, which are the referrer's own. A row into another type, or one from another target, doesn't count, so one container can be written one way as the referrer of one type and another way as that of another.
- **Where a scan gives it:** `type:<module>|<typePath>|<typeFile>`, the description of an extension of another package's type, keeps the name as the source spells it. With `extension Écho` in NFC and in NFD, of two types of a dependency, each naming one of two types that share a key, the one referrer has both. Two `record:` descriptions aren't equal so: records whose keys are canonically equal get their places added to their keys (`KeyCollisions`), which tells them apart.
- **When both extensions name one and the same type,** M7 stores one `typeEdge` row for the two, and the cross-check writes its spelling. Since 2026-12-24 that is the first in code point order too, and the syntax side's extension group is spelled by the same rule (§5.1). Before, both had the spelling read first, so the item followed the order of the files.

The product, the three models the tests compare it with and the checker change together. The checker compared descriptions by their scalars and kept two referrers. No kind or count of the product's changes, and the stored rows keep their spellings.

A module's name in the module families is another text, and stays a Known limit (`Docs/m7b-results.md`).

### 6.3 The kind list (`Model/CrossCheckKind.swift`)

The list is fixed and ordered. An item's kind is **the first kind in this order whose rule applies to it**, with §6.3.1's derivations for referrers, module values and cycles.
- **Rows 1–28** are compare.md §6's 22 kinds, with its item 13 split into its two kinds (`nestedFunctionCall` and `localTypeConstructor`); D6's two additions, `pluginTarget` (C5) and `crossModuleCycle` (C4); `noSyntaxValue`, the syntax-side twin of `noIndexValue`, in compare.md's group A ("no counterpart on one side"; C7, see "Needs the user" item 1); and `localTypePlacement` (row 13, group C), the owner's resolution of erratum E5 (decided 2026-12-10, landed in step m7b-11; §9.1), and `attributeName` (row 16, group C), the owner's resolution of issue 40 (decided 2026-12-16; erratum E10).
- **Last,** `unclassified`.

The raw value is the camel-case name. The **group** is compare.md's: A not comparable, B scope, C placement and counting rules, D resolution and visibility. Groups A–C are definitional; group D is the cross-check's actual content. The **meaning** is the line §8.5 and PRD §7.6 print (O6). Rows marked "fan-out only" can't occur in M7b, because fan-out isn't compared (D3). They are kept so the list's order doesn't change when an index fan-out comes later, and the JSON names them in `notProducedInM7b`, never as zero counts (O12).

**Rules 1–5 look only at nominal endpoints and members** (C4). An extension group never has an index row or a USR, so these rules skip it, and a group source reaches rule 11.

| # | Kind | Group | Meaning (printed) | Deciding rule (facts named are stored, §6.1) |
|---|---|---|---|---|
| 1 | `buildConfiguration` | A | under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one | **Edge, referrer or cycle member:** a nominal endpoint or member has no `typeIndex` row, and its primary type record (found as erratum E11 says), or an enclosing type record, has an `ifConfig`. **Syntax-only module pair:** every fact is conditional (`conditionalFacts == facts`), `indexSystemModule` holds no row for (from, to), and `to` is not a module rule 8's toolchain clause covers (erratum E9). **Syntax-only edge no rule explains:** every reference behind it is in an `#if` (erratum E15) |
| 2 | `pluginTarget` | A | in a plugin target, whose units the index doesn't read | an endpoint, pair end or cycle member is in a target of type `plugin` (`usrReason pluginTarget`) |
| 3 | `noIndexValue` | A | the type has no index row for another reason | a nominal endpoint or member has no `typeIndex` row for any other reason (its records' `usrReason`s are top-level code or `unexplained`, or the type has no USR) |
| 4 | `noSyntaxValue` | A | the type has no SwiftCodeMetrics value | an index endpoint or member whose key no syntax type holds (its type record joined no SwiftCodeMetrics type, §3.7) |
| 5 | `identityShared` | A | several syntax types or USRs share M7's identity | a nominal endpoint or member's key is held by more than one syntax type, or by more than one `typeIndex` row (§3.5) |
| 6 | `crossModuleCycle` | B | an index cycle across modules, closed by an extension of another module's type | a cycle item whose side is `index` and whose members span more than one module (C4, SAP) |
| 7 | `crossModule` | B | across modules; SwiftCodeMetrics' `ce` is module-local | **Index-only edge:** its endpoints are in different production modules. **Index-only referrer:** its owner type is in another module (Spec §9.4) |
| 8 | `systemModule` | B | an import of a system module, which the index keeps no edge for | **Syntax-only module pair** whose (from, to) has an `indexSystemModule` row (C10), or whose `to` is a module the toolchain implies, `SwiftShims` or `Builtin`, and no target has that name (erratum E8) |
| 9 | `reexport` | B | reached through `@_exported import`, with no importing file | **Index-only module pair** with `files == 0` |
| 10 | `testScope` | B | a test target's type edges, outside the index's production scope | each `testModules` item (§6.2.3). Test containers never enter the index referrer sets |
| 11 | `extensionPlacement` | C | an extension's members: SwiftCodeMetrics credits the extension group, the index the extended type | **Syntax-only edge or referrer** whose source is an extension group. **Index-only edge** whose mask has `foreignTarget` and not `ownerTarget`, or (erratum E17) has both, with `siteForeignPlain` and not `sitePlain` |
| 12 | `nestingFamily` | C | one nesting family: SwiftCodeMetrics leaves the whole family out, M7 only ancestor and descendant | **Index-only edge or referrer** whose endpoints are in one syntax nesting family: same module, same first path component (without backticks, erratum E12), and the same `typeFile` or one of the two `typeFile`s empty (erratum E8), or a local type whose `localTo` record belongs to a type of the family or (since 2026-12-25) whose row 13 owner is in it, as for a type in a stored property's initial value, or (since 2026-12-28, errata E16 and E17) a local type of one of its local types, declared in a method or in a stored property, at any depth. Also any index row with bit `nested` |
| 13 | `localTypePlacement` | C | a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type | **Index-only edge** A → B for which a syntax edge L → B between production types exists, taken by full identity before §6.2's merge, from a nominal local type L whose owner is A. L's owner is the type M7 credits with L's stored properties: (1) the type of L's `localTo` record when the record has a type path (its module, type path and type file); (2) else the innermost type records, of one range, of L's module and file that hold L's primary type record (found as erratum E11 says), leaving out the primary records of the syntax types with L's `localTo` (L's own path), when a type's record is among them: the one key whose holders stand on those records, else none (a local type whose method declares L; the type whose stored property's initial value declares L; but when that type is local itself, its own owner, or it when it has none at the top level, erratum E16); (3) else (an extension's record, or none) the first record up the `localTo` record's `parentKey` chain with a type path (a nested function, in an extension's method too); (4) else, when (2)'s innermost records are an extension's, the type each names in its own module, as M7's `TypeOwnership` credits an extension's head: the non-local nominal syntax key with the record's module, its name as type path and its file as type file, else with no type file; the one key they name, else none (the initial value of an extension's static stored property, directly or in a function nested there; none for an extension of another module's type or of an external type); (5) else, when L is nested in another local type, in no function and no other type (a file's top-level code, or a global's initial value or attributes), the outermost local type around it (erratum E16); (6) else none (a free function, or such a type nested in no other). Holders of one identity whose owners differ give it none; type records compare by value. No mask bit is read, except that when the index has the edge L → B too, A's needs `sitePlain` or `siteAttributeName` (erratum E17). **Syntax-only edge** L → B whose key one syntax type alone holds and no second USR shares (rule 5 fails), that type local, and an index edge (bit `edge`, agreeing or index-only) from L's owner to B (erratum E5, step m7b-11; owner widened in step 11's review, finding 1, and by the audit's findings 1 and 5, step (4); the owner confirmed the widened owner on 2026-12-10, after the merge) |
| 14 | `qualifierReference` | C | named only as a qualifier (`A` in `A.B`) | **Index-only edge:** mask has `typeMention`, and `siteQualifier` is its only type-mention site bit. Member bits don't matter: a qualifier edge with members reached through inferred receivers is still a qualifier edge (C2, compare.md §7) |
| 15 | `signatureExpression` | C | named in a default argument, an attribute argument or an extension's generic arguments, which SwiftCodeMetrics doesn't walk | **Index-only edge:** mask has `typeMention`, and its site bits are a non-empty subset of {`siteSignature`, `siteExtensionHead`, `siteQualifier`} containing `siteSignature` or `siteExtensionHead` |
| 16 | `attributeName` | C | named as an attribute (a result builder, a global actor, a property wrapper on a local variable or parameter), for which SwiftCodeMetrics makes no type edge | **Index-only edge:** mask has `typeMention`, and its site bits contain `siteAttributeName` and neither `sitePlain` (erratum E10) nor `siteForeignPlain` (erratum E17) |
| 17 | `ownerlessReferrer` | C | a free function, global or file that M7 counts as a referrer | **Index-only referrer** that is a container row (`fromContainer`) |
| 18 | `nestedFunctionCall` | C | fan-out only | — |
| 19 | `localTypeConstructor` | C | fan-out only | — |
| 20 | `labels` | C | fan-out only | — |
| 21 | `inferredReceiver` | D | a member of a value whose type is never named: the index resolves it, syntax can't | **Index-only edge:** no `typeMention`, and `member` set |
| 22 | `implicitMemberCase` | D | an enum case reached as `.case` or in a pattern, the type never named | **Index-only edge:** no `typeMention`, no `member`, `memberCase` set |
| 23 | `overloadMerge` | D | fan-out only | — |
| 24 | `receiverSplit` | D | fan-out only | — |
| 25 | `typealiasExpansion` | D | spelled through a typealias: SwiftCodeMetrics expands it, the index stops at the alias | **Syntax-only edge** A → T whose `kinds` contain `typealias`, or whose `aliasOnly` is 1, or for which a syntax edge E → T with `typealias` among its `kinds` exists from a nominal E that strictly encloses A (erratum E8; by names without backticks, erratum E12) |
| 26 | `callableValue` | D | fan-out only | — |
| 27 | `implicitOnly` | D | only implicit references (literal initialisers, `for … in` iterators) | **Index-only edge:** `implicit` is its only reference-class bit (no `typeMention`, `member` or `memberCase`) |
| 28 | `unindexedSymbol` | D | fan-out only | — |
| 29 | `unclassified` | — | no rule explains it | none of the above, or a §6.3.1 derivation that doesn't hold |

**Erratum E8 (2026-12-10, step 7's review, finding 1).** Step 7's real runs left 26 items `unclassified`: E5's 2 on the fixture (still open, §9.1), 22 on SIP and 2 on coll. The 24 outside the fixture are three gaps in the rules' words, each closed with an existing kind, so D6's list is unchanged. The code, the checker (`coupling-check.py crosscheck`) and the reference (`CrossCheckReference*`) implement the amended rows together. Evidence: `m7b-notes/m7b-07-checker.md`, findings A–C.
- **Rule 12, a private member of a nesting family** (SIP: 9 edges and 9 referrers, for example `InteractionDecisionsAggregator.Counts`, private, so its `typeFile` is its file, → `InteractionDecisionsAggregator.Bucket`, `typeFile` empty). A `private` or `fileprivate` nested type is file-scoped in M7's key and its outer type isn't, so "same `typeFile`" split one family in two. Two families now meet when module and first path component agree and their `typeFile`s are equal or one is empty. This applies to the `localTo` families as well. The corner it over-groups, a private outermost type in one file shadowing an internal type of the same name in another, needs two outermost types with one name in one module.
- **Rule 23, an enclosing type's same-name typealias** (SIP: 2 edges and 2 referrers, `StrategistDispatchEmitter.Inputs → RoundTripStubEmitter.SeedHex` and `.TrialBudget`). The members spell `SeedHex` through `public typealias SeedHex = RoundTripStubEmitter.SeedHex` in `StrategistDispatchEmitter` (`StrategistDispatchEmitter.swift:36`, `:39`). §2.4's alias test compares only the spelling's last component, which equals the target's, so `aliasOnly` is 0, and the index credits the alias, not the target. The stored fact that shows it is the syntax edge `StrategistDispatchEmitter → RoundTripStubEmitter.SeedHex` of kind `typealias`. "E strictly encloses A" means: one module, A's type path begins with E's type path and a dot, E is nominal, and E's `typeFile` is empty or equals A's. The syntax-only referrer of such an edge takes its kind, as before.
- **Rule 8, toolchain-implied modules** (coll: 1 pair and its `ceAll` value, `InternalCollectionsUtilities → SwiftShims`, from an unconditional `import SwiftShims` at `Immortalize.swift:14`). The index unit records only `Swift` and `_SwiftConcurrencyShims` for that file, so `indexSystemModule` has no row for the pair. The fixed list is `SwiftShims` and `Builtin`. Rule 1's "`indexSystemModule` holds no row" is unchanged, so a conditional import of either is still `buildConfiguration`. The broader alternative, any syntax-only pair to a module that is no target and appears in no `moduleEdge`, could hide a missing external dependency, so it was not taken.

**Erratum E9 (2026-12-10, the done-when audit fold, coll audit finding 1).** E8's last sentence, "a conditional import of either is still `buildConfiguration`", gave one wrong label on coll, which fails §10.4 step 3. `InternalCollectionsUtilities → Builtin` comes from three `import Builtin`s under `#if compiler(>=6.3)` (`MutableRef.swift:14–15`) and `#if compiler(>=6.4)` (`UnsafePointer+Extras.swift`, `UnsafeMutablePointer+Extras.swift`, lines 14–15), all active under the 6.4.2 T1 build (`MutableRef.swift`'s 5 functions all have USRs, and the three files are in `indexFile`). The index has no pair because it records `Builtin` under no branch (`indexSystemModule` for the module holds only `Swift` and `_SwiftConcurrencyShims`), not because the branch is inactive, yet rule 1 took it and printed "the index only reads the active one"; the value item `InternalCollectionsUtilities.ceAll` followed it. Rule 1 uses "every fact conditional" as a stand-in for "inactive" because D7 doesn't evaluate `#if`, and for a toolchain-implied module that stand-in can be false while rule 8's explanation is true under every branch. So rule 1's pair clause now leaves a pair to rule 8 when its `to` is `SwiftShims` or `Builtin` and no target has that name; such a pair is `systemModule` whether its imports are conditional or not (a plugin's pair still takes rule 2 first). D6's list is unchanged. The code (`CrossCheck+Modules.swift` `syntaxPairKind`), the checker (`coupling-check.py crosscheck`) and the reference (`CrossCheckReferenceRun+Modules.swift`) change together. On coll it relabels four pairs (`ContainersPreview → Builtin` and `→ SwiftShims`, `InternalCollectionsUtilities → Builtin`, `SpanPreview → Builtin`; the three in inactive branches are right either way) and the `ceAll` values of `InternalCollectionsUtilities` and `SpanPreview`; SIP and SAP have no such pair. Evidence: `m7b-done/audit-coll.md` finding 1, `m7b-notes/audit-fold.md`. This is an agent's fix under the build's rule for design errors (smallest faithful fix, recorded); the owner may reverse it.

**Renumbering (2026-12-10, step m7b-11).** `localTypePlacement` is row 13, so the rows that were 13–27 are now 14–28. Every rule number cited in this design before step m7b-11 uses the old numbers unless it says otherwise: the errata (E6's "rule 1–25", E8, E9), the critic-findings table and the step notes up to m7b-10. Their rule 13 is now 14, 14 is 15, 15 is 16, 19 is 20, 20 is 21, 23 is 24, 25 is 26. Rules 1–12 keep their numbers. Step 11's review (finding 11) corrected the two citations outside the errata, §2's and the critic table's C2.

**Erratum E10 (2026-12-16, issue 40): `attributeName`, a 28th listed kind.** swift-argument-parser's run left 11 items `unclassified` (5 edges, 5 referrers, 1 cycle), all from `@MDocBuilder`, a result builder used in its own module (`m7b-results.md` §7). SwiftCodeMetrics makes no type edge for a custom attribute, except on a stored property: there any attribute whose written name starts with an upper-case letter gives a `wrapper` edge, whether it is a property wrapper, a global actor or a result builder, and it agrees with the index. So a type named as an attribute anywhere else gives an index-only edge: a result builder on a computed property, function or parameter; a global actor on a function, computed property or type; a property wrapper on a local variable or a parameter. The owner chose a kind of its own over widening `signatureExpression`, which covers an attribute's arguments. It is row 16, after `signatureExpression`; the site is §5.3's new class and the mask's bit 16.
- **The rule** allows the other non-plain sites beside the attribute's: a pair that names the type as an attribute and also in a default value, as a qualifier or in an extension's head is `attributeName`, since SwiftCodeMetrics made no edge from any of them (had it made one, the pair would agree and be no item). A `sitePlain` mention anywhere in the pair stops it: SwiftCodeMetrics should have seen that one, so the item stays `unclassified`. Rule 15 is unchanged, and no longer applies when bit 16 is set, because `siteAttributeName` is outside its subset. Member and implicit bits don't matter, as in rules 14 and 15 (a property wrapper's mention comes with an implicit reference to its initialiser).
- **Derived items** need no new words: a referrer and a cycle take the kind through the pair's edge item (§6.3.1).
- **Left alone:** a builder that is only inferred, with no attribute in the type, has no `typeMention` and stays `implicitOnly`.
- **What it can't see:** the mask doesn't say what carries the attribute, so a stored property's attribute that SwiftCodeMetrics misses reads `attributeName`, not `unclassified`. It does miss one whose written name starts with a lower-case letter or a backtick (`@clamped var level = 1`), and the kind is right there too, as it made no edge. A defect that lost other `wrapper` edges would be hidden in the same way; on the fixture, `Gauge → Clamped` is checked to agree, so a general loss of them would show there.
- **Module selectors** were left open here, and are settled since 2026-12-24. For a name written `@Core::Desk` the index files the mention at the selector's token, `Core`, so §5.3's step 1 found no token: the scan's warning counted it, and the item stayed `unclassified`. Step 1 now goes on to the name after `::`, and step 2 looks a member up at its selector, so `@Core::Desk` and a default value `Core::Policy.self` have the classes `@Core.Desk` and `Core.Policy.self` have.
- **Found while checking:** row 15 says SwiftCodeMetrics doesn't walk an attribute's arguments. It does walk those of a local variable's attribute, as part of the function's body: `@Capped(Limit.top) var value` in a method gives a `body` edge to `Limit`. Such a pair agrees, so no item is misnamed and the rule stands.

**Renumbering (2026-12-16, erratum E10).** `attributeName` is row 16, so the rows that were 16–28 after step m7b-11 are now 17–29. The table above and §6.3.1 use the new numbers: `ownerlessReferrer` is 17, `inferredReceiver` 21, `implicitMemberCase` 22, `typealiasExpansion` 25, `implicitOnly` 27. Everything else written before 2026-12-16 keeps the numbers it was written with. Rules 1–15 keep theirs.

**Erratum E11 (2026-12-16, found while preparing the M7b property tests, round 2): the primary record of two types that start on one line.** Rules 1 and 13 read a syntax type's primary type record, which §3.2 makes the first of the records that join that type. §2.3 stores only that record's file and line, so the cross-check has to find it again. As built it took the leftmost record on the line, not an extension, whose last name component was the type's. When two types of one last name start on one line, both got the first one's record:

```swift
enum One { struct Pair { let here = 1 } }; enum Two { struct Pair {
    static let value: Int = { struct Reed { let alpha: Alpha }; return 1 }()
} }
struct Alpha {}
```

`Two.Pair` stood on `One.Pair`'s record, so no key stood on the record holding `Reed`, rule 13 gave `Reed` no owner, and `Two.Pair → Alpha`, `Reed → Alpha` and their referrers were `unclassified`. With a line break before `enum Two` all four were `localTypePlacement`. §3.2 and row 13 settle which is right: `One.Pair`'s record doesn't join `Two.Pair`. The lookup now reads the records at the type's file and line that aren't extensions and whose `isLocal` is the type's (true exactly when it has a `localTo`):
- the one whose **whole name is the type's path**, the leftmost if several;
- only when there is none, the leftmost whose last name component is the path's.

Notes:
- **A local type and one that isn't can have one path**, since a local type's record name starts afresh in its code. The names don't tell them apart, but §3.4 does: a local type joins only records with `isLocal`, any other type only records without it. With `struct Twin { … }; enum Holder { static let value: Int = { struct Twin { let alpha: Alpha }; return 1 }() }` on one line, the local `Twin` took the other one's record and `Holder → Alpha` was `unclassified`; it is now `localTypePlacement`. The same goes for `Crch.Pair` beside a local `Crch` with a `Pair` of its own.
- **A type nested in an extension** has a record named by the extension's type as spelled, then its own names (§3.2). Where the spelling is the path (`extension Two { struct Pair {} }`) the whole name finds it, so two such types on one line are told apart. Where it isn't (`extension Core.Two`, `extension Box<Int>`, `extension [Int]`, a typealias) the second step decides, as before.
- **The whole name doesn't pick another type's record there**, but for one odd shape. A record named `X.Pair` that isn't type `X.Pair`'s sits in an extension spelled `X` that extends something else. For type `X.Pair` to start on that line too, the same file must extend the type or group at path `X` under another spelling. (A type nested in a local `X` has that name with no extension, but `isLocal` keeps it apart.) SwiftCodeMetrics reads a spelling one way throughout a file, and a module's own type before a typealias, so a type of the module at path `X` is what `X` means there. Only a module typealias that takes a platform type's name breaks this: with `typealias String = Int` and `typealias Str = Swift.String`, `extension Str { struct Pair {} }; extension String { struct Pair {} }` on one line gives the types `String.Pair` and `Int.Pair` the records `Str.Pair` and `String.Pair`, and each finds the other's. No stored fact says which is which.
- **Rule 1** reads the same record. A `#if` takes a line of its own, so the records starting on one line share its conditions in source that parses, and rule 1 didn't change there. In a block Swift doesn't parse it could: a nested type misplaced after `#if compiler(>=99)` went from `noIndexValue` to `buildConfiguration`.
- **Known limit.** The second step still guesses. A type nested in an extension spelled another way than its path takes the leftmost record of its last name component, which may be another type's. With `enum MixTwo { struct Pair { … } }; extension Core.MixOne { struct Pair { … } }` on one line, `MixOne.Pair` also stands on `MixTwo.Pair`'s record, which two keys then hold, so rule 13 gives a local type in it no owner and its items stay `unclassified`.
- **Known limit: two local types of one path on one line** (`func first() { struct Pair {} }; func second() { struct Pair { … } }`) both take the leftmost record. Only the place of each `localTo`'s function would tell them apart, and the cross-check doesn't read it. A local type in a method of the second has no owner, and its items stay `unclassified`.

The code (`CrossCheck.primaryRecord`), the checker (`coupling-check.py crosscheck`) and the reference (`CrossCheckReferenceRun.primaryRecord`) change together. No table's row changes, only the cross-check block in the scan's report, and the Coupling fixture's items are the same.

**Erratum E13 (2026-12-18, found while preparing the M7b property tests, round 2; the owner chose option (a)): which targets `cePackage` counts.** A package can have targets with no Swift source, such as C targets. Three texts counted three things: §2.5 the imports that are scanned modules, §6.2.2 the module's `package` edges, and PRD §7.6 the modules the package declares. They differ when Swift code imports such a target. SwiftCodeMetrics is given the targets with Swift sources (`Discovery/TargetResolver.swift`), so its `cePackage` leaves a C target out. M7's edge to it is `package`, since the package declares it, and the index side counted it. Both sides hold the pair, so no item fed the difference, and `cePackage` and the instability that follows from it were `unclassified`:

```swift
.target(name: "CShim"),                             // C sources only
.target(name: "Core", dependencies: ["CShim"])      // import CShim
```

**The rule.** Both sides count the imports that are scanned targets, SwiftCodeMetrics' definition: the index side's `cePackage` is the module's `package` edges whose `to` is a target of the scan. The pairs that feed it (§6.3.1) are already those.

Notes:
- **What changes:** in a package of this shape, `cePackage` agrees, and so does instability where nothing else differs. Where a re-export explains the rest, the value is now classed: with a C target beside a re-exported `Ext`, `Core`'s `cePackage` was 1 against 3 and `unclassified`, and is now 1 against 2 and `reexport`, explained by `Core → Ext`.
- **`ceAll` still counts the edge,** on both sides, and an index-only pair to such a target still feeds it.
- **`caDirect` and `caTests` need no such condition.** Every edge starts at the module of a unit the index reads, and a unit is read only when its module is a target and its main file one of that target's sources. A C or Objective-C unit's module name is empty, so it is `otherModule` and never read: scans of a C target and of an Objective-C target that imports another hold no edge from either. A target whose Swift files are all left out by `excluded:` is still a target of the scan.
- **M7's stored edge keeps its kind.** No table's row changes, only the cross-check block in the scan's report. The Coupling fixture has no such target, and its items are the same.

The code (`CrossCheck.indexValues`), the checker (`coupling-check.py crosscheck`), the reference and the three models that derive the value change together.

**Erratum E15 (2026-12-23, issue 147): a reference in an `#if` between two types that are always compiled.** Rule 1 looks at the two types, so it explains an edge whose type is itself declared in an inactive `#if`. It missed the more common case, where only the code that names the type is: `#if !os(macOS) throw Unsupported() #endif` in a method, or a stored property in an `#if`. SCM reads the clause and the index doesn't, so the edge is on the syntax side alone, and it was `unclassified`.

- **The count.** Each stored syntax edge now has `conditionalReferences`: how many of its credited references (§2.4) are inside an `#if`, whichever clause. A reference with no position, one that several files of its type could hold, counts when it is in an `#if` in each of them that spells its name at its offset, or in each of them when none does. The column is null in rows from before store v10 and absent before scan schema 13.
- **The rule.** A syntax-only edge that no rule explains is `buildConfiguration` when it has references and every one is in an `#if`; where several edges share one key, that holds for each. It is the last rule tried, although its kind is first in the list, so no edge that had a kind gets another. A referrer or cycle takes the edge's kind, as §6.3.1 says.
- **Conditions aren't evaluated** (D7). An edge named only in the *active* clause of an `#if`, and missing from the index for another reason, reads `buildConfiguration` too. An edge the index also has is an agreement, whatever its count.
- **The item doesn't show the count**: §6.6's fields are unchanged.

The code (`CrossCheck+Edges`), the checker (`coupling-check.py`, which finds the `#if` blocks from the probe's tokens) and the reference (`CrossCheckReferenceRun+Edges`) change together.

**Erratum E16 (2026-12-28, issue 189): a local type in a local type's stored property.** Row 13 says L's owner is the type M7 credits with L's stored properties, and its step (2) takes the type around L. The two part when that type, O, is local too and L is in the initial value or the attributes of one of O's stored properties: `struct Host { func run() { struct Outer { let value: Int = { struct Held { let lamp: Lamp }; return 1 }() } } }`. A local type's stored properties lie in no record of it, O's no more than L's, so M7 credits `Host` with both. The index's edge `Host → Lamp` and the syntax edge `Held → Lamp` were `unclassified`.

- **The owner.** L then has O's own owner, found by the same steps, at any depth. In no function and no type, in a file's top-level code or a global's initial value or attributes, M7 has only the outermost local type to credit. It is then the owner of L, and of the local types nested in it, whose own stored properties had the same gap. When O has no owner for another reason (a free function, an extension of another target's type), neither has L.
- **How it is told.** L's `localTo` ends in ` = <initializer>` or ` <attributes>`, before any file and `#if`, names in backticks left out. An enum case's default value (`<default>`) keeps the enum as owner, and so does a function in the initial value: M7 credits those to O. A type's own attributes keep step (2); only a macro's could hold code, and that wasn't tried.
- **The family (row 12).** L is in O's nesting family beside its owner's, and in that of the local type whose stored property declares O, and so on.
- **Measured** on about 200 shapes in ten packages, scanned with `--index`; `coupling-check.py crosscheck` agrees on every one. The index edges still `unclassified` are of three sorts, none of them this one: an extension spelled through a typealias, two local types that share a key, and a local type that names a local type or a type beyond its owner, which row 12 doesn't reach. The syntax edges still so are of local types with no owner.
- **As before,** row 13 reads every syntax edge of L, a method's signature included, which M7 credits to L itself. So when the owner names the same type in an expression only, its edge is `localTypePlacement` and not `signatureExpression`. That now holds for the owners this erratum adds too; no such edge was found in outskirts, SwiftProjectLint or SwiftStats. (Fixed the same day by erratum E17, as was row 12's reach.)

The code (`CrossCheck+LocalTypes`), the checker and the reference (`CrossCheckReferenceRun+LocalOwners`) change together. The index's rule versions don't: stored results need no new `scan --index`.

**Erratum E17 (2026-12-28, issue 174, and two items of issue 146): what the mask must say, and how far a family reaches.** Three sorts of index-only edge had a wrong kind or none. Each is explained by a rule above whose test couldn't see what tells the case apart.

- **A mention at home and one abroad (row 11).** `struct Shelf { func take(_ kind: Any.Type = Lamp.self) {} }` in `Core`, with `extension Shelf { func light(_ lamp: Lamp) {} }` in `Ext`. SCM has no edge from either, but the row's mask is the OR of both references, so it had `ownerTarget`, `foreignTarget` and `sitePlain`, and nothing said that the plain mention was the one abroad. The edge was `unclassified`. A plain mention in an extension of the owner in another target now has its own bit, 17, and row 11 takes a mask with both placements when it has that bit and not `sitePlain`. The mention at home alone would be `signatureExpression` here, or another kind of rows 14 to 27, all later in the list than row 11.
- **What stays `unclassified`.** A plain mention at home that SCM has no edge for has `sitePlain` whatever is abroad. The rule doesn't hide it.
- **Families through several methods (row 12).** The family of a local type was its own function's type's and its owner's. In `struct Host { func a() { struct Outer { func b() { struct Leaf { func use(_ it: Host) {} } } } } }` that is `Outer`'s, though SCM's family is the outermost type's, `Host`'s. The edge `Leaf → Host` was `unclassified`. The steps now repeat from each type reached to its own function's type and owner. A key that several syntax types share leads no further, because nothing says which of them the owner is; an edge beyond such a type stays `unclassified`.
- **An owner's own mention (row 13).** The row took any edge A → B with a syntax edge L → B. But M7 credits L itself with what its functions name. When L names B in those alone, M7 has L → B, and A → B comes from A's own code: a default value, say. So when M7 has L → B too, A's edge needs a mention that a declaration of L's can hold, `sitePlain` or `siteAttributeName`; without one it is left to rows 14 to 27.
- **Why the mask isn't read otherwise.** When M7 lacks L → B, A was credited with L's mention, and it can have any form: a clause inside a default value is `siteSignature`, and a conformance through `typealias Both = A & B` leaves an `implicit` reference only. A first version of this erratum wanted the two bits always, and made such edges `unclassified`. What is left: when L names B in a function and also through such a form in its declaration, A's edge has the kind of its mask.
- **Measured.** On 12 probe packages `unclassified` type edges go from 36 to 1, whose owner shares its key with another type, and no edge becomes `unclassified`. On outskirts, SwiftMutator, SwiftProjectLint, SwiftPropertyLaws and SwiftStats no item changes its kind, of 8,829.

The mask and the rules change in the product, the checker and the reference (`CrossCheckReferenceRun`) together. The mask is stored, so the `edges:` token is `v5` (§5.5): a snapshot collected before refuses a plain `scan` of the same commit, and `scan --index` collects it again.

#### 6.3.1 Derivations across families

- **Referrer items.**
  - An index-only referrer takes the first kind, in list order, among the rules above that apply to it (1–5, 7, 12, 17) and, when its owner pair is an edge item, that edge item's kind (so rule 13 reaches a referrer through its edge item only).
  - A syntax-only referrer takes rules 1–5 on `T`, then rule 11 if its source is a group, then the kind of the syntax-only edge it comes from.
- **Module value items** (O3) are classed only when the one-sided pair items that feed the value explain the **whole** numeric difference:
  - `ceAll`: syntax − index = (syntax-only outgoing pairs) − (index-only outgoing pairs) of the module;
  - `cePackage`: the same over pairs whose `to` is a target of the scan (erratum E13);
  - `caDirect` and `caTests`: the same over incoming pairs from production or test modules;
  - `instability`: classed when its `cePackage` and `caDirect` are each equal or classed.

  The kind is the first in list order among the feeding pair items' kinds (for `instability`, among those of its `cePackage` and `caDirect` items). The item lists them in `explainedBy`. When the arithmetic doesn't hold, when no pair feeds the value, or when a feeding item is `unclassified`, the value item is `unclassified`, and its `explainedBy` is empty (spelled out 2026-12-18).
- **Cycle items** (C1, O3). Let `G` be the item's overlap group and `U` the union of the members of `G`'s cycles. The candidates are:
  - rule 6, for the item itself;
  - rules 1–5, for each member of `U`;
  - the kinds of the edge items, on either side, whose endpoints are both in `U`.

  The item is classed with the first candidate in list order, but only when all three hold, and is `unclassified` otherwise:
  1. every member of `U` that has no counterpart on the other side (no index row, or no syntax type) has a member-rule kind (1–5);
  2. no edge item inside `U` is `unclassified`;
  3. the cycles are reproduced: the SCCs of size ≥ 2 over (edges inside `U` on both sides) ∪ (index-only edges inside `U`) equal the index cycles of `G`, and over (edges on both sides) ∪ (syntax-only edges inside `U`) equal its syntax cycles, as member sets. This holds by construction unless merging USRs or syntax types under one key changed the graph, so it is waived when a member of `U` is `identityShared`.

  This is compare.md §2.3's analysis, made exact: SIP's syntax 9 ⊂ index 11 cycle is explained by the index-only edge `InteractiveTriage → ReceiverConstructionSource`, whose target is in `U` though not in the 9.

**Precedence against compare.md's tallies.** compare.py tested extension placement before cross-module. The fixed list puts `crossModule` (7) before `extensionPlacement` (11), as compare.md §6 orders them, so an edge that both crosses modules and comes from a foreign extension is `crossModule`. On SIP, some of compare.md's 10 "extension in another module" edges (`SwiftInferCore.Baseline → SwiftInferCLI.JSONArtifact`) move to `crossModule`. Same-module ones, like `FunctionSummary → Signal` via SwiftInferTemplates, stay `extensionPlacement`. The checker computes with this list (§10), and compare.md's numbers are a guide, not an expectation.

### 6.4 Values with no index counterpart

The block lists these values, fixed and in this order, as the array `noIndexCounterpart` (D3). The Markdown prints the list in one line:
- **Per function:** fan-out and its side counts, `byReceiver`, distinct base names, macro expansions, the parameter extras, global, static and singleton references.
- **Per type:** the sizes, WMC, LCOM4 and its null reasons, the `ce` split (concrete, protocol, view, namespace), `ceFamily`, `internalRefs`, external and platform name counts, unresolved and ambiguous names, `hasKnownAttachedMacro`.
- **Per module:** `ceWithReexports` and `caWithReexports`; import conditions.

### 6.5 "Not compared" reasons, in M7's order (`Model/CrossCheckNotCompared.swift`)

When one applies, the block holds no items, only the reason. The first that applies wins:

1. `predatesM7`: "the scan predates M7's index results". Defensive: a report decoded from before scan schema 9 has no `index` block shape. `report` refuses such schemas, so only a synthetic report reaches it.
2. `needsIndex`: the signals' wording (`Signals/SignalEngine.swift:127`), "needs index: `<state>`, `<reason>`", when `index` didn't run. Examples: "needs index: skipped, not requested; scan --index runs it", and "needs index: failed, …" (O11).
3. `noIndexRows`: "the index holds no production type and no module edge", when `index` ran but `types` and `moduleEdges` are both empty.
4. `indexPredatesM7b`: "the index results predate M7b (no `edges:` rule)", when `index` ran but its options hold no `edges:` rule. Defensive: §5.5's refusal stops a carry of such results, and a stored pre-M7b snapshot is never re-reported by `report`. Synthetic reports test it.

### 6.6 The JSON shape

`syntaxCoupling.crossCheck`:

```
{
  "notCompared": null | { "reason": "needsIndex", "text": "needs index: skipped, not requested; scan --index runs it" },
  "agreements": [ { "family": "modulePairs", "count": n }, … ],          // family order
  "excluded":   { "selfPairs": n, "implicitModulePairs": n },
  "counts":     [ { "kind": "buildConfiguration", "count": n }, … ],    // every kind M7b can produce, list order, zeros included, "unclassified" last
  "countsBySide": [ { "kind": …, "family": …, "side": "index" | "syntax" | null, "count": n }, … ],  // non-zero only
  "notProducedInM7b": [ "nestedFunctionCall", "localTypeConstructor", "labels", "overloadMerge", "receiverSplit", "callableValue", "unindexedSymbol" ],
  "items": [ … ],                                                        // §6.7
  "noIndexCounterpart": [ "fanOut", … ]                                  // §6.4, fixed order
}
```

When the cross-check didn't run, `agreements`, `counts`, `countsBySide` and `items` are empty arrays and `excluded` is null; `notProducedInM7b` and `noIndexCounterpart` are always present.

**Families**, one spelling everywhere (items, `agreements`, `countsBySide`) and one order (O7): `modulePairs`, `moduleValues`, `edges`, `referrers`, `cycles`, `testModules`.

**Endpoints** are `{module, typePath, typeFile, kindClass}`, plus `localTo` when exactly one syntax type holds the key and it is local, and `sharedBy: n` when `n > 1` syntax types or USRs hold it. Index endpoints are always `kindClass: "nominal"`.

**Item fields**, per (family, side). Every item has `family`, `kind` and `side`.

| Family | Side | Fields |
|---|---|---|
| `modulePairs` | `index` | `fromModule`, `toModule`, `edgeKind` (`package` / `dependency`), `references` (null for a `dependency` edge; spelled out 2026-12-17: the key was left out), `files` |
| `modulePairs` | `syntax` | `fromModule`, `toModule`, `facts`, `conditionalFacts`, `exportedFacts`, `conditions` (array), `files` |
| `moduleValues` | `null` | `module`, `value` (`ceAll`, `cePackage`, `caDirect`, `caTests`, `instability`, in that order), `syntax`, `index` (numbers; `instability` a number or null), `explainedBy` (array of `{fromModule, toModule, side}`) |
| `edges` | `index` | `from`, `to` (endpoints), `rows` (USR rows merged), `mask` (bit names), `file`, `line`, `column` (first reference) |
| `edges` | `syntax` | `from`, `to`, `kinds`, `targetClass`, `aliasOnly`, `references`, `file`, `line` (null when no reference has a position) |
| `referrers` | `index` | `to`, then `from` (endpoint) or `fromContainer` (string), `mask`, `file`, `line`, `column` |
| `referrers` | `syntax` | `to`, `from` (endpoint, possibly a group) |
| `cycles` | `index` / `syntax` | `members` (endpoints, in key order), `overlapping` (array of member arrays: the other side's cycles in the overlap group) |
| `testModules` | `syntax` | `module`, `syntaxEdges` |

### 6.7 Order and size

**Item order** (C11, O7): family order, then kind in list order, then side (`index`, `syntax`, `null`), then the item's key, then its position. The key is a list of texts compared element by element with `NFC.precedes`, `CodePointOrder` breaking ties:
- `modulePairs`: [from, to];
- `moduleValues`: [module], then the value order above;
- `edges`: [from parts, to parts]; `referrers`: [to parts, from parts or the container];
- `cycles`: the first member's parts, then the size, then every member's parts in key order (the last spelled out 2026-12-16, by Q12 of `Docs/m7b-decisions.md`: the code has sorted so since step 7);
- `testModules`: [module].

Endpoint parts are (module, typePath, typeFile, kindClass, localTo). `countsBySide` is in kind, family, side order.

**Size.** On SIP: index-only edges about 2,151; syntax-only edges about 11; referrer differences about 900; cycles about 7; modules about 30. That makes about 3,100 items at about 300 bytes, about 0.9 MB in a 64 MB scan JSON (probe-index §2). Compressed with the report (`Store/ReportCompression.swift`, raw DEFLATE), it is negligible.

### 6.8 Storage of the cross-check

It is kept only in the scan JSON, which is the stored report blob (choice 9). `report` reprints it from the blob, and the Markdown reads only it. There are no rows: every input it reads is itself stored (`syntaxType`, `syntaxTypeEdge`, `syntaxModuleEdge`, `rollupMetric`, `typeIndex`, `typeEdge`, `indexSystemModule`, `moduleEdge`, `function.usrReason`, and the blob's type records and targets), so the checker recomputes it from the store (§10). There are no roll-ups: its counts move whenever either rule changes, and a trend of them would mostly show rule changes.

A scan that builds its report from the rows it writes (§7.2) recomputes `crossCheck` from those rows through `with(index:status:)`, so a fresh report and `report`'s reprint are equal. Step 7 tests that (T10).

---

## 7. Storage: migration v7

### 7.1 Migration v7 (`Store/StoreMigrations+Coupling.swift`, registered as `"v7"`)

```
function  ADD COLUMN couplingStatus TEXT NULL,                      -- computed | throughAccessors | notApplicable
          fanOut INTEGER NULL, fanOutImplicitMember INTEGER NULL, fanOutChained INTEGER NULL,
          distinctBaseNames INTEGER NULL, macroExpansions INTEGER NULL,
          receiverSelf INTEGER NULL, receiverSuper INTEGER NULL, receiverType INTEGER NULL, receiverFree INTEGER NULL,
          receiverImplicit INTEGER NULL, receiverImplicitMember INTEGER NULL, receiverChain INTEGER NULL,
          receiverUnknown INTEGER NULL,
          defaultedParameters INTEGER NULL, variadicParameters INTEGER NULL, inoutParameters INTEGER NULL,
          closureParameters INTEGER NULL, escapingClosureParameters INTEGER NULL,
          globalRefs INTEGER NULL, mutableGlobalRefs INTEGER NULL, staticRefs INTEGER NULL,
          mutableStaticRefs INTEGER NULL, singletonRefs INTEGER NULL,
          commonCouplingNames TEXT NULL                             -- JSON {globals, mutableGlobals, statics, mutableStatics, singletons}
syntaxType(snapshotId, ordinal, module, typePath, typeFile, kindClass, localTo,
          kind, isTest, file, line,
          nom, instanceMembers, staticMembers, initialisers, computedProperties, subscripts, noa, caseCount NULL,
          wmcCognitive, wmcDecisions, wmcIsDefaults, lcom4 NULL, lcom4NullReason NULL,
          ceTotal, ceConcrete, ceProtocol, ceView, ceNamespace, ceFamily, internalRefs,
          externalNameCount, platformNameCount, caWithinModule,
          unresolvedTypeRefs, ambiguousTypeRefs,                    -- JSON arrays, sorted
          hasKnownAttachedMacro, cycle NULL,
          PK(snapshotId, ordinal),
          UNIQUE(snapshotId, module, typePath, typeFile, kindClass, localTo))
syntaxTypeEdge(snapshotId, fromOrdinal, toOrdinal, kinds, targetClass, weakOrUnowned,
          references, aliasOnly, file NULL, line NULL,
          PK(snapshotId, fromOrdinal, toOrdinal))                   -- kinds: JSON array, sorted raw values
syntaxModuleEdge(snapshotId, fromModule, toModule, facts, conditionalFacts, exportedFacts, conditions, files,
          PK(snapshotId, fromModule, toModule))                     -- conditions: JSON array, sorted
syntaxUnresolvedExtension(snapshotId, module, extendedType, file, line,
          PK(snapshotId, module, file, line, extendedType))
typeEdge(…)                                                         -- §5.4
indexSystemModule(snapshotId, module, systemModule,
          PK(snapshotId, module, systemModule))                     -- §5.4
INDEX syntaxTypeEdge(snapshotId, toOrdinal); INDEX typeEdge(snapshotId, toModule, toTypePath, toTypeFile)
```

- **Lifetime.** Every new table is `ON DELETE CASCADE` with its snapshot (`snapshotColumn`), and the migration sets `PRAGMA user_version = 7`.
- **Function columns.** The new `function` columns are null on rows written before v7 and on records with no SCM record. "Not collected" is never 0.
- **`syntaxType` ordinals** follow the identity order: the list (module, typePath, typeFile, kindClass, localTo) in `CodePointOrder`. `syntaxTypeEdge` refers to them, so the ordinal is the join key inside one snapshot only. Diff matches types by identity, never by ordinal. Cycle numbers are stored per type; the cycle's member list is rebuilt from them.
- **Module values** go into the existing `rollupMetric` rows (§8.3). There is no new table for them.
- **Which saves write what.** `syntaxType`, `syntaxTypeEdge`, `syntaxModuleEdge` and `syntaxUnresolvedExtension` are written by every scan (T0). `typeEdge` and `indexSystemModule` are written with the `index` rows and carried with them (`IndexRows`, `StoredIndex`, `IndexCarry`).

### 7.2 Rows and their model

- **New rows:** `SyntaxTypeRow`, `SyntaxTypeEdgeRow`, `SyntaxModuleEdgeRow`, `SyntaxUnresolvedExtensionRow`, `TypeEdgeRow` and `IndexSystemModuleRow` (one per file, as the store does).
- **Read and write:** `SyntaxCouplingRows` writes and reads the four syntax tables, with a `normalized(_:)` round trip, as `IndexRows` and `CoverageRows` have.
- **Stored model:** `StoredSyntaxCoupling` (`types`, `edges`, `moduleEdges`, `unresolvedExtensions`), reached as `StoredSnapshot.syntaxCoupling`. It is nil exactly when the stored report's `metrics.couplingDefinition` is nil (a pre-M7b snapshot), and present, possibly with empty lists, otherwise (C9). `StoredIndex.typeEdges` and `.systemModules` are nil exactly when the run's options hold no `edges:` rule.
- **Store API:** `SnapshotStore+Coupling.swift` holds `syntaxCoupling(id:)`.
- **Errors:** damaged enum columns (`kindClass`, `kind`, `couplingStatus`, `lcom4NullReason`, `targetClass`, a mask with reserved bits) and malformed JSON columns map to `StoreError.damagedCoupling`, never to GRDB decoding errors (M6 step 5's lesson).
- **Fresh scans:** they build `syntaxCoupling` from the rows they write, so a fresh scan and a stored one can't differ (M5's rule). Every field of the `syntaxCoupling` JSON comes from a stored column (choice 11). A test round-trips the Coupling fixture's scan through the store and compares the JSON (step 5), and step 7 repeats it with the cross-check (§6.8).

### 7.3 `StoreDowngrade.undoingVersion7`

`Tests/SwiftStatsCoreTests/Support/StoreDowngrade.swift` gains `undoingVersion7`, following the existing helpers' pattern (C8, K7):
- drops `syntaxType`, `syntaxTypeEdge`, `syntaxModuleEdge`, `syntaxUnresolvedExtension`, `typeEdge` and `indexSystemModule`, with their indexes;
- drops the 25 `function` columns (`ALTER TABLE … DROP COLUMN`, SQLite ≥ 3.35, as `undoingVersion6` does for v6's columns);
- runs `DELETE FROM grdb_migrations WHERE identifier = 'v7'`, so GRDB runs v7 again on reopen;
- leaves `user_version` to the caller, as every helper does.

`undoingVersion6` becomes `undoingVersion7 + …`, and so on down the chain. Tests:
- `newerStore` expects 7;
- a v6 → v7 test on a store written through `undoingVersion7`: old rows read back with null coupling and nil `syntaxCoupling`, and a new scan writes the rows;
- a v7 store opened by a build that knows only v6 is refused as newer (the existing test, with the number moved).

### 7.4 Version bumps

Each constant's doc comment lists every version, as today.
- **`ScanReport` 10:**
  - `syntaxCoupling` block (`types`, `typeEdges`, `typeCycles`, `moduleEdges`, `unresolvedExtensions`, `crossCheck`);
  - `records[].coupling`;
  - `metrics.couplingDefinition`, `.platformTable`, `.swiftSyntax`;
  - `index.typeEdges`, `index.systemModules`;
  - `rollups[].coupling`.
- **Store v7.**
- **`SnapshotDiffReport` 5:** the `types` block, the new per-function metric names and their directions, and the new roll-up names (§8).
- **Unchanged:**
  - `SnapshotReport` stays 6. "It has its own `schemaVersion`; the scan report inside keeps its own" (`Report/SnapshotReport.swift:6-7`), and its own fields don't change (default 15 as written; K10).
  - `TopReport` stays 5 (no new sort, D9), and `TrendReport` stays 1 (new metric names only).

### 7.5 Code that copies by hand

- **`FunctionRow`** (`Store/FunctionRow+Columns.swift`, coding keys at v4) gains `coupling: StoredFunctionCoupling?`. It is decoded in a new `Store/FunctionRow+Coupling.swift` from a second keyed container (`CouplingColumns`: the 25 v7 names). The group comes back only when `couplingStatus` holds a value, which is the v3 groups' rule. It is encoded the same way. Diff reads it (§8.1). `FunctionRow+Columns.swift` stays under 400 lines because the v7 keys live in the new file.
- **`ScanReport.replacing(…)`** (private, `Scan/ScanReport.swift`) copies `syntaxCoupling` beside `build`, `index` and `deadCode`. `with(index:status:)` then sets `report.syntaxCoupling = syntaxCoupling.with(crossCheck: CrossCheck.make(…))`. To stay under 400 lines (the file is at 291), the `with(…)` attach methods move to `Scan/ScanReport+Attach.swift` in step 1, as a pure move.
- **`FunctionRecord.replacingKeys(key:parentKey:)`** (`Model/FunctionRecord+Keys.swift`) copies `coupling` beside `complexity`, `effect`, `typePath` and `typeFile`. Today `KeyCollisions.resolve` runs before the join, so nothing is lost either way. The copy is there so that a later reordering can't drop it, and a test pins it.
- **Report compression** is unchanged (raw DEFLATE). The stored blob grows by about 4 MB of per-record `coupling` on SIP (13.6k records × about 300 bytes), about 2 MB of `syntaxCoupling` (about 2,600 types and 2,049 edges), and about 0.9 MB of cross-check. Step 5 records SIP's blob size before and after, compressed and not.

---

## 8. Diff, report, top, trend and Markdown (D2, D9, D11)

### 8.1 Per-function metrics in `diff`

`Diff/FunctionMetrics.values(of:findings:measured:)` gains these names, each present when the row's `coupling` holds a value:
- `fanOut`, `fanOutImplicitMember`, `fanOutChained`, `distinctBaseNames`, `macroExpansions`;
- `defaultedParameters`, `variadicParameters`, `inoutParameters`, `closureParameters`, `escapingClosureParameters`;
- `globalRefs`, `mutableGlobalRefs`, `staticRefs`, `mutableStaticRefs`, `singletonRefs`.

The `byReceiver` split isn't diffed. It breaks down every call site, so Σ byReceiver = `fanOut` + `fanOutImplicitMember` + `fanOutChained` (K1); its parts add no reading the three counts don't give. A metric with a value on one side only isn't a delta, as for the existing metrics.

Directions (`Diff/MetricDirection.swift`'s `lowerPaths`):
- **Lower is better:** `fanOut` (the headline collaborators); the five parameter extras, since PRD §6.6 makes parameters lower-is-better and these count kinds of parameter (K6); `mutableGlobalRefs`, `mutableStaticRefs`, `singletonRefs`.
- **Neutral:** `fanOutImplicitMember` and `fanOutChained` (Spec §8.1: chained calls name no new collaborator, and implicit-member calls are counted apart for the same reason; O1); `distinctBaseNames`; `macroExpansions`; `globalRefs` and `staticRefs` (reads of immutable state).

The doc comment's list gains them.

### 8.2 The per-type block (`SnapshotDiffReport.types`, schema 5)

`Diff/TypePairing.swift` pairs `StoredSyntaxCoupling.types` across the two snapshots by the full identity key (§3.6). Identities are unique within a snapshot, so pairing is one to one; an identity on one side only is `added` or `removed`.

`Diff/TypeMetrics.swift` gives each pair its deltas:

| Metric | Direction |
|---|---|
| `nom` | lower |
| `wmcCognitive` | lower |
| `wmcDecisions` | lower |
| `lcom4` | lower |
| `ceTotal` | lower |
| `inCycle` (0/1) | lower |
| `caWithinModule` | neutral |
| `ceFamily` | neutral |
| `noa` | neutral |
| `unresolvedTypeRefs` (count) | neutral |

A null on either side is no delta. A change of `lcom4NullReason`, or of `lcom4` between null and a value, is a fact (`lcom4: no_state_use → 2`), never "worse". `kind` changes are facts. Cycle numbers aren't diffed, because they renumber. Edges, import pairs and cycles diff only through `ceTotal`, `caWithinModule`, `inCycle` and the roll-up counts.

`Diff/TypeDelta.swift` holds:

```
{ "identity": {module, typePath, typeFile, kindClass, localTo}, "status": "added" | "removed" | "changed",
  "metrics": [MetricDelta…], "facts": [String…] }
```

Unchanged pairs are left out. Deltas are listed in identity order (`CodePointOrder`). `SnapshotDiffReport.isEmpty` includes `types`.

**When the block is empty** (O9, D10). The block is filled only when `swiftstats` compares and both snapshots hold `syntaxCoupling`.
- When `swiftstats` isn't compared, the block is empty and the diff's existing collector reason stands ("not compared: different builds", "different options"). If a snapshot also has no `syntaxCoupling`, that reason gains "; the `<older|newer>` snapshot predates M7b". Every pre-M7b snapshot is another build, so this is where D10's words appear.
- When `swiftstats` compares and a side has no `syntaxCoupling` (possible only for synthetic snapshots), the warning is `per-type coupling not compared: the <older|newer> snapshot predates M7b`.

`MarkdownDiff` (`Diff/MarkdownDiff+Types.swift`) prints a "Types" table after the functions: identity (by §8.5's name format), status, deltas with arrows, facts; at most `MarkdownList.limit` (50) rows, then "(first 50 of N; the JSON lists all)".

### 8.3 Roll-ups (`Model/CouplingRollup.swift`; `Rollup.coupling`)

`RollupBuilder` (`Types/RollupBuilder.swift`) builds them at scan time for module and project scope, over the population the existing complexity distributions use. Three groups:
- **Module** (step 4), module scope only, nil at project scope: `ceAll`, `cePackage`, `ceWithReexports`, `caDirect`, `caWithReexports`, `caTests`; `instability` (`Double?`); `importPairs`.
- **Functions** (step 8a): `fanOut`, `fanOutImplicitMember`, `fanOutChained` as `Distribution`s over records with status `computed`; `mutableGlobalUsers`, `mutableStaticUsers`, `singletonUsers`, the records with a non-zero count.
- **Types** (step 8a), over production nominal types of the scope (extension groups excluded): `wmc`, `ce`, `caWithinModule` as `Distribution`s of `wmcCognitive`, `ceTotal` and `caWithinModule`; `lcom4AboveOne`; `lcom4Null` as an array of `{reason, count}` in §2.3's reason order (O4); `typeEdges`, `typeCycles`, `typesInCycles`, `unresolvedExtensions`.

`RollupMetrics` flattens them (`coupling.fanOut.median`, `coupling.module.instability`, `coupling.lcom4Null.no_state_use`, …) into `rollupMetric` rows, collector `swiftstats`, so they diff and trend without new code.

Directions:
- **Lower is better:** the size fields (`total`, `min`, `median`, `p90`, `max`) of `coupling.fanOut`, `coupling.wmc` and `coupling.ce`; `coupling.mutableGlobalUsers`, `coupling.mutableStaticUsers`, `coupling.singletonUsers`; `coupling.lcom4AboveOne`; `coupling.typeCycles`, `coupling.typesInCycles`.
- **Neutral:** everything else, including `coupling.fanOutImplicitMember.*` and `coupling.fanOutChained.*` (§8.1), `coupling.module.*` (Ce, Ca and I describe structure; they aren't a score), `coupling.caWithinModule.*`, `coupling.lcom4Null.*`, `coupling.typeEdges` and `coupling.unresolvedExtensions`.

`MetricDirection.of` gains a depth-3 rule for `coupling.<distribution>.<size>`, beside the depth-2 `lowerDistributions` rule, and the `lowerPaths` entries.

### 8.4 `trend`

`trend` gets the new roll-up names, module values per module included (`swiftstats trend coupling.module.instability --module <target>`). That is D2's "module values as module-scope roll-ups". `TrendReport` stays at schema 1. Breaks happen where `swiftstats` changes identity or options (the existing rule), which now includes the platform table option (§4). Snapshots before M7b have no `coupling.*` rows; their points are absent, which is what `trend` already shows for any metric a snapshot lacks. No footnote is added (O11).

### 8.5 Markdown

**Type names** everywhere below use M7's format, `` `module::typePath` `` with ` (file)` when file-scoped (`Report/MarkdownIndex+Coupling.swift`'s `name(_:)`, made internal and moved to `Report/MarkdownTypeName.swift` in step 8b). An extension group reads `` `module::typePath` (extension group) `` (O10). Every list stops at `MarkdownList.limit` (50) with "(first 50 of N; the JSON lists all)".

**`## Coupling (T0)`** (`Report/MarkdownCoupling.swift`) goes after "Findings by kind" and before "Side effects" (`Report/MarkdownReport.swift:37-38`). It reads only `syntaxCoupling`, `metrics` and the roll-ups (stored facts). Its type lists cover production nominal types (O10).
- **First line:** `SwiftCodeMetrics: coupling <couplingDefinition>, platform table <platformTable>, swift-syntax <swiftSyntax>`, plus the missing-table sentence when `platformTable` is `missing`.
- **Modules:** one table, production targets then test targets, each in name order. Columns: module, Ce (all), Ce (package), Ca, Ca (tests), I (two decimals, `—` when nil). Under it, one line per syntax module pair that only conditional imports make: "conditional: `A → B` (`os(Linux)`)".
- **Type cycles (syntax):** each cycle's number, size and members by name. Otherwise "No type cycles in the syntax graph."
- **Most coupled types:** the top 10 by `ceTotal`, ties broken by identity order. Columns: type, ce, concrete / protocol / view / namespace, Ca (module).
- **Heaviest types:** the top 10 by `wmcCognitive`. Columns: type, WMC (cognitive), WMC (decisions), NOM.
- **Types with LCOM4 > 1:** type, LCOM4, NOM, stored properties (`noa`). Otherwise "Every type with state is cohesive (LCOM4 ≤ 1)." Then one line counting the null reasons.
- **One totals line:** type edges, unresolved type names (distinct), ambiguous names, unresolved extensions.

There is no per-function table (D11).

**Under `## Build and index`**, a `### Syntax and index` subsection (`Report/MarkdownIndex+CrossCheck.swift`) is **always the section's last part** (O5). Today `MarkdownIndex.render` returns "Not collected: …" when both `build` and `index` are nil (`Report/MarkdownIndex.swift:37`), and `### Coupling` prints only inside `if let report = scan.index` (`:51`). Step 8b changes `render` so that, in both branches, the cross-check subsection is appended after what it prints today. A T0 report therefore shows "Not collected: …" and then the subsection with the `needsIndex` text.
- **Not compared:** the reason text alone (§6.5).
- **Compared:**
  - one line of agreements per family;
  - a table of counts with rows **kind × side** (only non-zero), in list order, and columns group, meaning, family, count. The table has no total row or column across families, since a same-module edge and its referrer are one difference seen twice (O6);
  - a line under the table: "Groups A–C are differences of definition; group D (resolution and visibility) is where the two readings disagree about the code";
  - per non-zero kind, up to 3 examples (`from → to` with `file:line`, or the module pair, or the cycle's first three members);
  - `unclassified` items, up to 50, else "No difference is unclassified.";
  - the one-line list of values with no index counterpart (§6.4).

### 8.6 JSON and `top`

Report JSON (6) embeds the scan, and so carries everything. `top` is unchanged: no new sort (D9). No signal reads the new values (D9). `report`'s own payload fields are unchanged.

---

## 9. Tests

Unit tests never run real tools: no `swift build` and no libIndexStore. SCM runs in process, which is how complexity is tested today, so it is no "real tool". Index-side tests use the `IndexStoreSource` seam with recorded reader output, as M7's do. Every SwiftLint rule stays on. Identifiers have at least three characters, files stay under 400 lines, and no committed Swift contains `.fixedSeed(` or `unicodeScalar(in:`.

SCM's result types have no public initialisers, so tests reach mapper rules no real parse produces (T13) in two ways: mappers take raw strings and plain values (`FunctionCouplingMapper.map(status: String, …)`), and `CrossCheckFacts` and `SyntaxCouplingBuilder` inputs can be built from SCM values decoded from JSON (`TypeResult` and `ModuleAnalysis` are `Codable`), from small hand-written JSON files under `Tests/Fixtures/Coupling/Synthetic/`.

### 9.1 The Coupling fixture (`Tests/Fixtures/Coupling`, manifest `CouplingFixture`)

Swift Testing, macOS 14 (for `@Observable`), no remote dependency. Every M7b case is in it from step 2a, and its differences are confirmed before the recording is committed, so later steps never re-record (M7's lesson). It is a new fixture, not an addition to `Tests/Fixtures/Index`: re-recording that one would move every M7 recording and count.

**Targets.**
- `CouplingCore` (library), at most 14 files, so `Index/Sources/IndexCore` (15 files) stays the corpus's largest target and `TargetOrderGen.keyCount = 16` holds (T3).
- `coupling-base` (C99 `coupling_base`, library) with `public struct BaseToken`. `CouplingCore` has `@_exported import coupling_base`.
- `CouplingUI` (library, `import SwiftUI`, `import CouplingCore` only). It uses `BaseToken` through the re-export without importing `coupling_base`. It holds two `View` structs, an `@Observable final class Model`, and `Dashboard`, which names both views.
- `CouplingExt` (library, `import CouplingCore`), extending `CouplingCore` types.
- `coupling-tool` (executable, top-level code).
- `CouplingPlugin` (a build-tool plugin, `import PackagePlugin`) with two helper types, one naming the other.
- `CouplingCoreTests` (tests, `import CouplingCore`) with two test helper types that name each other.

**Kinds** (T1). Each row is a case, the kind it must produce, and the expected family and side. `CrossCheckTests` asserts this table's exact kind set on the fixture's T1 scan; kinds the fixture can't reach are tested on hand-built facts.

| Kind | Case | Family / side |
|---|---|---|
| `buildConfiguration` | `#if COUPLING_FLAG struct Flagged { let ledger: Ledger } #endif` (never defined) | edges / syntax; referrers / syntax |
| `buildConfiguration` | `#if canImport(Glibc) import Glibc #endif` (inactive on macOS), in `coupling-tool` (erratum E3) | modulePairs / syntax |
| `pluginTarget` | `PluginHelper` naming `PluginConfig` in `CouplingPlugin`; its `import PackagePlugin` | edges / syntax; modulePairs / syntax |
| `noIndexValue` | not reachable from a type: compare.md's cases are function records | hand-built facts |
| `noSyntaxValue` | not reachable: needs a type SwiftStats records and SCM doesn't | hand-built facts |
| `identityShared` | two local `Probe` types in the two branches of one function of `Locals`, which SCM counts as one (until 2026-12-27 also the two `Collector`s in two functions, now `nestingFamily` and `localTypePlacement`) | edges / index; referrers / index |
| `crossModuleCycle` | `extension Ledger` in `CouplingExt` naming `Auditor`, and `Auditor` holding a `Ledger` | cycles / index |
| `crossModule` | `Auditor → Ledger` | edges / index; referrers / index |
| `systemModule` | `import Foundation`; `#if canImport(Darwin) import Darwin #endif` (active) | modulePairs / syntax |
| `systemModule` | the `ceAll` of `CouplingCore`, fed by those pairs | moduleValues |
| `reexport` | `CouplingUI → coupling-base` through the re-export, no importing file | modulePairs / index; moduleValues |
| `testScope` | `CouplingCoreTests`' helper types | testModules |
| `extensionPlacement` | `extension Array where Element == Ledger { func totals() -> Int }` in `CouplingCore` | edges / syntax; referrers / syntax |
| `extensionPlacement` | `extension Ledger` in `CouplingExt` naming `CouplingCore.Shop` (all references from another target) | edges / index |
| `nestingFamily` | `Outer.InnerA` and `Outer.InnerB` naming each other | edges / index |
| `localTypePlacement` | the local `Collector`s' stored properties `let ledger: Ledger` and `var ledgers: [Ledger]`, which M7 counts from `Locals`' functions (erratum E5, step m7b-11); since 2026-12-27 the two `Collector`s' own edges too | edges / index and syntax; referrers / index and syntax |
| `qualifierReference` | `Checkout` naming only `Shop.Item`; `CheckoutTwo` naming `Shop.Item` and calling a member of a `Shop` it never names (C2) | edges / index |
| `signatureExpression` | `func open(policy: Policy = Defaults.policy)` naming `Defaults` only there; `extension Holder<Badge> { func label() }` naming `Badge` only in the extension's generic arguments (erratum E4) | edges / index |
| `attributeName` | `Receipt` naming the result builder `LineBuilder` only as `@LineBuilder`, `Teller` the global actor `DeskActor` only as `@DeskActor`, and `Dial` the property wrapper `Clamped` only on a local variable; `Gauge`, with `@Clamped` on a stored property, agrees and gives no item (erratum E10) | edges / index; referrers / index |
| `ownerlessReferrer` | the free function `func makeLedger() -> Ledger` | referrers / index |
| `inferredReceiver` | `Report` doing `let ledger = makeLedger(); _ = ledger.total`, never naming `Ledger` | edges / index |
| `implicitMemberCase` | `Engine` calling `gearbox.select(.fast)` and `switch gear { case .slow: … }`, never naming `Mode` | edges / index |
| `typealiasExpansion` | `Registry.Store = Ledger`, and `Archive` holding a `Registry.Store` | edges / syntax |
| `implicitOnly` | `Flag: ExpressibleByBooleanLiteral`; `Settings` calling `toggle.set(true)` with `Toggle.set(_: Flag)`, never naming `Flag` | edges / index |

**Values** (T4). Counts are distinct wherever a swapped mapping could hide:
- `CouplingCore.Receivers.calls()`: receiver kinds with distinct counts 1 to 8 (self 1, super 2, type 3, free 4, implicit 5, implicit member 6, chain 7, unknown 8), and one `#fileID` for `macroExpansions`. Its expected `fanOut`, `fanOutImplicitMember`, `fanOutChained` and `distinctBaseNames` are worked out by hand from Spec §8.1 in the test.
- `Parameters.configure(…)`: defaulted 1, variadic 2 (Swift allows several variadic parameters in one list, SE-0284), `inout` 3, closure 5 of which `@escaping` 4, each parameter in one class only.
- `SharedState.touch()`: the exclusive classes 1 to 5 (one immutable global, two mutable globals, three immutable statics, four mutable statics, five module singletons), so the stored lists read globals 3, mutableGlobals 2, statics 10, mutableStatics 4, singletons 5 (erratum E1).
- A subscript with explicit `get`/`set` (`throughAccessors`) and a shorthand subscript; a property initialiser with a closure (SCM-only record, skipped).
- `CouplingUI.Dashboard`: `ceConcrete` 4, `ceProtocol` 3, `ceView` 2 (the two views), `ceNamespace` 1 (a case-less enum), all in `CouplingUI`; its five size fields pairwise distinct (asserted by the test, values written in step 2a).
- `CouplingUI.Model` (`@Observable`): `hasKnownAttachedMacro`.
- LCOM4: 2 (two unrelated property groups), 1, and each null reason (a protocol `not_applicable_kind`; a struct without stored properties `no_stored_properties`; one member `fewer_than_two_members`; members touching no state `no_state_use`). An enum with `caseCount` 3.
- Cycles: two 2-type cycles (`Ping ↔ Pong`, `Tick ↔ Tock`, for the numbering tie-break, T13) and a 3-type cycle closed through an extension member.

**Identity and joins.**
- A file with a BOM whose line 1 is `struct BOMType { func lineOne() -> Shop.Item { Shop.Item() } }; extension BOMType: Equatable {}`: a type, a function, an extension and a qualifier site on line 1 (C12, T5).
- `extension Box where Element: Equatable, {` (the C3 key drift), inside `#if compiler(>=99.0)` (erratum E2).
- Two local `Collector`s in two functions (above) and one function with `if … { struct Probe {…} } else { struct Probe {…} }`: one SCM type, a primary record and a variant (C5).
- `extension String { … }` and `extension Swift.String { struct Tag {} }` in `CouplingCore`: one group, and a type nested in it (K4, C7). `extension CouplingCore.Ledger { struct Note {} }` in `CouplingExt`: a type nested in an extension of another module's type.
- `#if COUPLING_NEVER extension Ledger.Missing {} #endif`: an unresolved extension (`Ledger` is a module type with no nested `Missing`; T1).
- A file-scoped `private struct` (`typeFile`).
- An extension of `Array` in `CouplingCore` and another in `CouplingUI` (two groups, one per module).

The fixture's expected coupling warnings are none. Each warning text of §3.7 is tested on synthetic inputs.

**`PlatformTable.json`:** the trimmed table of §1.4 (`sdkVersion: "fixture"`; `String`, `Int`, `Bool`, `Array`, `View`, `Equatable`, `Hashable`, `Sendable`, `Error`, `print`).

**Recordings** (`Scripts/record-coupling-fixture.sh <work dir outside the repository>`) follow M7's `record-index-fixture.sh` steps 1–3 and 9:
1. copy the working-tree files (`git ls-files --cached --others --exclude-standard`) into the work dir;
2. build with M7's exact §1.4 T1 command;
3. run `python3 -I -B Scripts/index-check.py dump …`;
4. write `Tests/Fixtures/Coupling/Recorded/index/{describe.json, reader.json, toolchain.txt, build.stdout, build.stderr}`, with the work dir, scratch and toolchain paths tokenised (`@ROOT@`, `@BUILD@`, `@TOOLCHAIN@`) (T2).

M7's staleness test pattern covers them: every recorded file hash must equal the fixture's bytes.

**Before the recording is committed** (T1), step 2a runs, in scratch, the research scripts (`m7b-research/compare/`, with the probe-syntax SCM runner) over the fixture's T1 scan by the `c281da7` build and the fresh `reader.json`. The step report lists, per row of the kinds table, the difference compare.py found. A row with none is a fixture bug, fixed before committing.

**Harness** (T2). `Tests/SwiftStatsCoreTests/Support/` gains a `RecordedFixture` value (`.index`, `.coupling`). `BuildFixture`, `IndexFixtureScan` and `FakeToolchain.recordedBuild()` take it, `.index` by default, so M7's tests are untouched. `CouplingFixtureScan` scans the Coupling fixture at T0 and at T1 over its recording. Step 2a tests that its `index` run succeeds with M7's code.

**Census** (T3). `SourceCorpus` takes every `.swift` file under `Tests/Fixtures/`, so the new files move pinned counts: `TriviaEditGenTests`' corpus count and bytes (`:83-84`), `DeclarationGenTests`' target count, `fileScopedSites` and `headerFiles`, and every corpus generator's 1,000-draw census, with the antecedent arithmetic behind run counts. Step 2a updates them and `Docs/pbt-results.md`, and runs the PBT suites at scale 1 and at `SWIFTSTATS_PBT_SCALE=100` before it is accepted. The BOM and `where`-comma files also reach every `FunctionIdentityPBT` property there.

**Erratum (2026-12-09, step 2a and its review).** The fixture as built differs from the words above in four places. Each is a departure in step 2a's notes (`m7b-notes/m7b-02a.md`, "Departures from the design"), with its evidence, and the lines above now say what the fixture holds. Steps 3 and 7, the checker and the PBT reference implementation read these facts, not the original words.
- **E1. `SharedState.touch()`'s counts.** SwiftCodeMetrics' lists are supersets (`CouplingTally`: globals ⊇ mutable globals; statics ⊇ mutable statics and module singletons), so "globals 1, mutable globals 2" can't exist. The fixture makes the exclusive classes 1 to 5. The stored lists read globals 3, mutableGlobals 2, statics 10, mutableStatics 4, singletons 5 (step 2a's `r2/syntax.json`), still pairwise distinct. `FunctionCouplingTests` expects these.
- **E2. The `where`-comma extension is inside `#if compiler(>=99.0)`.** Swift 6.4.2 rejects a `where` clause ending in a comma ("expected type"), also inside `#if COUPLING_NEVER`, whose body the compiler parses. It accepts it inside `#if compiler(>=99.0)`, whose body it doesn't parse. SwiftSyntax still parses it, so the C3 drift is exercised: SwiftStats' key drops the comma, SwiftCodeMetrics' keeps it, and the index gives the record `inactiveIfBranch`.
- **E3. `#if canImport(Glibc) import Glibc` is in `coupling-tool`, not `CouplingCore`.** In `CouplingCore` it would make §6.3.1 class `CouplingCore`'s `ceAll` item `buildConfiguration` (rule 1 precedes rule 8), not the `systemModule` the table asks for. In `coupling-tool` it still gives the `buildConfiguration` module pair, and `coupling-tool`'s `ceAll` item is `buildConfiguration`.
- **E4. The extension-head case is `extension Holder<Badge>`.** `extension Wrapper where Payload == Token` stays in the fixture, but SwiftCodeMetrics records a `constraint` edge `Wrapper → Token`, so it gives no index-only item. `Badge` is named only in `extension Holder<Badge>`'s generic arguments: SwiftCodeMetrics records no edge, and the index-only `Holder → Badge` has the extension-head site.
- **E5. Decided 2026-12-10 and landed in step m7b-11: `localTypePlacement`, a 27th listed kind (§6.3 row 13, group C).** The owner chose the recommended rule below with the kind named here (decisions.md, "Decided 2026-12-10, during the build"); the code (`CrossCheck+LocalTypes.swift`), the checker (`coupling-check.py crosscheck`, reading 89) and the reference (`CrossCheckReferenceRun+Edges.swift`) implement it together, at row 13, after `nestingFamily` and before `qualifierReference`. Step 11's review (finding 1) widened "belongs to A" to the type M7 credits, row 13's owner: as first built, a local type in a nested function, in a local type's method or in a stored property's initial value had no owner, though M7 credits its enclosing type (probe packages in `m7b-done/s11/rev-rule/` and `rev-fix/`). The audit after it (findings 1 and 5) found one more case: a local type in an extension's static stored property's initial value, directly or in a function nested there, had no owner, though M7 credits the extended type; row 13's step (4) now takes the type the extension names in its own module (probe 4 in `m7b-done/s11/audit-fix/`). An extension of another module's type stays without an owner, though M7 credits that type. The owner confirmed the widened owner, all four steps that give one, on 2026-12-10, after PR 34 merged (`Docs/m7b-decisions.md`, "Decided 2026-12-10, after the merge"). The audit also made the checker compare type records by value (finding 4, reading 103) and made each owner step's census label count only when that step gave the owner (finding 3). On the fixture it classes `Locals → Ledger` and its referrer, so the fixture's `unclassified` count is 0; it moves no item on SwiftInferProperties, swift-collections or swift-argument-parser, which have no local type with a syntax edge (`m7b-notes/m7b-11.md`). The text below is the erratum as first written. Was: **Open: an index-only edge §6.3 doesn't class, `CouplingCore.Locals → CouplingCore.Ledger`.** Not decided; see step 2a's notes, "Review", finding 1. The local `Collector`s' stored properties `let ledger: Ledger` (`Locals.swift:7:25`) and `var ledgers: [Ledger]` (`:15:27`) lie in no record of the local type, so M7 counts them from the enclosing function's record, owner `Locals`. The edge also holds `getter:total` and `total` at `:9:55`, in `first()`'s own body, outside the local type. Its mask would be `sameTarget`, `ownerTarget`, `edge`, `implicit`, `typeMention`, `sitePlain` and `member`, which no rule 1–25 matches, so it and the index-only referrer `Locals` of `Ledger` (§6.3.1) are `unclassified`, and step 7's kind-set assertion on the fixture fails. On the probed packages compare.py found no such edge (no index-only "explicit type mention: other" and no syntax-only unclassified edge on SIP, coll or SPL). The recommended rule needs no new stored fact, so steps 5 and 6a are unaffected: an index-only edge A → B is explained when a syntax edge L → B exists, by full identity before §6.2's merge, from a local type L whose `localTo` record belongs to A. Member bits don't matter, as in rule 13. Rule 12 already reads the same `localTo` fact. The open question is its kind. A 27th listed kind (group C, for example `localTypePlacement`: "a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type") changes D6's fixed list, so it is the user's choice, as `noSyntaxValue` was. The twin on the syntax side, a syntax-only edge from a local type whose key isn't shared, is also unclassified today. The fixture doesn't reach it, because its `Collector`s share a key (rule 5). The alternative, a mask bit for "a mention inside a local type and outside its records" (reserved bit 6), would have to be in §5.2 and §7.2 before step 5.

### 9.2 Example tests (new files under `Tests/SwiftStatsCoreTests/`)

- **`SyntaxWalkTests`** (step 2b): SCM's own `ModuleAnalysis` and `PackageAnalysis`, encoded with `.sortedKeys`, are byte-identical when `parsedByTarget` is shuffled, between `.parallel` and `.serial`, and between the slim and full package pass; the per-file counts sum to each module's records (T6).
- **`ModuleNamesTests`** (step 1): the dashed mapping, non-package names kept, a clash warned and the first in `CodePointOrder` kept.
- **`PlatformTableLocatorTests`** (step 1): each layout found through `.candidates` over temporary directories, and the order of candidates; a missing table gives `missing` and the exact warning, with no trap; `.located` under `swift test` finds a non-`missing` table.
- **`SwiftStatsOptionTests`** (step 1): a stored snapshot's `swiftstats` options end with `coupling platform table: fixture` (T9).
- **`SyntaxRecordJoinTests`** (step 2b): every AllKinds and Coupling record's `ComplexityScores` equals `functionMetrics`'s; the BOM record joins; the warnings' texts are unchanged.
- **`FunctionCouplingTests`** (step 3): every column on the hand-checked records of §9.1 (distinct counts); Σ byReceiver = `fanOut` + `fanOutImplicitMember` + `fanOutChained` on every computed record; subscript placement (`throughAccessors`, the accessor's extras null); `parameterCount` equality on both fixtures; null rules per status; the status mapping's raw values, `needs_module_pass` and an unknown value; the receiver mapping pinned through `ReceiverKind.allCases`; `replacingKeys` keeps `coupling`.
- **`SyntaxTypeJoinTests`** (step 4): nominal joins; same-key variants (`Probe`) with a primary and no warning; extension facts by position; one group for `String` and `Swift.String`; `String.Tag` and `Ledger.Note` joined by expected path; local types through `localTo`; the two `Collector`s with distinct identities; key equality with the `where`-comma exception (§3.8); each §3.7 warning on synthetic JSON inputs.
- **`SyntaxTypeValuesTests`** (step 4): each LCOM4 case and null reason; `Dashboard`'s distinct `ce` split and sizes; `ceTotal` = the four classes' sum = stored out-edges, and `caWithinModule` = distinct stored in-edge sources, with the dropped-edge count 0; `hasKnownAttachedMacro`; the unresolved extension `Ledger.Missing`; cycle numbering, including the two 2-cycles' tie-break by first member.
- **`TypeReferenceAttributionTests`** (step 4): `aliasOnly` on `Archive → Ledger`; `Self` not an alias; the first position; a declaration reference in an extension in another file placed in that file; an offset two candidate ranges hold left without a position (synthetic).
- **`ModuleCouplingTests`** (step 4): module values per target in the roll-ups; import pairs from `ImportFact` with fact, conditional and exported counts; `CouplingCore → coupling-base` stored with the target name and SCM's fact holding `coupling_base`; self and implicit pairs stored.
- **`TypeEdgeMaskTests`** (step 6a), on `Recorded/index/reader.json` through `RecordedIndexSource`: each bit on its hand-picked pair; site classes (qualifier `A.B` against `A.f()`, default argument, extension head); the BOM line-1 qualifier's `siteQualifier` bit; no site-not-found warning; the per-USR invariants of §5.1, including the two `Collector` USRs; the M7 Index fixture's existing expectations unchanged; system modules (`Foundation`, `Darwin`) for `CouplingCore`.
- **`IndexCarryEdgesTests`** (step 6b): a held run without `edges:` is refused with the new wording; with it, the run carries and the `typeEdge` and `indexSystemModule` rows are equal; presence follows the option, not row counts.
- **`CrossCheckTests`** (step 7):
  - **kinds:** on the Coupling fixture's T1 scan, the kind set equals §9.1's table and `unclassified` is 0;
  - **per-kind rules:** hand-built `CrossCheckFacts` for each rule, including `noIndexValue` and `noSyntaxValue`, and for each precedence pair: cross-module before extension placement; `crossModuleCycle` before `crossModule` for a cycle; family before qualifier; a group source past rules 1–5 to rule 11 (C4); qualifier plus member as qualifier (C2); a system module under `canImport` as `systemModule` (C10);
  - **derivations:** a module value explained in full, one explained in part (`unclassified`); a cycle inside a larger one explained through `U` (C1); a cycle whose edges are unclassified;
  - **not compared:** each of the four reasons, on synthetic reports;
  - **JSON:** item order, field sets per (family, side), `counts` as an array with every producible kind, `notProducedInM7b`;
  - **fresh against stored** (T10): a fresh T1 report's JSON equals `report`'s reprint from the store, and a carried scan's equals a fresh one's.
- **`SyntaxCouplingStoreTests`** (step 5): v7 round trip; damaged enums and JSON mapped to `damagedCoupling`; the downgrade chain; presence by `couplingDefinition` with zero rows (a package with no types and no imports).
- **`TypeDiffTests`** (step 8a), on in-memory pairs of `StoredSyntaxCoupling` (T15; `Tests/Fixtures/Diff` holds M7's recordings and isn't edited): pairing, deltas and directions, facts, the "predates M7b" texts in both cases of §8.2, `isEmpty`.
- **`CouplingRollupTests`** (step 4 for the module group, 8a for the rest): distributions, module values per module, the directions table, `lcom4Null` as an array.
- **`MarkdownCouplingTests`** (step 8b): both sections on the fixture (golden text `Tests/Fixtures/Coupling.golden.md`); the missing-table line; a T0 report's "Not collected: …" followed by the `needsIndex` text (O5); lists capped at 50.

### 9.3 The AllKinds golden

`Tests/Fixtures/AllKinds.golden.json` is regenerated where a step changes the scan JSON, and its diff is read by hand against that step's list (T9). Any other change fails the reading.

| Step | The diff shows only |
|---|---|
| 1 | `schemaVersion` 10; `metrics.couplingDefinition`, `.platformTable`, `.swiftSyntax` |
| 2a, 2b | nothing (complexity unchanged) |
| 3 | each record's `coupling` |
| 4 | `syntaxCoupling` (its `crossCheck` reading the placeholder `notBuilt`); each module roll-up's `coupling.module`; any §3.7 warnings, expected none |
| 7 | `crossCheck` reading `needsIndex` ("needs index: skipped, not requested; scan --index runs it"), with `notProducedInM7b` and `noIndexCounterpart` |
| 8a | each roll-up's function and type `coupling` groups |

No step may change a `complexity` block.

### 9.4 Property-based tests (`Tests/SwiftStatsCoreTests/PBT/`, per `Docs/pbt-design.md`)

Each suite is `<Subject>PBT`, with display name `"<Subject>: properties"`, tagged `.pbt`. Each property has the doc-comment template (Invariant / Why it holds / Why it might not / Oracle / Tier), calls `propertyCheck` once, calls the subject in its body, and gives 2–3 named examples. Oracles are named from `pbt-design.md`'s list (reference, round trip, metamorphic, model, postconditions, checker; K15). Run counts come from `PBTBudget.runs`, with `timeLimit`, and antecedents are tallied with `AntecedentTally`. No seed is committed. A finite domain is walked with `@Test(arguments:)`, not sampled (pbt-design:84).

| Suite and property | Invariant | Oracle | Input |
|---|---|---|---|
| `SyntaxCouplingPBT.triviaLeavesCouplingAlone` | trivia-only edits (comments, whitespace, line breaks) leave every per-function, per-type and per-module value, edge and cycle unchanged, records matched by key; **positions are left out**: `file`, `line`, `column`, extension ranges, an edge's first-reference line (K15, T11) | metamorphic | `SourceCorpus` files under the existing trivia-edit generator |
| `SyntaxCouplingPBT.ownSourcesKeepCoupling` (`.soak`, scale > 1 only) | the same over every file of SwiftStats' own `Sources/` | metamorphic | walk (pbt-design:97) |
| `SyntaxCouplingPBT.parameterCountsAgree` | SCM's `parameterCount`, placement mapped (§2.2), equals SwiftStats' for every record with both | reference (SwiftStats' own counter, an independent implementation) | `@Test(arguments:)` over `SourceCorpus`' files (T11) |
| `SyntaxCouplingPBT.receiversSumToFanOut` | Σ byReceiver = `fanOut` + `fanOutImplicitMember` + `fanOutChained`, and `distinctBaseNames` ≤ `fanOut` | postconditions (Spec §8.1) | `@Test(arguments:)` over `SourceCorpus`' files |
| `SyntaxCouplingPBT.ceIsTheEdgeCount` | per type, `ceTotal` = the four classes' sum = stored out-edges; `caWithinModule` = distinct in-edge sources | postconditions | `SyntaxModuleGen`: small modules of nested types, extensions, typealiases and references |
| `SyntaxCouplingPBT.cyclesAreSCCs` | stored cycles = the SCCs (size ≥ 2) of the stored edges, by a test-side reachability model (Floyd–Warshall), not `TypeCycles`; numbering follows §2.4 | model | `SyntaxModuleGen` |
| `SyntaxCouplingPBT.walkIsOrderFree` | any permutation of input files and targets gives byte-identical `syntaxCoupling` JSON | metamorphic | `SyntaxModuleGen` over several targets |
| `CrossCheckPBT.itemsAreTheSymmetricDifference` | edge, referrer, pair and cycle items are exactly the one-sided members of each family's two sets, by a set model | model | `CrossCheckFactsGen`: syntax edges, `typeEdge` rows with random masks and shared USRs, module pairs, system modules |
| `CrossCheckPBT.classificationMatchesReference` | every item gets exactly one kind; permuting every input list leaves items and kinds unchanged; each kind equals a reference implementation written from §6.3's words by another agent in step 7 (a table of predicates and the three derivations) | reference | `CrossCheckFactsGen` |
| `CrossCheckPBT.fixtureSubsetsStayClassified` | dropping a random set of M7 identities, **on both sides** (syntax types by key with their edges, index rows by key), with cycles recomputed in the test, leaves `unclassified` at 0 and every item's kind in §9.1's table (T11); since step m7b-11, once the local `Collector`s are dropped and `Locals` and `Ledger` kept, `Locals → Ledger` and its referrer may be `unclassified` and no item `localTypePlacement` (rule 13 reads a third identity, the local type, which M7 doesn't credit) | postconditions | subsets of the recorded fixture; a meta-test checks the dropping keeps the two sides' keys aligned |
| `TypeEdgeMaskPBT.countsFollowRows` | per USR, `referrersSameModule`/`OtherModules` = rows with `sameTarget`/`otherTarget`; cycles over `edge` rows = `typeIndex.cycle` | postconditions | `RecordedIndexSource` variants (occurrences dropped, roles toggled) of the M7 Index and Coupling recordings |
| `TypeEdgeMaskPBT.maskMatchesModel` | each row's mask equals a test-side model written from §5.2's words, over the same occurrences (so a wrong referrer decision can't move rows and counts together; T11) | model | as above |
| `SyntaxCouplingStorePBT.rowsRoundTrip` | write → read → `normalized` is the identity on `syntaxCoupling`, `typeEdges` and `systemModules` | round trip | `SyntaxModuleGen` output, plus random masks |
| `TypeDiffPBT.diffIsAntisymmetric` | `diff(a, b)`'s type deltas are the negation of `diff(b, a)`'s, statuses swapped; `diff(a, a)` is empty | metamorphic | pairs of `SyntaxModuleGen` outputs |

`CrossCheckPBT`'s reference implementation lands in step 7, before the real run that gates on 0 unclassified (T11). The rest land in step 9.

**Census (`*GenTests`).** `SyntaxModuleGenTests` and `CrossCheckFactsGenTests` each draw 1,000 values from `Xoshiro(seed: (1, 2, 3, 4))` and expect exact counts of every class they label:
- **`SyntaxModuleGen`:** kinds; nested, local and extension types; edges by kind; cycles of size 2 and 3 or more; aliases.
- **`CrossCheckFactsGen`:** items per family; masks per reference class; shared keys; conditional pairs; system modules; and the added cases of step 7's review, step 11, its review and the audit (rule 13's twin, a free function's local pair, each local type reaching one of rule 13's owner steps, counted only when that step gave the owner, an extension's static initializer among them, a local placement rule 11 takes first).

The exact numbers are written when each generator lands and recorded in `Docs/pbt-results.md`, as the existing census tests are.

**Calibration** (D15, T11). Step 9 runs SwiftMutator once, with all ten operators, over the source files the new property closures call, and hand-plants, where no operator fits, at least: a swapped receiver mapping (`receiverSelf` ↔ `receiverType`), a rule-order swap (`extensionPlacement` before `crossModule`), a dropped `nested` bit, a reversed cycle tie-break, a dropped `CodePointOrder` tie-break in `typeEdge` order. Each property must detect its planted defect at the rates of `pbt-design.md`'s calibration section (20 of 20 for conditional properties, 1 of 1 plus the meta-test for totality and round trip). Defects that can be written as functions stay as `PlantedDefect` meta-tests. Survivors are triaged as that section says, and listed in `Docs/pbt-results.md`.

---

## 10. Done-when procedure (D1)

All work is in scratch, under `scratchpad/m7b-done/` (`$D`). Nothing is written, built or run in the owner's repositories (read-only git there is fine). `$R` = `scratchpad/m7b-research`, and `$P` = `$R/probe-index`.

### 10.1 Setup

- **SwiftStats.** `$D/swiftstats` is a `git clone --no-local` of SwiftStats at the M7b tree. Build it with `swift build -c release --product swiftstats` and record its SHA-256. Use the binary in place (`.build/release/swiftstats`), so the SCM bundle sits beside it. One extra copy, `$D/bin/swiftstats`, is made without the bundle, for step 8.
- **Packages,** as fresh clones, detached:
  - SIP: `git clone --no-local $P/sip $D/sip`, then `git -C $D/sip checkout --detach 79908525` (its `.swift-version` selects 6.4.1);
  - coll: `git clone --no-local $P/swift-collections $D/coll` at `1fafba02` (tag 1.7.7);
  - SAP (non-gating): `git clone --no-local $R/critic-work/sap $D/sap` at `6a52f32` (1.8.2).
- **Configs:** `$P/cfg/{sip,collections}.yml` and `$R/critic-work/sap.yml`, copied to `$D/cfg/` (periphery off, as the probes ran it), outside each package.
- **Stores:** new stores `$D/stores/<pkg>.sqlite`; plus `cp $P/stores/sip.sqlite $D/stores/sip-m7.sqlite` (a v6 store holding T1 results from `c281da7`), with a `-pristine` copy.
- **Checkers:** they run as `python3 -I -B $D/swiftstats/Scripts/coupling-check.py …` with `TMPDIR=$D/tmp`, so no bytecode lands in `Scripts/`. The checker's SCM probe is built from a copy: `cp -R $D/swiftstats/Scripts/coupling-probe $D/tools/coupling-probe`, then `swift build -c release` there.

### 10.2 The independent checker and its probe

`Scripts/coupling-check.py` loads `Scripts/index-check.py` through `importlib`, as `compare/index_extract.py` does, for its ctypes reader (`UnitReader`), `UsrPackage`, `Described` and `UsrJoin`. It shares no SwiftStats Swift code. Its modes are written in plan steps 3, 4, 5, 6b, 7 and 8a, by another agent than the one writing the rule's Swift code, from this design's words, before the step's real run is accepted. Each mode's header lists the inputs it trusts: record ranges, type records and targets from the scan JSON, and M7's `typeIndex` and `moduleEdge` rows. It trusts no file-scope fact from SwiftStats (T7).

**The probe** is the package `Scripts/coupling-probe/`: its own `Package.swift`, pinning SwiftCodeMetrics `exact: "0.3.0"` and swift-syntax `exact: "603.0.2"`, and an executable target whose sources are under `Scripts/coupling-probe/Sources/coupling-probe/`, **one declaration per file**, each with the repository's file header and doc comments, so `swiftlint lint --strict` passes with every rule on (`Scripts/` is linted; `.swiftlint.yml` enables `one_declaration_per_file`, `missing_docs`, `file_header`, `no_magic_numbers`). This departs from default 17's single `main.swift` (K12, T14). It is never built inside the repository, so no nested `.build` appears there.

It reads its own `swift package describe --type json` of the package, sorts each target's files by NFC bytes (C14), and parses them with `SwiftParser`. It then calls `SwiftCodeMetrics.analyzeModule(ModuleInput(name: <C99>, files:, isTest:), platformTable: <the bundle's table, decoded by the probe>)`: the **one-call** path, not SwiftStats' `analyzeFile` + `analyzeModule(name:files:)`. Last it calls `analyzePackage`, and prints one JSON document with `.sortedKeys`:
- modules, and each target's files as its describe lists them;
- per-function records with their file (from its own per-file loop): position, kind, `couplingStatus`, `fanOut` with `byReceiver`, `parameters`, `commonCoupling`, and `typeReferences` positions, spellings and targets;
- per-type results: key, kind, sizes, wmc, cohesion, coupling summary, unresolved and ambiguous names, extensions with ranges, `declarationTypeReferences` offsets and spellings, `hasKnownAttachedMacro`;
- `typeEdges`, `typeCycles`, `unresolvedExtensions`, `imports`;
- `analyzePackage`'s modules and edges;
- **each file's file-scoped type paths**, computed with its own SwiftSyntax code from PRD §7.6's `FileScopedTypes` rule (T7).

A second mode, `coupling-probe sites <positions.json>`, classifies token sites (§5.3) with its own SwiftSyntax code written from §5.3's words.

### 10.3 The checker's modes

Per package:
- **`syntax <clone> <scan.json> --store <store> --probe <binary>`:** runs the probe and asserts that the probe's describe gives the scan JSON's `files` (T14). Then it joins and maps on its own: C99 → target names from its own describe; function joins by (file, line, column + 3 on a BOM line 1, kind); type joins and identities from §3.2–§3.6's words, with `typeFile` from the probe's file-scoped paths (2026-12-18: read along the record's path, as `TypeIdentity` reads it, so a type declared in an extension of a private type of its file has that file; before, the mode expected none and failed); subscript placement; attribution and `aliasOnly` (§2.4); import pairs. Every stored value of §2 must be equal: the 25 function columns, every `syntaxType` column, every `syntaxTypeEdge`, `syntaxModuleEdge` and `syntaxUnresolvedExtension` row, and the module roll-ups. So must the scan JSON's warnings of §3.7.
- **`rows <scan.json> --store <store>`:** the v7 rows equal the scan JSON.
- **`edges <clone> <scan.json> --store <store> --probe <binary>`:** its own ctypes read of `<clone>/.swiftstats/index-build/out` re-derives every `typeEdge` row (USRs, identities, mask, first position) and every `indexSystemModule` row from §5.1–§5.4's words. Site bits come from the probe's `sites` mode at the positions of explicit type mentions. The result must equal the stored rows and the scan JSON's `index`. It checks §5.1's per-USR invariants against `typeIndex`, and that no site-not-found warning is present. (2026-12-18: it merges two containers whose descriptions are canonically equal into one row, as §5.1 says M7 does, and checks the row's spelling by its scalars; before, it kept two rows and failed. 2026-12-19: it merges types whose USRs are canonically equal in the same way, with `index-check.py`'s reading of them, and checks both USRs' spellings; before, it kept two types and failed.)
- **`crosscheck <scan.json> --store <store>`:** re-derives every item and kind of §6 from the inputs of §6.8 alone, with its own implementation of §6.2–§6.3.1, including the module-value arithmetic and the cycle SCC check. It must equal the scan JSON's `crossCheck` item for item, field for field, and `counts` and `countsBySide` must agree.
- **`diff <store> <older> <newer> <diff.json>`:** re-derives from the two snapshots' rows every per-function coupling delta (§8.1) and every per-type delta and fact (§8.2), with their directions, and compares them with `swiftstats diff`'s JSON (O9).

**Pass is 0 differences in every mode. No exception list is allowed** (T14, O3). A difference is fixed in the design first, then in code or checker, and the mode is rerun.

### 10.4 Steps

0. **Migration and the D5 refusal.** On `$D/stores/sip-m7.sqlite`, a plain `swiftstats scan --store … --config …` in `$D/sip`:
   - the store migrates v6 → v7;
   - the save is refused with §5.5's exact text ("without an `edges:` rule (before M7b)");
   - nothing but the migration is written: the snapshot count is unchanged, `PRAGMA user_version` reads 7, and every v6 table's `sqlite3 .dump` equals the `-pristine` copy's (after the same migration on a second copy).

   Then `scan --drop-index` on another copy saves and drops the T1 rows.
1. **T1 scans.** On SIP and coll: `swiftstats scan --index --no-history --store $D/stores/<pkg>.sqlite --config $D/cfg/<pkg>.yml --format json -o $D/out/<pkg>/scan-1.json`. Recorded: the whole scan time, the `swiftstats` and `index` collector milliseconds; peak RSS (`/usr/bin/time -l`); the scan JSON's size and the stored blob's size.
2. **Checker:** `syntax`, `rows`, `edges` and `crosscheck` on both packages. Pass is 0 differences.
3. **The criterion, judged:**
   - **"The syntax values are stored":** `syntax` and `rows` pass. Every target's module values, every type's values and every function's values are present, except where §2's nil rules say otherwise, and the checker counts those by rule.
   - **"Every difference from the index side is listed by kind":** `edges` and `crosscheck` pass, and `unclassified` is **0** on both.
   - **The kinds are right** (O3). For each non-zero kind on SIP and on coll, an agent that wrote neither the rule nor the checker reads 5 items (all, if fewer) against the source and records a verdict per item in `Docs/m7b-results.md`. One wrong label fails the step: the rule is fixed in the design, then in code and checker, and steps 1–3 rerun.
   - The Markdown's `### Syntax and index` shows the counts, the examples and "No difference is unclassified."

   Expected from the probes (guides; the checker's own tallies decide):
   - **SIP:** edges on both sides about 1,645; index-only edges about 2,151, mostly `crossModule` (about 1,676 plus some foreign-extension edges), then `inferredReceiver` (about 199), `nestingFamily` (about 87), `qualifierReference` (about 84 plus the qualifier edges with inferred members), `implicitMemberCase` (about 80), `signatureExpression` (about 13), `extensionPlacement`, `implicitOnly`; syntax-only edges about 11 (`extensionPlacement` 8, `typealiasExpansion` 3); cycles 15 syntax against 20 index; modules: only `ceAll` differs (`systemModule`).
   - **coll:** syntax-only edges `buildConfiguration` about 112 and `extensionPlacement` about 108; the `reexport` pairs of `CollectionsModuleTests`; 15 conditional pairs (`buildConfiguration`, or `systemModule` where the module is a system module); cycles 15 against 16; about 9 qualifier edges with inferred members, now `qualifierReference`.
4. **Determinism and carry** (O8):
   - Two `scan --no-history --no-store --format json` runs each on SIP and coll are byte-identical after deleting the timing fields (collector `milliseconds`, the scan's start and end times), with `jq`, as M1a's criterion 3 did. This covers the parallel file pass and SCM's input-order dependence at scale.
   - `report` is byte-identical twice, in both formats.
   - A plain `scan` after `scan --index` on the same tree carries `index` with its `edges:` option. The `typeEdge` and `indexSystemModule` rows are equal, and so is the cross-check.
   - `git status --porcelain` is empty in each clone after every step.
5. **Diff and trend** (O9). In `$D/stores/sip.sqlite`, scan SIP's parent of `79908525` and the commit before it at T0 (`scan --no-history`), so three snapshots by one build exist.
   - `swiftstats diff <parent> 79908525 --format json` gives per-function coupling deltas and a `types` block; the checker's `diff` mode passes on it.
   - `swiftstats trend coupling.module.instability --module SwiftInferCore` shows three points and no break.
6. **Performance.** coll's `scan --no-history --no-store` (T0, the PRD §12.1 shape, warm) stays **under 30 s**. Recorded with it: the delta from the M7 build (`c281da7`, probe-index's release build at `$P/swiftstats`, same command, same clone, same warm state), and peak RSS for both. SIP is the same, recorded with no bar. Within §1.7's +300 MB acceptance, or the fallback is applied first.
7. **SAP, non-gating:** steps 1–3 on SAP. Expected: 21 modules, 14 production; `pluginTarget` items for the 2 plugin targets' types (6 syntax-only types, C5); the 46-type index cycle as `crossModuleCycle`; the three other index-only cycles classed, with their kinds recorded; module pairs 26/26 equal. Every count per kind is recorded. Any `unclassified` item is listed with its source line and reported, without gating.
8. **The missing bundle** (C13). Two snapshots by one build, at two commits, in one store `$D/stores/coll-bundle.sqlite`:
   - `$D/bin/swiftstats scan --no-history` (the binary copied alone) at coll's parent of `1fafba02` completes with §1.4's warning and `platform table: missing` in `metrics` and in the `swiftstats` options, with no crash;
   - `$D/swiftstats/.build/release/swiftstats scan --no-history` at `1fafba02`;
   - `swiftstats diff <parent> 1fafba02` reports `swiftstats` "not compared: different options".

**Results.** `Docs/m7b-results.md`, as earlier milestones: every number above, the per-kind tables for the three packages with three examples each, the audit verdicts, the checker outputs, the times and memory. It is written in step 10.

---

## 11. PRD changes (v0.2.21)

- **Header:** v0.2.21; M7b built; `Docs/m7b-results.md`.
- **§6.2:**
  - The `swiftstats` bullet adds that its options include `coupling platform table: <sdkVersion>`. SCM's table is a resource bundle read at run time, which the build identity doesn't cover; `missing` when the bundle isn't beside the binary.
  - `metrics` records `couplingDefinition`, `platformTable` and `swiftSyntax`.
  - The `index` bullet's rule list gains `edges:` (versioned, `v1`).
- **§6.6** (O2) gains one bullet, beside the M4–M7 ones:

  > From M7b, records also compare `fanOut` (the headline collaborators), the five parameter-kind counts (defaulted, variadic, `inout`, closure, escaping closure) and the mutable global, mutable static and singleton reference counts, lower being better, and `fanOutImplicitMember`, `fanOutChained`, `distinctBaseNames`, `macroExpansions` and the global and static reference counts, which are neutral. `diff` also holds a per-type block: types paired by their identity (module, path, file, kind class, local-to key), with deltas of NOM, WMC (cognitive and decisions), LCOM4, `ce` and cycle membership (lower is better) and of `caWithinModule`, `ceFamily`, NOA and unresolved names (neutral); LCOM4's null reasons and kind changes are facts. Type edges, import pairs and cycles diff only as these counts and through the `coupling.*` roll-ups (fan-out, WMC and `ce` distributions, the mutable-state users, LCOM4 > 1 and the cycle counts lower; module Ce, Ca and I, `caWithinModule`, edge counts and the null reasons neutral). The block is empty when `swiftstats` isn't compared, and says so when a snapshot predates M7b.

  The sentence "Records get no type-check, referrer or dead-code deltas" stands: coupling deltas are syntax values, not referrers.
- **§7.3:**
  - "SwiftStats calls only `SwiftCodeMetrics.functionMetrics`" becomes: complexity comes from `analyzeFile`'s records, the same collector, through the module pass, joined once by position with the byte-order-mark shift. The scores are unchanged.
  - The `metrics` line adds the three new fields.
- **§7.6 rewritten top half:**
  - The T0 list as built (§2 here): per function, per type, per module, with fan-out's meaning from SwiftCodeMetrics' Spec §8.1 (headline keys exclude implicit-member and chained calls, which are counted apart; `byReceiver` covers every call site).
  - The **D8 amendment:** "Martin's abstractness and distance are not computed: SwiftCodeMetrics 0.3.0 has neither, and its specification calls them experimental at most (`Spec.md:1797`). The probes measured abstractness near 0 on every package (SwiftInferProperties' largest 0.02), so distance would read as 1 − I."
  - Delete "These T0 values were never built…".
  - Add the C99 rule, `#if` not evaluated (D7, the union of clauses), test and plugin targets included, generated code included, and excluded files absent from the symbol table.
  - The joins (§3) and identities (§3.6).
  - "Where the syntax and index values disagree, both are kept and the difference is listed" becomes the cross-check: what is compared (§6.2), the kind list with its group and one printed meaning per kind (§6.3), "no index counterpart" (§6.4), the not-compared reasons (§6.5), and where it is kept (scan JSON only).
  - The `typeEdge` and `indexSystemModule` index tables and the mask (§5).
  - The last paragraph's "SwiftCodeMetrics' syntax cycles are M7b" becomes "…are stored from M7b and compared with the USR cycles".
- **§9:**
  - The architecture's T0 box names `analyzeFile`/`analyzeModule`/`analyzePackage`.
  - **Tables (M7b, migration v7)** as §7.1.
  - **The bundle note:** "SwiftCodeMetrics ships its platform table as a resource bundle, `SwiftCodeMetrics_SwiftCodeMetrics.bundle`, which must sit beside the `swiftstats` binary (`.build/out/Products/<Config>/` holds both). SwiftStats reads the table itself and never through the library's `Bundle.module` accessor, which would crash without the bundle; without it, coupling records `platform table: missing`, counts platform names as external, and doesn't compare with scans that found it."
- **§10:**
  - scan JSON 10 (`syntaxCoupling`, `records[].coupling`, `index.typeEdges`, `index.systemModules`, `metrics` fields, `rollups[].coupling`);
  - report JSON stays 6;
  - `diff` 5 with the `types` block;
  - Markdown's `## Coupling (T0)` and `### Syntax and index`;
  - `trend`'s `coupling.*` names;
  - no new flag.
- **§10.1:** no new key. Coupling is SwiftStats' own measurement and can't be turned off, as complexity can't.
- **§11:**
  - The M7b row becomes "built", with its scope as built and its done-when as D1: on SIP (`79908525`) and swift-collections 1.7.7 (`1fafba02`), the syntax values are stored, re-derived by an independent checker through its own SwiftCodeMetrics probe, and every difference from the index side is listed by kind with none `unclassified`, also re-derived, and each kind's labels audited against the source. swift-argument-parser 1.8.2 runs as a non-gating extra.
  - The "Later" row gains: an index fan-out and per-record call targets, for comparing fan-out (D3's option c); abstractness and distance if SwiftCodeMetrics adds them; a signal or `top` sort over coupling (D9).
  - §11.1 lists the new property suites.
- **§12:** criterion 1 notes the measured T0 time on swift-collections with coupling (step 6's number) against the 30 s bar.
- **§13:**
  - New row: the platform table bundle, with the symptom (a `missing` warning, not a crash) and the fix (copy the bundle).
  - New row: existing T1 snapshots refuse a plain rescan (D5), with the fix.
  - The SwiftCodeMetrics row adds that its output depends on input order, so SwiftStats passes files in a canonical order.
- **§14:** D3 adds that coupling uses the same pinned library, and why SwiftStats reads the bundle's table itself. D4's "from M7b coupling (§7.6)" stands, now built.
- **§16:** v0.2.21 (M7b) entry: the above, and the version bumps (scan 10, store v7, diff 5; report 6, top 5 and trend 1 unchanged).

---

## 12. Implementation plan

Each step builds, passes `swift test` and `swiftlint lint --strict`, and is reviewed before the next. Unit tests never run real tools. Real-tool runs happen in scratch clones only, with the release binary beside its bundles. Every checker mode is written in its step, before the step's real run is accepted, by another agent than the rule's author, from this design's words. Each step is one commit or a short series of commits, each building and passing.

**Placeholders bridging steps** (each removed by a named step):

| Placeholder | From | Removed in |
|---|---|---|
| records carry no `coupling` | start | 3 |
| `syntaxCoupling` absent from the scan JSON | start | 4 |
| `syntaxCoupling.crossCheck` reads `notCompared: {reason: "notBuilt", text: "the cross-check is not built yet"}` | 4 | 7 |
| `Rollup.coupling` holds only the module group; diff ignores coupling metrics and `types` is empty | 4 | 8a |
| v7 tables exist but `typeEdge` and `indexSystemModule` are never written; `index.typeEdges` and `.systemModules` absent; no `edges:` option | 5 | 6b |
| `TypeEdges` evidence computed in memory and tested, not attached to the report | 6a | 6b |
| the Markdown shows no coupling | start | 8b |

### Steps

1. **Groundwork.**
   - **Files:** `Scan/ScanReport+Attach.swift` (a pure move of the `with(…)` methods); `Model/MetricsInfo.swift` (three optional fields); `Coupling/ModuleNames.swift`; `Coupling/PlatformTableLocator.swift` (`PlatformTableSource` with `.candidates`); `Snapshot/SwiftStatsCollector.swift` (the option); `Complexity/ComplexityScorer.swift` (`metricsInfo` takes the table); `Scan/PackageScanner.swift`, `+Run.swift`, `+Effects.swift` (threading `moduleNames` and the table); `Tests/Fixtures/Coupling/PlatformTable.json`; scan schema 10; golden regenerated.
   - **Tests:** `ModuleNamesTests`; `PlatformTableLocatorTests`; `SwiftStatsOptionTests`; `MetricsInfo` decoding without the fields; golden diff read against §9.3's step-1 row.
   - **Real tools:** the clash compile probe of §1.5, in scratch, recorded in the step report.
2. **2a. The fixture and its recordings (no product code).**
   - **Files:** `Tests/Fixtures/Coupling` (all of §9.1); `Scripts/record-coupling-fixture.sh`; the recordings (five files); `Support/RecordedFixture.swift`, `BuildFixture`, `IndexFixtureScan`, `FakeToolchain+Build.swift` parameterised; `Support/CouplingFixtureScan.swift`; the census updates of §9.1 and their `Docs/pbt-results.md` rows.
   - **Tests:** the staleness test; recordings decode; `CouplingFixtureScan`'s T1 `index` run succeeds with M7's code; the updated census and corpus counts; the AllKinds golden unchanged; the PBT suites at scale 1 and at `SWIFTSTATS_PBT_SCALE=100`.
   - **Real tools:** the recording script once (Xcode 27.2's Swift 6.4.2); `swift test` of a fixture copy passes in scratch; the research scripts over the fixture confirm every row of §9.1's kinds table before the recordings are committed. The step report records the BOM line-1 columns in `reader.json`, and that the `where`-comma file compiles (with the extension inside `#if compiler(>=99.0)`, §9.1 erratum E2).

   **2b. One walk.**
   - **Files:** `Coupling/SyntaxWalk.swift` (parallel and serial file pass, per-file counts, per-module module pass, slim package pass, the per-module release; `ModuleSyntax` holds the raw `ModuleAnalysis` slices steps 3 and 4 reduce); `Coupling/SyntaxRecordJoin.swift` (the complexity join moved; carries the module-pass record for step 3); `ComplexityScorer.score` deleted.
   - **Tests:** `SyntaxWalkTests`; `SyntaxRecordJoinTests`; the golden unchanged.
   - **Real tools:** T0 time and peak RSS on SIP and coll, before and after (§1.7).
3. **Per-function values.**
   - **Files:** `Model/FunctionCoupling.swift`; `Coupling/FunctionCouplingMapper.swift` (status, receivers, extras, common lists, subscript placement, raw-value pins); `FunctionRecord.coupling`; `FunctionRecord+Keys.swift`. Written first, by the checker's agent: `Scripts/coupling-probe/` and `Scripts/coupling-check.py syntax` (function part).
   - **Tests:** `FunctionCouplingTests`; golden (§9.3's step-3 row).
   - **Real tools:** `coupling-check.py syntax` (functions) on scratch scans (`--no-store`) of the Coupling fixture copy, SIP and coll: 0 differences.
4. **Types, edges, cycles, modules.**
   - **Files:** `Coupling/SyntaxTypeJoin.swift`, `SyntaxTypeIdentity.swift`, `TreeOffsets.swift`, `TypeReferenceAttribution.swift`, `ModuleCouplingMapper.swift`, `SyntaxCouplingBuilder.swift`; `Model/SyntaxCouplingReport.swift`, `SyntaxTypeValues.swift`, `SyntaxTypeEdge.swift`, `SyntaxModuleValues.swift`, `SyntaxModuleEdge.swift`, `SyntaxUnresolvedExtension.swift`, `CrossCheckReport.swift` (the step-7 placeholder); `Model/CouplingRollup.swift` with the module group, `RollupBuilder`, `RollupMetrics` names; the §3.7 warnings. Written first: `Scripts/coupling-check.py syntax` (the rest).
   - **Tests:** `SyntaxTypeJoinTests`, `SyntaxTypeValuesTests`, `TypeReferenceAttributionTests`, `ModuleCouplingTests`, `CouplingRollupTests` (module group); golden (§9.3's step-4 row).
   - **Real tools:** `coupling-check.py syntax` on the three scans: 0 differences, warnings listed; T0 time and peak RSS again (§1.7).
5. **Storage v7.**
   - **Files:** `Store/StoreMigrations+Coupling.swift` (all v7 objects); the six row types; `SyntaxCouplingRows`; `StoredSyntaxCoupling`; `SnapshotStore+Coupling.swift`; `FunctionRow+Coupling.swift`; `ScanReport.replacing` copying the block; `StoreError.damagedCoupling`; `StoreDowngrade.undoingVersion7` and the chain. Written first: `Scripts/coupling-check.py rows`.
   - **Tests:** `SyntaxCouplingStoreTests`; `newerStore` 7; v6 → v7; the downgrade chain; fresh-equals-stored on the fixture at T0.
   - **Real tools:** `scan` into a scratch store on SIP; `rows` passes; blob sizes recorded.
6. **6a. The mask and sites, in memory.**
   - **Files:** `Index/TypeEdgeMask.swift`, `Index/ReferenceSite.swift`, `Index/TypeEdges.swift` (evidence per (referrer, USR) pair, row order, system modules, the not-found count); `ReferenceCounting` (accumulating evidence); `IndexAdapter.Scan.parsed`.
   - **Tests:** `TypeEdgeMaskTests` on the recorded readers; the M7 Index fixture's tests unchanged.
   - **Real tools:** none.

   **6b. Rows, report, carry and the option.**
   - **Files:** `Model/IndexTypeEdge.swift`, `IndexSystemModule.swift`; `IndexReport.typeEdges` and `.systemModules`; `TypeEdgeRow`, `IndexSystemModuleRow`, `IndexRows`, `StoredIndex`; `IndexAdapter.options` and `IndexCarry.rules` gain `edges:`; `stateRefusal`'s missing-lead wording; the not-found warning; `CarryGen` (`indexEdgesRule`, the wording, the census, `rules.count == 9`). Written first: `Scripts/coupling-check.py edges` and the probe's `sites` mode.
   - **Tests:** `IndexCarryEdgesTests`; the M7 Index fixture's tests unchanged except the option list and the new block; the carry PBT examples and census.
   - **Real tools:** `scan --index --no-store` on the Coupling fixture copy, SIP and coll; `edges` passes on all three; `index` milliseconds before and after (§5.6); the refusal on a copy of `$P/stores/sip.sqlite`.
7. **The cross-check.**
   - **Files:** `CrossCheck/CrossCheck.swift`, `+Modules.swift`, `+Edges.swift`, `+Referrers.swift`, `+Cycles.swift`, `CrossCheckFacts.swift`; `Model/CrossCheckKind.swift` (kinds, groups, meanings), `CrossCheckItem.swift`, `CrossCheckNotCompared.swift`; wiring in `ScanReport+Attach.swift`; the placeholder removed; `PBT/CrossCheckFactsGen.swift`, its census, and `CrossCheckPBT.itemsAreTheSymmetricDifference` and `.classificationMatchesReference` with the reference implementation. Written first: `Scripts/coupling-check.py crosscheck`, and the PBT reference implementation, by the checker's agent.
   - **Tests:** `CrossCheckTests` (§9.2); the two `CrossCheckPBT` properties; golden (§9.3's step-7 row).
   - **Real tools:** `scan --index` on SIP and coll in scratch stores; `crosscheck` passes; `unclassified` is 0; counts per kind recorded; peak RSS again (§1.7). Any unclassified item stops the step: its rule is fixed in this design first, then in code, checker and reference.
8. **8a. Roll-ups and diff.**
   - **Files:** `Model/CouplingRollup.swift` (function and type groups), `RollupBuilder`; `Diff/FunctionMetrics.swift`, `MetricDirection.swift`, `TypePairing.swift`, `TypeMetrics.swift`, `TypeDelta.swift`, `SnapshotDiffReport` (5), `Diff/Comparability`'s reason text for §8.2, `MarkdownDiff+Types.swift`. Written first: `Scripts/coupling-check.py diff`.
   - **Tests:** `TypeDiffTests`, `CouplingRollupTests`, the direction table; golden (§9.3's step-8a row).
   - **Real tools:** `diff` between two SIP snapshots (`79908525` and its parent) in a scratch store; the checker's `diff` mode passes.

   **8b. Markdown.**
   - **Files:** `Report/MarkdownCoupling.swift`; `Report/MarkdownIndex+CrossCheck.swift`; `Report/MarkdownIndex.swift` (the subsection always last, in both branches); `Report/MarkdownTypeName.swift` (M7's name format, made shared); `Report/MarkdownReport.swift` (the section's place).
   - **Tests:** `MarkdownCouplingTests` (golden Markdown, the T0 "Not collected" plus `needsIndex`, the caps); existing Markdown goldens updated only by the new subsection.
   - **Real tools:** `report` byte-identical twice on the SIP scratch store, in both formats.
9. **Property-based tests and calibration.**
   - **Files:** `PBT/SyntaxModuleGen.swift`, its `*GenTests`, and the remaining suites of §9.4; `PlantedDefect` meta-tests; `Docs/pbt-results.md` rows.
   - **Tests:** themselves, at the default scale and once at `SWIFTSTATS_PBT_SCALE=100` (recorded).
   - **Real tools:** one SwiftMutator run over the closures' subject files, and the hand-planted defects, in a scratch copy (§9.4).
10. **Done-when, PRD and results.** §10 in full; `Docs/m7b-results.md`; the PRD changes of §11.
    - **Real tools:** all of §10.

The steps build in this order because each needs the previous one's values: 3 needs 2b's join; 4 needs 3's records for local types; 5 stores what 4 builds; 6a needs nothing of 4–5 but 6b needs 5's tables; 7 needs 4 and 6b; 8a needs 5's rows; 8b needs 7's block. 6a could come before 3, and 8b before 8a.

---

## 13. Risks, and what needs the user

**Risks (handled in the design; verified in the steps named):**
- **The platform-table bundle.** A copied binary would crash through SCM's accessor. SwiftStats never evaluates `.bundled`. It reads the table itself, warns, and records `missing`, which stops comparisons (§1.4, §4; step 1 and §10 step 8).
- **Name clashes with SCM.** Four types clash. The rule is never to spell them and to map by raw value; a missed clash is a compile error. A new SCM enum case warns instead of trapping (§1.5, steps 1, 3, 4).
- **Memory.** It is unmeasured inside SwiftStats. The per-module release and the slim package pass bound it; steps 2b, 4 and 7 measure it, with a stated fallback (§1.7).
- **T0 time.** coll has 15 s of headroom against PRD §12's 30 s, and the probes put the addition near 1 s (§10 step 6).
- **Site classes are new.** They are decided from syntax, not compare.py's text, so a few edges may move between `qualifierReference`, `signatureExpression` and `unclassified`. The checker's own probe, the 0-unclassified bar, the audit and step 7's stop rule catch it (§5.3).
- **Precedence moves some tallies.** Cross-module now comes before extension placement, and qualifier edges with inferred members are qualifier edges (§6.3). The checker computes with the same list; compare.md's numbers are guides.
- **Right counts, wrong labels.** A shared misreading of §6.3 would pass both implementations. The module-value arithmetic, the cycle SCC check and the per-kind source audit (§10 step 3) test the labels themselves.
- **The D5 refusal.** Every existing T1 snapshot refuses a plain rescan. The wording says why and what to run (§5.5, §10 step 0).
- **Key drift between SCM and SwiftStats.** Nothing joins on key text. A test watches key equality (§3.8).
- **SCM's input-order dependence.** Canonical order, a property, and byte-identical rescans at scale (§1.3, §9.4, §10 step 4).
- **Inactive `#if` code dominates coll.** This is by D7. It is kind `buildConfiguration`, reported, not gating.
- **Report size.** About +7 MB uncompressed on SIP, compressed in the blob. Step 5 records it.

**Needs the user.** Nothing blocks step 1. Two choices touch a settled decision or default, and are stated so they can be reversed:
1. **`noSyntaxValue`, a 26th listed kind** (§6.3). D6 fixes the list as compare.md's 22 plus `pluginTarget` and cross-module cycles. An index item whose type has no SwiftCodeMetrics value (a type SwiftStats records that SCM doesn't, such as one inside macro arguments) fits none of them, and compare.md's own group A ("no counterpart on one side") covers it. None is expected on the probed packages. Without the kind, such an item would be `unclassified` and fail the done-when. The question matters only at step 7.
2. **The checker's probe is a committed multi-file package under `Scripts/coupling-probe/`**, one declaration per file, because a single `main.swift` can't pass the repository's lint (default 17 assumed one file).

Other choices are conventional and reversible: the block name `syntaxCoupling`; the platform table as a `swiftstats` option; `throughAccessors` placement; the `indexSystemModule` table (choice 8); cross-check items only in the JSON; the directions in §8.

After step 7, the per-kind counts for SIP and coll are worth a look: group D (compare.md's kinds 15–22) is the cross-check's actual content. Nothing waits on that look.

---

## Appendix A. Every critique finding

Verdicts: **A** accepted, **A (part)** accepted with a different fix than proposed, **R** rejected. Every finding was checked against the sources before its verdict.

| Lens | # | Short title | Verdict | Where addressed, or why rejected |
|---|---|---|---|---|
| Correctness | C1 | Cycle items inside larger cycles stay unclassified | A | §6.2.5 overlap groups; §6.3.1 cycle derivation over `U`, side named; confirmed on `sip-compare.json` and `compare.py:480-495` |
| Correctness | C2 | Qualifier edges with inferred members fall through | A | §6.3 rule 14 (rule 13 before step m7b-11's renumbering) drops the member clause (compare.md §7 caveat); fixture `CheckoutTwo`; §10 step 3 expectations |
| Correctness | C3 | `typeEdge` keyed by identity, M7 counts by USR | A | §5.1, §5.4: `toUsr`/`fromUsr`, per-USR invariants, total `CodePointOrder` row order; verified in `ReferenceCounting.swift:31-34`, `IndexCoupling.swift` |
| Correctness | C4 | Group sources caught by rules 1 and 3 | A | §6.3: rules 1–5 look only at nominal endpoints; test in `CrossCheckTests` |
| Correctness | C5 | SCM merges same-key locals; `occurrence` never arises | A | §3.2, §3.4 variants; §3.5 rewritten; `occurrence` dropped from §3.6, §7.1, §8.2; verified in `SymbolTable.swift:131-151` and `sip.run1.json` |
| Correctness | C6 | `declarationTypeReferences` have no file | A | §2.4: credited to own result, positioned only when exactly one candidate range holds the offset |
| Correctness | C7 | Types nested in extensions miss the join; unjoined endpoints unspecified | A | §3.2 expected SCM path; §3.3 groups by `key.path`; §2.4 dropped edges with a counted warning, invariants restated; rule 4 `noSyntaxValue` |
| Correctness | C8 | `undoingVersion7` wrong | A | §7.3 follows the helper pattern |
| Correctness | C9 | Fresh = stored vs JSON-only fields; nil vs empty | A | §2.3, §2.5, §2.6: no JSON-only field (dropped or stored); module values only in roll-ups; presence by `couplingDefinition` and the `edges:` option (§4, §5.4, §7.2) |
| Correctness | C10 | Active `canImport(Darwin)` labelled `buildConfiguration`; rule 7's "from" wrong | A (part) | `indexSystemModule` (choice 8, §5.4) stores the index's own `isSystem` facts; rule 1 excludes pairs with a system row, rule 8 classes them; no guessing from conditions |
| Correctness | C11 | Order claims: NFC vs code points; `counts` order | A | Ordering rule at the top; §2.4 numbering in `CodePointOrder`; §6.6 arrays |
| Correctness | C12 | BOM shift missing in extension join and range conversion | A | §3.9 one helper; BOM fixture file with an extension on line 1 |
| Correctness | C13 | Missing-bundle step can't run | A | §10 step 8: two commits in one store |
| Correctness | C14 | Carry rule unversioned; probe file order unspecified | A | §5.5 `v1` token; §10.2 probe sorts files by NFC bytes |
| Contract | K1 | `fanOut` has the wrong definition | A | §2.1 meanings from Spec §8.1; Σ byReceiver test; §8.1 reason corrected |
| Contract | K2 | Attribution relies on a file SCM doesn't give | A | §1.3 per-file counts; §3.1; §2.4 attribution rules |
| Contract | K3 | Shared-identity premise wrong | A | as C5; fixture uses locals in two functions plus a sibling-scope pair |
| Contract | K4 | Groups keyed by resolved path | A | §3.3, §3.6 |
| Contract | K5 | Subscript placement can't fire | A | §2.2 from SwiftStats' accessor records |
| Contract | K6 | Parameter extras neutral on a false premise | A | §8.1 lower-is-better per PRD §6.6; overlap stated in §2.1 |
| Contract | K7 | `undoingVersion7` breaks the convention | A | as C8 |
| Contract | K8 | Ordering conventions conflated | A | as C11; `ModuleNames` keeps the first in `CodePointOrder` |
| Contract | K9 | Clash list inflated, unprobed | A | §1.5 four names; step 1 compile probe |
| Contract | K10 | Report schema bump contradicts its convention | A | §7.4 `SnapshotReport` stays 6 |
| Contract | K11 | Import-edge source and scope | A | §2.5 from `ImportFact`; §6.2.1 excludes self and implicit pairs, counted in `excluded` |
| Contract | K12 | Single `main.swift` can't pass lint | A | §10.2 one declaration per file; "Needs the user" item 2 |
| Contract | K13 | Status mapping incomplete | A | §2.1 status mapping, `needs_module_pass` warning |
| Contract | K14 | Wrong `targetClass` evidence; constant fields treated unevenly | A | §2.3 cites `TypeEdges.swift:70-80`; §2.4 drops `resolution` like `provenance` |
| Contract | K15 | PBT conventions missed | A | §9.4 oracle names from pbt-design, positions excluded, calibration |
| Contract | K16 | §5.5 and §6.5 contradict on old snapshots | A | §5.5 consequence 3 rewritten; §8.2 says where D10's words appear |
| Testability | T1 | Fixture cases don't produce their kinds; nothing checks first | A | §9.1 kinds table, cases fixed (`Ledger.Missing`, `Dashboard`, re-export use, `Flag` never named, group references, `Flagged` edges), research scripts run in step 2a, exact kind set asserted, hand-built facts for unreachable kinds |
| Testability | T2 | Unit tests can't scan the fixture at T1 | A | §9.1 harness and five recorded files; step 2a |
| Testability | T3 | New fixture breaks pinned corpus counts | A | §9.1 census; `CouplingCore` ≤ 14 files; step 2a runs PBT at scales 1 and 100 |
| Testability | T4 | One-of-each values can't catch swaps | A | §9.1 distinct counts 1–8, 1–5, 1–5; `Dashboard` |
| Testability | T5 | BOM site shift unobservable | A | §9.1 line-1 qualifier; §5.1 not-found warning asserted absent |
| Testability | T6 | Step 2 needs later code | A | step 2b compares SCM's own analyses; pins in 3 and 4; RSS in 2b, 4, 7; serial and candidate seams named |
| Testability | T7 | Checker can't derive `typeFile` | A | §10.2 probe emits file-scoped paths with its own code |
| Testability | T8 | Carry model not updated | A | §5.5 last paragraph; step 6b |
| Testability | T9 | Golden lists wrong | A | §9.3 table per step; option tested at snapshot level (§4, `SwiftStatsOptionTests`) |
| Testability | T10 | Fresh vs stored with the cross-check untested | A | §6.8; `CrossCheckTests` in step 7 |
| Testability | T11 | PBT departures and weak properties | A | §9.4: subsets by M7 identity on both sides with a meta-test, argument walks, `.soak` walk, mask model, calibration, reference in step 7 |
| Testability | T12 | Steps too large | A | §12: 2a/2b, 6a/6b, 8a/8b |
| Testability | T13 | Rules no test can reach | A | two 2-cycles; raw-string mappers and decoded SCM JSON (§9 intro); C99 pair asserted (§1.2) |
| Testability | T14 | Done-when gaps | A | §10.3 no exceptions; `diff` mode; probe describe vs `files`; multi-file probe |
| Testability | T15 | Diff fixture unusable | A | `TypeDiffTests` on in-memory pairs |
| Output/scope | O1 | Fan-out meaning and JSON name wrong | A | §2.1 `fanOut.headline`; side counts neutral (§8.1, §8.3) |
| Output/scope | O2 | PRD §6.6 skipped | A | §11 §6.6 bullet |
| Output/scope | O3 | Kinds checked for presence, not rightness | A | §6.3.1 module-value arithmetic and cycle SCC check; §10 step 3 audit; no exceptions |
| Output/scope | O4 | JSON object orders not kept | A | §6.6 and §8.3 arrays |
| Output/scope | O5 | Subsection can't print without `index` | A | §8.5 guard change; `MarkdownCouplingTests` T0 case |
| Output/scope | O6 | Reader can't follow the kind list | A | §6.3 group and meaning columns; §8.5 kind × side rows, no cross-family total |
| Output/scope | O7 | Item schema too loose | A | §6.6 endpoint and field tables; one family spelling and order; `overlapping` as member lists |
| Output/scope | O8 | Byte identity tests only a reprint | A | §10 step 4 two `--no-store` scans each |
| Output/scope | O9 | "Diffed" never judged; wrong warning | A | §10 step 5 diff and trend; checker `diff` mode; §8.2 reasons; `TypeDiffPBT` self-diff |
| Output/scope | O10 | Populations, names, limits in Markdown | A | §8.5 production nominal types, M7's name format, "NOM", 50-row caps |
| Output/scope | O11 | Cited output doesn't exist | A | §4 no header metrics line (section first line instead); §8.4 no footnote; §6.5 signal wording |
| Output/scope | O12 | Built beyond need | A | `crossCheck.types` dropped; `notProducedInM7b`; duplicated type facts dropped |

No finding was rejected. C10 is accepted with a different fix than the critique's: SwiftStats can't confirm `is_system` from M7's stored facts (`Index/ModuleEdges.swift:70` drops system modules before storage), so the design stores them (`indexSystemModule`) instead of reordering rules on an unconfirmed premise.
