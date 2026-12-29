# M7b: the user's decisions (2026-12-09)

> **Kept as written during the M7b build** (PR 34, merged 2026-12-10), with the last section added after the merge. The design it refers to is `Docs/m7b-design-v2.md`. The research files it names (`decisions-needed.md`, which held the evidence and alternatives behind each decision, `compare.md` and `critic.md`) were working files and were not kept.

All taken on the recommended option. Evidence and alternatives: decisions-needed.md beside this file.

- **D1. Packages.** SwiftInferProperties (79908525) and swift-collections 1.7.7 (1fafba02) gate the done-when. swift-argument-parser 1.8.2 (6a52f32) runs as an extra, non-gating package (plugin targets, cross-module index cycle).
- **D2. Levels.** Function, type and module values are all stored in tables and diffed: v7 function columns (added to diff's per-function metrics), a new per-type table with a per-type block in diff (diff schema 4 -> 5), module values as module-scope roll-ups plus an import-edge table.
- **D3. Index additions.** Add a `typeEdge` index table (from, to, reference-kind and implicit mask). No per-record call targets: fan-out, parameter counts, statics, singletons, WMC and LCOM4 are listed as "no index counterpart".
- **D4. Cross-check coverage.** Module pairs and module Ce/Ca/I, cycle membership, type edges, ce and caWithinModule as referrer sets.
- **D5. Carry.** Accept the refusal: existing T1 snapshots refuse to carry on a same-commit rescan because the index rule changed (rerun scan --index or --drop-index), following the where-comma key precedent.
- **D6. Kinds.** Every difference item gets a kind from a fixed, ordered list (compare.md's 22 plus pluginTarget and cross-module cycles via extension placement). Done when 0 items are `unclassified`. Markdown shows counts per kind with a few examples; JSON lists every item.
- **D7. #if.** Not evaluated; SwiftCodeMetrics' union of clauses stands; inactive-code differences are kind buildConfiguration.
- **D8. Abstractness and distance.** Deferred; PRD §7.6 amended to say SwiftCodeMetrics 0.3.0 doesn't compute them and its spec calls them experimental at most.
- **D9. Signals.** No new signal and no top sort in M7b; values in report, diff and trend only.
- **D10. Backfill.** Nothing special; older snapshots read "predates M7b".
- **D11. Display.** A restrained Markdown "Coupling (T0)" section (module table, syntax cycles, top N types by ce, WMC, LCOM4 > 1); the cross-check under "Build and index" as counts per kind with examples; JSON holds every value and difference item. No per-function table.
- **D12. Ownership.** Values belong to the `swiftstats` collector, like complexity; MetricsInfo gains couplingDefinition, platformTable and swiftSyntax.
- **Designer defaults.** All 17 in decisions-needed.md ("Defaults a designer can adopt without asking") are adopted, as corrected by critic.md.

## Decided 2026-12-09, after design v2

- **Build approved.** The user approved m7b-design-v2.md and asked to start the build.
- **noSyntaxValue** is added as a 26th listed kind (group A, "no counterpart on one side").
- **The checker's probe** is committed as a multi-file package under Scripts/coupling-probe/, one declaration per file, built only in scratch copies.

## Decided 2026-12-10, during the build

- **E5 → localTypePlacement.** The user chose a 27th listed kind, `localTypePlacement` (group C, "a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type"), using design §9.1 E5's recommended rule: an index-only edge A → B is explained when a syntax edge L → B exists (full identity, before §6.2's merge) from a local type L whose `localTo` record belongs to A; member bits don't matter, as in rule 13. The syntax-side twin (a syntax-only edge from a local type whose key isn't shared, explained by an index edge from L's owner) gets the same kind. No mask bit, no storage change.
- **Not implemented in steps 9 and 10, the audits or the final review of the running build.** A dedicated step after the build adds it as its own commit (model, rules, checker, reference, tests, `fixtureClassified` no longer a known issue, docs and PRD counts 26 → 27). Until then the fixture's 2 unclassified items are expected; reviewers and auditors should note them as pending under this decision, not as a defect.

## Decided 2026-12-10, after the merge

- **Rule 13's owner is confirmed as built.** The user keeps the wider owner that step 11's review and the audit gave `localTypePlacement`, in place of the narrower "a local type whose `localTo` record belongs to A" above: the type M7 credits, through the four steps of design §6.3 row 13 that give an owner: the `localTo` record's type; else, when the innermost record holding the local type is a type's, the one key that stands on it, and none if no key or two do; else (an extension's record, or none) the first type up the `parentKey` chain; else, under an extension, the type the extension names in the local type's own target. A local type in a free function has no owner. No code changes.
- **The design and this file are kept** under `Docs/`, as `m7b-design-v2.md` and `m7b-decisions.md`.

## Decided 2026-12-11

- **A merged type's primary record follows the walk's file order** (option (a) of the NFD twin found by the M7b property tests, round 2): design §3.2's primary record is the first by file in `NFC.precedes` order, `CodePointOrder` breaking ties, then start line and column, so its kind, file and line come from the declaration SwiftCodeMetrics reads first, and the kind warning never fires on a twin across `Ze\u{301}ro.swift` and `Zf.swift`. Every other "first" keeps `CodePointOrder`.
- **A local type's `typeFile` is `''` unless the local type itself is `private` or `fileprivate`** (option (a) of the question the M7b property tests, round 2, raised): as SwiftCodeMetrics' `key.file` (Spec §2.2, "The file path is added only when the type is `private` or `fileprivate`"), a local declared in a method of a `private` family has `typeFile` `''`, today's behaviour, and design §3.6 says so. No code changes.
- **The cycle key names its last tie-break** (Q12 of the M7b property tests, round 2): design §6.7's key for `cycles` is the first member's parts, then the size, then every member's parts, as the product has sorted them since step 7. Only the design's words change.

## Decided 2026-12-16

- **D6's list gains `attributeName`, a 28th listed kind** (issue 40): group C, row 16, for a type named as an attribute, which SwiftCodeMetrics makes no type edge for except on a stored property. The user chose a kind of its own over widening `signatureExpression` to cover an attribute's name as well as its arguments. The index records where the mention sits (a new mask bit), so the `edges:` rule is `v2` and a stored T1 snapshot needs one `scan --index` (D5's consequence again). Design erratum E10 has the rule.

## Decided 2026-12-18

The owner took the recommended option on each question the M7b property tests, round 2, left open.

- **A type with an escaped name joins, and is stored in its record's spelling** (option (b)): the join compares names without backticks, and the stored `typePath` is SwiftCodeMetrics' path as the type record spells it (`` `Default` ``, and `` `Default`.Inner `` for a type nested in it), so both sides of the cross-check agree. No stored record name changes. The alternatives were to drop the backticks in the join only, which would have left the cross-check two spellings of one type, or in the type record's name, which would have changed stored names and M7's identity. Design erratum E12 has the rule.
- **`cePackage` counts scanned targets** (option (a)): the index side counts only `package` edges to a target with Swift sources, SwiftCodeMetrics' definition, so importing a C target makes no difference. Not taken: a listed kind for such a value, counting every declared target on the syntax side too, and a Known limit. Design erratum E13 has the rule.
- **A key in two canonically equal spellings is written in the one that comes first in code point order** among the facts that hold it, whatever the facts' order (option (a)). Not taken: always writing NFC, keeping two keys, and a Known limit. The product, the references and the checker follow one rule, and the checker merges such keys as the product does. Design erratum E14 says which facts hold a key and where it is written.
- **A merged syntax edge's `targetClass`** is the class of the first edge in identity order (option (a)), as the product and the checker already have it; design §6.2 says so. No output changes. Not taken: the class of the edge whose place is shown, null when the classes differ, and leaving it unsaid.
- **Three Known limits** (`Docs/m7b-results.md`), with no change to the code: a type record stored twice from code that doesn't parse in a skipped `#if` block; the second of two local types of one name in stored properties' initial values, which joins no type record; and files left out by `excluded:`, whose module pairs and values are `unclassified`. Not taken: skipping a declaration whose keyword is missing; taking only records inside the type the key names, or handing records out in source order; leaving excluded files' units out of the cross-check, or a listed kind for them. (The second local type joins its record since 2026-12-25, found by the initial value its key names. An excluded file no longer counts for the index's module edges since 2026-12-26, issue 54, so its pairs and values are no difference.)
- **The primary record's fallback to a type's last name component** stays the Known limit erratum E11 made it. Not taken: skipping records another type on the line names, taking only records inside an extension's, and storing each record's column.
- **Three points of wording:** an `unclassified` value's `explainedBy` is empty (design §6.3.1), a syntax cycle with a member in a test target isn't compared (§6.2.5), and in an item's sort key a text listed in NFC comes before one in code point order (`CrossCheckOrder`). The code already did all three.

## Decided 2026-12-18, the questions the rulings above left

The owner took the recommended option on each of the seven. The Known limits are in `Docs/m7b-results.md`.

1. **M7's nesting when an extension leaves out its type's backticks** stays a Known limit: M7 reads `Loose.Pin` as not nested in `` `Loose` ``, and counts edges and a cycle it leaves out for plain names. Not taken: comparing the paths without backticks, and taking nesting from the index's `childOf`. (Both are done since 2026-12-24: the type edges and cycles take nesting from the index, hidden coupling and dead code from paths without backticks.)
2. **One type spelled with and without backticks** stays a Known limit. Not taken: comparing keys without backticks.
3. **A local type in a method of such an extension**, which has no owner for rule 13, stays a Known limit. Not taken: looking the owner up without backticks.
4. **A container's description in two canonically equal spellings** is written in the one that comes first in code point order among the rows merged into the one referrer (option (a)), as a type's key is among its facts. Not taken: two referrers, and a Known limit. The product, the references and the checker change together; design erratum E14 has the rule.
5. **A module's name in two canonically equal spellings** becomes a Known limit (option (c)), with no change to the code. Not taken: the rule of 4, and the manifest's own spelling.
6. **Another module's raw type name, which SwiftCodeMetrics splits at its dots**, stays a Known limit, to be fixed in SwiftCodeMetrics when it is next changed.
7. **`coupling-check.py syntax` and a private type's extension** (option (a)): the checker takes a type declared in such an extension as file-scoped, as the scan and SwiftCodeMetrics do. No change to the product. Not taken: leaving it and noting it.

## Decided 2026-12-18, the questions the answers above left

The owner took the recommended option on each of the three. The Known limits are in `Docs/m7b-results.md`.

1. **A type in a short getter or a closure of a private extension** (option (a)) is local, so it doesn't make a type of its name in the same file file-scoped: `FileScopedTypes` leaves out accessors and closures as it leaves out function bodies, and as the type records do. It changes the stored identity of such a namesake, M7's included, and the keys of the functions in its extensions (PRD v0.2.30). SwiftCodeMetrics' walk has the same gap and isn't changed here. Not taken: a Known limit.
2. **A type in an extension that spells its private type another way** (`extension Core.Same`, a typealias, generic arguments, the declaration's backticks left out) is stored without its file, which becomes a Known limit, with no change to the code. Not taken: resolving the extended type in SwiftStats and in SwiftCodeMetrics together. One library alone would only bring disagreements.
3. **M7's one `typeEdge` row for two containers spelled in two canonically equal ways**, when both name one USR, becomes a Known limit, and `coupling-check.py edges` merges the two as M7 does. The product doesn't change. Not taken: the first spelling in code point order in M7's row too, which changes stored rows and so the `edges:` rule's version; and two rows, which changes M7's referrer counts. (Since 2026-12-24 M7's row has the first spelling in code point order, and the rule's version changed with it.)

## Decided 2026-12-19, the questions the answers above left

The owner took the recommended option on each of these.

1. **SwiftCodeMetrics' own walk for file-scoped types** leaves out code blocks only, so a type in a short getter or a closure of a private extension still makes its namesake file-scoped there. It is to be fixed in SwiftCodeMetrics, as it was here: accessors and closures are left out too (SwiftCodeMetrics issue 16). SwiftStats stays on SwiftCodeMetrics 0.3.0, so until it takes a release with the fix, the scan keeps warning about a type declared in an extension of such a namesake (PRD v0.2.30). Not taken: a limit. SwiftCodeMetrics 0.3.1 has the fix, released on 2026-12-20 and pinned since, so the warning is gone (PRD v0.2.32).
2. **A function of a type local to a closure in an attribute's argument** (`@Wrapped(make: { struct Wrap { … } })`) is local: it is keyed under the attributes of the variable, global or type, with SwiftCodeMetrics' text, and has no type path (PRD v0.2.31, issue 72). It has no parent record either, where the issue asked for one: a variable or a type is no record, and a function in a stored property's initial value has none for the same reason. (Since 2026-12-24 its parent is the innermost function around the declaration, when there is one; PRD §6.1.) Not taken: a Known limit.
3. **`index-check.py usr` and a container in two canonically equal spellings**: the mode counts the two as one referrer, as M7 and `coupling-check.py edges` do. It covers what M7 merges: a type's referrers, a function's, and the names in `testReferrers`. The product doesn't change. Not taken: leaving the mode to fail on such a package.
4. **Two types with Objective-C USRs whose names differ in canonical form alone** (`@objc` types, and classes that inherit from `NSObject`), which M7 takes as one type because their USRs are canonically equal, become a Known limit (`Docs/m7b-results.md`), and `coupling-check.py edges` and `index-check.py usr` merge them as M7 does. The product doesn't change. Not taken: telling USRs apart by their scalars in M7, which touches every table keyed by USR. (Superseded on 2026-12-22, below.)

## Decided 2026-12-22, Objective-C USRs (issue 71)

The owner asked for issue 71 to be fixed, which supersedes item 4 above.

1. **USRs are told apart by their bytes**, in M7's tables, dead code, hidden coupling, the cross-check, `diff` and both checkers. Two types with Objective-C USRs whose names differ in canonical form alone are two types. The report's JSON and the store keep USRs as text, and no rule version changes: only a package with two such types gives other results, and results stored before need `scan --index`. Two types that `@objc(Name)` gives one name share a USR byte for byte and stay a Known limit (`Docs/m7b-results.md`).

## Decided 2026-12-22, owners with Objective-C USRs (issue 111)

The owner asked for issue 111 to be fixed.

1. **A member with a Swift USR whose type has an Objective-C one** (`class Panel: NSObject`) has that type as its owner in hidden coupling. The type's Swift mangling, which begins the member's USR, is worked out from its module and name (`MangledTypes`), so results already stored need no new scan. `index-check.py signals` reads the module and name from the demangler instead.
2. **An `@objc` member of an extension** has the type its own USR names (`c:@CM@App@Lib@objc(cs)Panel(im)poke`), so one in another target, or by a typealias, is owned too. The issue didn't list this case; it gave the same false pairs.

Not taken: the issue's own suggestion, the type at the member's target, type path and file. It would leave out members of extensions in other targets.

## Decided 2026-12-23, types in brackets and references in an `#if` (issue 147)

The issue asked for both.

1. **A type written in sugar in an expression** (`[Release].self`, `[Release]()`, `Release?.self`) is a reference. The fix is in SwiftCodeMetrics 0.3.2, whose coupling definition is `coupling-4`. Before a call, `.self`, `.init` or an upper-case member, the name counts as any other does. Before another member (`[EPERM].contains(code)`) it counts only when the module declares a type of that name, since a constant can stand there too. Not taken: counting every upper-case name in brackets, which would add C constants to the external and unresolved names.
2. **A syntax-only edge no rule explains is `buildConfiguration`** when every reference behind it is in an `#if` (design erratum E15). Not taken: trying it before the other rules, which would relabel edges that have a kind; and evaluating the conditions, which D7 rules out.

## Decided 2026-12-22, two accepted limits fixed (issue 70)

The owner asked for issue 70 to be fixed, which supersedes two Known limits of 2026-12-18.

1. **A typealias whose raw name ends in a dot and its target's name** (`` typealias `t.Foo` = Out.Foo ``) reads as an alias. SwiftCodeMetrics spells a reference without its backticks, so the last name of a dotted spelling is read from the source at the reference's offset, in files that hold a backtick (`TreeOffsets.lastName`). `coupling-check.py` reads it from the file's bytes.
2. **A type in code that doesn't parse** has one record, where it is written. swift-syntax keeps a misplaced attribute (`let @Foo({ struct Crate {} }) x = 1`) as unexpected code and adds a copy whose every token is missing, and both were walked. The copy is taken out as the file is parsed (`MissingAttributes`), for functions and SwiftCodeMetrics' walk too. The edges of a type written there may not be stored: SwiftCodeMetrics doesn't take it as a local type, so it joins no record, and the scan warns. Nor does the code in such an attribute count towards the complexity and fan-out of the function that holds it, or give that function's type an edge, as it did through the copy: SwiftCodeMetrics skips unexpected code by its definition for a file that doesn't parse, and marks the function as having syntax errors.

## Decided 2026-12-26, a type named at home and in an extension abroad (issue 174)

Superseded on 2026-12-28 (below): the mask has the bit now.

The property tests of the cross-check found the shape. The owner took the recommended option.

1. **A type named at home where SwiftCodeMetrics doesn't read it, and plainly in an extension of the naming type in another target**, stays as it is: the edge and its referrer are `unclassified`, and it is a Known limit (`Docs/m7b-results.md`). No code changed, and `CrossCheckMixedPlacementTests` stays pinned.

Not taken: letting rule 11 take a mask with both placements when, its plain bit aside, another rule explains it, which would also hide a plain mention at home that SwiftCodeMetrics missed; and a new mask bit for a plain mention abroad, so that the rules can tell the two apart. The bit changes the `edges:` rule, so packages scanned before would need `scan --index` again; issue 174 keeps it as a possible fix.

## Decided 2026-12-27, the index's two lists beside a run without an `edges:` rule

The property test of the report's round trip found that the reader's comment and its code disagree. The owner took the recommended option.

1. **`CrossCheckFacts(report:)` reads `index.typeEdges` and `index.systemModules` whenever the block holds them**, whatever the run's options. A scan writes them exactly when its run held an `edges:` rule (design §5.4), so the two readings differ only on a report no scan writes, and no output shows it. The code stays, the comment is corrected, and an example states what is read (`edgesWithoutTheOptionAreRead`).

Not taken: going by the run's options in the reader too, a second check of a rule the scan already keeps.

## Decided 2026-12-28, a local type in a local type's stored property (issue 189)

The owner asked for issue 189 to be fixed. The issue listed three ways; this is a fourth, found by scanning about 200 shapes to see what the index credits.

1. **A local type in the initial value or attributes of another local type's stored property** has that other type's owner (design erratum E16), at any depth. Outside every function and type, the outermost local type is the owner. It is what M7 credits, so row 13's sentence and its steps agree again.

Not taken: reading the enclosing function out of SwiftCodeMetrics' key, which gives the same owner with more to parse; having M7 credit the outer local type, which would change stored type edges; and a Known limit, which the notes on the property tests had recommended.

## Decided 2026-12-28, three gaps in the cross-check's rules (issue 174, and issue 146's list)

The owner chose to fix issue 174 together with two items of issue 146's list that lie in the same code, knowing that packages scanned with `--index` need `scan --index` again. Design erratum E17 has the rules.

1. **A plain mention in an extension abroad has its own mask bit**, the fix the decision of 2026-12-26 left possible. An edge with a mention at home that SwiftCodeMetrics doesn't read, and a plain one abroad, is `extensionPlacement`. A plain mention at home still stops it.
2. **A local type's family reaches every type around it**, not only the nearest, unless a type on the way shares its key with another.
3. **Where the index has the local type's edge too, `localTypePlacement` needs a mention that its declaration can hold in the owner's**, so an owner's default value, qualifier or member keeps its own kind.

## Decided 2026-12-27, an enum case pattern's base, and the `edges:` rule is `v6`

Preparing the property test of the site classes showed that the scan read an enum case pattern's base (`Plain` in `catch Plain.missing`) as a qualifier. Design erratum E7 calls it plain, or a signature in a default value, so this is a fix and no new ruling (§5.3, corrected under E7).

1. **The rule's token moves from `v5` to `v6`**, since stored masks change. Its words stay `v5`'s. Each package with stored index results needs one `scan --index`, as with `v2` to `v5`. (Erratum E17's change of 2026-12-28 came onto the main branch first and is `v5`.)

## Decided 2026-12-27, the site of a type before a member (design erratum E18)

The same work turned up shapes the design's words class against their meaning or don't name. The owner took the recommended option for each. They are part of `edges: v6`.

1. **An explicit initialiser names no nested type.** `Ledger` in `Ledger.init(count: 1)` has the class it has in `Ledger(count: 1)`, so in a default value its edge is `signatureExpression` and no longer `qualifierReference`. Not taken: keeping the qualifier and saying so in step 2.
2. **An enum case pattern's base is the mention's token whatever it spells**, when the index files an enum case at the case name: `Boxed` in `catch Boxed<Int>.missing`, and a typealias in `catch Plainly.missing` and `catch Outer.Away.missing`. The warning that such mentions "had no token at their position" ends, and in a default value their edge is `signatureExpression` and no longer `unclassified`. Not taken: reading through generic arguments only, which leaves the typealias; and a Known limit.
3. **A nested typealias's base is a qualifier in an expression**, as it is in a type: `Depot` in `Depot.Away.make()`, `Depot.Away.self` and `catch Depot.Away.missing`, whatever `Away` stands for. Its edge is `qualifierReference` and no longer `unclassified`. Not taken: a Known limit.
