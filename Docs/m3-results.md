# M3 results

**Date:** 2026-11-19 · **Toolchain:** Apple Swift 6.4.2 (Xcode 27), macOS 27.2 SDK · **Machine:** Apple M3, 8 cores · **Git:** 2.54.0 (Apple Git-157) · **Tools:** SwiftLint 0.65.1, GRDB 7.12.0

M3 scope (PRD §11): the history collector (churn, stability, change-coupling pairs, bug-fix density, reverts), `backfill`, `top` and `trend`, and five signals: hotspot, bug-prone, unstable fixes, safe to leave, and tests not keeping up (by test file name). The design is PRD v0.2.9: §6.2, §7.13, §8, §9, §10 and §10.1.

## Done-when

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | On two repos, the top 20 hotspots are labelled and at least 12 are judged worth attention; the labels are kept as a test fixture | **Met** | The owner labelled both lists on 2026-12-03, and the labels are kept in `Tests/Fixtures/HotspotLabels/`. SwiftInferProperties at `7990852508`: 12 worth attention and 8 not, exactly at the bar. SwiftProjectLint's rules package (`Packages/SwiftProjectLintRules`) at `6477efac57`: 14 worth attention and 6 not. All 20 in each list are members of the top 10%. `swift test --filter LabelFixtureTests` passes; `LabelFixtureTests.hotspots` checks for at least 12 `worth` labels in each list. With `SWIFTSTATS_LABEL_REPOS=1`, `LabelFixtureTests.recompute` rebuilds both lists from the repositories and checks that no unlabelled entry is in either top 20 and that at least 12 are labelled `worth`. |
| 2 | A backfilled trend of stripped lines and median complexity is produced for one repo | Met | `swiftstats backfill --weekly` on SwiftInferProperties scanned 29 commits in 3 min 8 s, with 0 failed. One commit (`e0f692ed88`) was scanned with its `.swift-version` pin removed. `trend fileLength.total --part production` and `trend cognitive.median --part production` are below. |

### The backfilled trend (SwiftInferProperties, production code)

Stripped lines grew about 6.6×, from 10,520 to 69,473. Median cognitive complexity stayed at 1 in every snapshot, and the 90th percentile stayed at 5. The code grew a lot without its typical function getting harder to follow. No point is marked as a break: one build scanned every commit.

| Commit | Date | Stripped lines | Median cognitive |
|---|---|---|---|
| `80968c492e` | 2026-05-03 | 10,520 | 1 |
| `7f32ac4116` | 2026-05-17 | 28,887 | 1 |
| `dc4dd98d1b` | 2026-06-14 | 28,581 | 1 |
| `bfe27ec356` | 2026-07-05 | 34,784 | 1 |
| `ccee70f105` | 2026-08-02 | 50,173 | 1 |
| `6e172c88fe` | 2026-08-30 | 56,787 | 1 |
| `f87bb2417c` | 2026-10-04 | 62,326 | 1 |
| `e0f692ed88` | 2026-10-11 | 67,190 | 1 |
| `7990852508` | 2026-11-14 | 69,473 | 1 |

The table shows 9 of the 29 weekly points. `trend` prints all 29.

## What M3 adds

- **History in every stored scan.** `scan` reads history for the commit it scans, unless `--no-history` is given. `--no-store` stays git-free. History is read from the repository, never from the scanned directory, and is anchored at the commit's committer date, so a commit's history reads the same whenever it is scanned. It comes from one `git log` walk with every output-changing setting pinned on the command line. Every changed file version is parsed with the scan's own rules, through `git cat-file --batch`, and functions are traced through renames and moves. Each family records its least certain link (`tracedBy`). Scan JSON is now `schemaVersion: 5`.
- **Per family:** changes in the window (sweeps aside), sweeps, all-time changes, first seen, last changed, fixes in the window and all-time, fix rate, an age-weighted fix score, reverts, repeated fixes, and how many changes also touched a test file matching by name. Change-coupling pairs are kept in the JSON.
- **Signals** in `report` (report JSON `schemaVersion: 2`), with `swiftstats top <signal>` ranking every candidate with a score above zero and marking the members.
- **`swiftstats trend <metric>`**: a roll-up number over the clean snapshots of HEAD's first-parent line, with breaks where the numbers stop being comparable.
- **`swiftstats backfill`**: past first-parent commits, either every Nth or one per ISO week, exported like `diff`'s and scanned without history. Tools are left out unless `--with-tools` is given.
- **Store migration v2**: the `historyRun` and `familyHistory` tables.
- **`Scripts/label-sample.py`** writes the label fixtures, and keeps any labels already filled in when it is run again. Since v0.2.19 it refuses, before writing anything (hotspot labels included), when `FixLabels/<name>.json` holds labels and its recorded history options differ from the scan's. Files written before v0.2.19 always differ, since they join each pattern list with ` | `; move such a file aside to resample.
- **`Scripts/fix-window.py`** (v0.2.19) writes each fix-label window as `FixLabels/<name>.window.json`, with read-only `git log`: every commit's hash, time, subject, body and Swift file count, so tests classify the window without git. **`Scripts/fix-holdout.py`** (v0.2.19) draws the blind holdout sheets `FixLabels/<name>.holdout.json` and `<name>.holdout-second.json` from those windows, with no git at all. See "Per-repository fix patterns" below.

## History on the labelled repositories

Release build, in place, from a clean checkout.

| Package | Commits (in window) | Families | Traced by key | History | Whole scan |
|---|---|---|---|---|---|
| SwiftProjectLintRules `6477efac57` | 467 (196) | 2,472 | 81% (plus 15% file-scoped key) | 1.8 s | 8.0 s |
| SwiftInferProperties `7990852508` | 1,512 (396) | 13,499 | 86% | 4.9 s | 20.5 s |

The less certain links on SwiftInferProperties:

| Link | Families |
|---|---|
| `same-name` | 620 |
| `body-hash` | 483 |
| `file-scoped-key` | 465 |
| `similar-body` | 245 |
| `module-moved-key` | 46 |

Both repositories merge by `merge`. There were 5 sweeps on the rules package and 13 on SwiftInferProperties.

The labels are the owner's. On 2026-12-03 the owner labelled all 100 items, 20 hotspots and 30 commits per repository, from a sheet that showed each hotspot's source and `git log -L` history at the pinned commit, and each commit's message, file list and Swift diff. A second-labeller review followed: independent AI reviewers raised disagreements, and an agent argued for the owner's call on each. The owner accepted the 14 label changes that survived, 2 hotspots and 12 commits, along with corrected notes.

Most top hotspots were judged worth attention. On the rules package the top two, in large syntax visitors that keep being revised (`NonInjectedNondeterminismVisitor` and `ConcreteTypeUsageVisitor`), are worth attention; the third, `DirectInstantiationVisitor.isServiceLikeCall`, is not. On SwiftInferProperties the top five are all worth attention: the interactive triage stubs, `InteractiveTriage.totalityStub` and `handleAccept`, then `StubApplicationArity.declineReason`, `GuardDomainRebinding.scan` and `ConstructionUniverse.walk`.

Most notes on worth-attention items give length and complexity as the reason. Two name defects. `projectTypeGenerator` is an order-sensitive fallback chain that needed an ordering fix (`3dc867d3`), and its resolver and syntaxNode lookups are written out twice. Both later edits to `CalleeReference.call` fixed wrong generated Swift. Two not-worth notes, both on the rules package, say why: `isServiceLikeCall` is mostly comments around a flat list of documented exemptions, unchanged since early September, and `UndeclaredTargetDependencyVisitor.report` changed only on the evening its rule was written, mostly in message strings. The other 12 not-worth labels have no note.

## Fix detection

PRD §13 asks for the precision and recall of fix detection on a hand-labelled sample per repository. `Tests/Fixtures/FixLabels/` holds the commits that match the default `history.fix_patterns`, plus a systematic sample of the unmatched ones, 30 commits per repository. The owner labelled each `fix` or `not-fix` on 2026-12-03. The window is every non-merge commit in the 90-day window that touches a `.swift` file under the package. That is a little more than the history table's 396 and 196, which count only commits that changed a file a target compiles.

| Package | Commits in window | Matched | Excluded | Counted | Counted that are fixes | Unmatched sampled | Sample that are fixes |
|---|---|---|---|---|---|---|---|
| SwiftInferProperties `7990852508` | 436 | 3 | 1 (sweep) | 2 | 2 | 27 (every 16th of 433) | 14 |
| SwiftProjectLintRules `6477efac57` | 197 | 3 | 2 (by subject) | 1 | 1 | 27 (every 7th of 194) | 14 |

The exclusions were right. All three excluded commits are SwiftLint cleanups, labelled `not-fix`: `3477f68c` on SwiftInferProperties, and `f4bd4c3a` and `73137741` on the rules package. Every counted commit is a fix, so precision is 100%, but on 2 and 1 commits, too few to mean much.

Recall is an estimate from the systematic sample. In each repository 14 of the 27 unmatched commits sampled are fixes, about 52%. Scaled to all unmatched commits, the patterns miss about 225 of 433 on SwiftInferProperties and about 101 of 194 on the rules package. Recall is then about 2 / (2 + 225) ≈ 1% and 1 / (1 + 101) ≈ 1%.

So the default patterns barely find fixes in these repositories. Their subjects rarely use fix-style words; a fix is often written as the behaviour it corrects, such as "Stop reporting a clock read as an extractable pure kernel". With the defaults, the bug-prone and unstable-fixes signals see almost none of these repositories' fixes, so since v0.2.19 each has its own lists (next section). `LabelFixtureTests.fixes` checks that every commit is labelled and computes precision from the fixture's stored flags. Until v0.2.41, `FixDetectionPinTests` classified each whole window under the defaults and reproduced this table: the commits matched, excluded and counted, the tally against the labels, and the recall of about 1%.

### The defaults since v0.2.41 (issue 179)

The section above and the per-repository section below are of the defaults of their date: where they give the defaults, or say what leaving a key out means, they mean those of v0.2.19. Since v0.2.41 the defaults also read the branch a commit was merged from, its pull request's title and a `Fixes #N` line in its body, and no longer take `bug` or `regression` anywhere in a subject for a fix (PRD §7.13).

- **Against the owner's labels** (the 60 above): 7 of the 31 fixes are found, where 3 were, and 1 of the 29 commits labelled `not-fix` is counted, where none was. So the defaults still miss most fixes of these two repositories, whose branches seldom say `fix`, and their own lists below are still worth having.
- **Against 300 commits of six repositories**, a sample of each kind of evidence (a fix branch, a title, a `Fixes` or `Closes` line, a subject, none) labelled by Claude from the message and the diff, without being told the kind: scaled back to all their commits, about 95% of the commits counted are fixes and about 61% of the fixes are counted, where the old defaults had about 87% and 4%. The rule was chosen with these labels, and they aren't the owner's, so take the figures as the reason for the choice and not as a measurement of it.
- **By kind of evidence**, the share that were fixes: a fix branch alone 80%, most of the others being lint cleanups on a branch the exclusions now leave out; a branch and a `Fixes` line 97%; a title 89%; a subject 88%; a `Fixes` line alone 79%; a `Closes` line alone 78%, which isn't a default; no evidence 39%.

`FixDetectionPinTests` classifies windows recorded without their merges, so its pins show only what the subject and body defaults count: 10 SwiftInferProperties commits, a recall of about 4%, and still 1 on the rules package.

### Per-repository fix patterns (v0.2.19, provisional)

Each labelled repository now has its own lists in `Tests/Fixtures/FixLabels/<name>.swiftstats.yml`. The product's defaults are unchanged. **Every number in this section is in-sample.** The 30 labels per repository were read while the lists were written, so they are spent as a design set. Treat the figures as the design sample's estimates, not a measurement, until the holdout below is labelled.

**How to use them.** Scan a scratch clone of the repository rather than the working copy, since a scan writes `.swiftstats/` into the package (and, until issue 61, SwiftPM's `.build`). The package is `.` for SwiftInferProperties and `Packages/SwiftProjectLintRules` in a clone of SwiftProjectLint:

```sh
swiftstats scan <package> \
  --config <SwiftStats>/Tests/Fixtures/FixLabels/<name>.swiftstats.yml \
  --store <a store outside the clone>
```

Pass the same `--config` and `--store` to `report`, `diff`, `top` and `trend`. `--config` is read instead of the package's own `.swiftstats.yml`; neither repository has one at its labelled commit. Keep a separate store. A rescan of the same commit and tree replaces the stored snapshot, and the two pattern sets record different history options, so their history never compares. The other way is to copy the `history:` lists into the repository's own `.swiftstats.yml`. A configured list replaces the default list, so each file repeats the four default subject patterns. Leaving a key out keeps its default.

**What the files hold.**

| Package | Subject patterns | Subject exclusions | Body patterns | Body exclusions |
|---|---|---|---|---|
| SwiftInferProperties | the 4 defaults, plus 3 corrective forms: `^(stop\|never\|do not\|don't)`, `stops`/`stopped`/`again`/`wrong`/`broke`/`broken`/`crash…`/`uncompilable`, and "cannot compile" or "never compiled/got/carried" | the defaults | a `Fixes #N` line | none |
| SwiftProjectLintRules | the 4 defaults, plus 11 of this author's corrective forms: "Stop reporting/claiming/…", "is not a", "only when", "at all", exempt and skip, "report only", "actually"/"already", ", not a", a `Rule Name: ` prefix other than "Add", "through a typealias", "Read … through/as" | the defaults of that date, with `warnings?` narrowed to `warnings` (so not the later one for reverts, PRD §7.13) | 6: a `Fixes #N` or `Closes #N` line, hash-seed or hash order, "was reported as" or "flagged because", "was a false positive", "reported the wrong" or "wrong finding", and "stayed silent" or "never reported" | a line starting "No behaviour change" |

The `warnings` narrowing keeps "Stop reporting every wire in a composition root as its own warning", a correction to the findings, while both labelled SwiftLint cleanups stay excluded.

**The body keys.** `history.fix_body_patterns` and `history.fix_body_exclude_patterns` are new in v0.2.19 (PRD §7.13, §10.1). A commit is a fix when its subject matches a fix pattern or its body matches a body pattern, unless its subject matches an exclusion or its body matches a body exclusion, and it isn't a sweep. Each list reads only its own text. The subject patterns never read the body, since "fix" is common in prose there: a word starting "fix" is in 155 of SwiftInferProperties' 436 window bodies and 62 of the rules package's 197. The body is git's `%b`, with trailers such as `Co-Authored-By:` kept. It usually ends in a line break; two GitHub squash merges on SwiftInferProperties don't. In body patterns `^` and `$` match at each line. Both keys default to `[]`, so default classification is unchanged. Neither file's body lists match a trailer, and a test checks that. The report lists a commit a fix pattern matched but a body exclusion vetoed as `excluded-body`, a new value of the existing `excluded` field. There is no new report field and no scan `schemaVersion` bump.

**The measurement (provisional, in-sample).** The labels' commits, and every unlabelled commit the lists count, were read against the fix definition below.

| Package | Lists | Counted in the window | Labels TP/FP/FN/TN | Precision, estimated | Recall, estimated |
|---|---|---|---|---|---|
| SwiftInferProperties (436 commits) | defaults | 2 | 2/0/14/14 | 2 of 2 | about 1% |
| | the file's subject lists only | 27 | 7/0/9/14 | about 85% | about 10% |
| | **the file** | **33** | **8/0/8/14** | **about 85%** | **about 12%** |
| SwiftProjectLintRules (197 commits) | defaults | 1 | 1/0/14/15 | 1 of 1 | about 1% |
| | the file's subject lists only | 82 | 12/1/3/14 | about 94% | about 76% (59% of 130) |
| | **the file** | **98** | **14/1/1/14** | **about 96%** | **about 92% (72% of 130)** |

- **Precision** combines the labels with agent eye-reads of every unlabelled commit counted. On SwiftInferProperties, 7 labelled fixes plus about 16 of the 20 unlabelled subject matches gives about 23 of 27. Readers disagreed by 10 to 15 points, so read each figure as ±10–15.
- **Recall** is post-stratified: the commits counted, times precision, over the window's estimated fixes. The estimate comes from the labels: 2 + 14 × 433 / 27 ≈ 226.5 on SwiftInferProperties and 1 + 14 × 194 / 27 ≈ 101.6 on the rules package. The table above uses the same formula, which is where "about 1%" comes from.
  - On the rules package, a second reading of 31 unmatched commits put the window's fixes nearer 130 (111 to 148), hence the bracketed figures.
  - So the rules package's recall rests mostly on that total: about 92% of the labels' 102, which suggests 102 is low, about 72% of 130, and about 64% of 148. Its precision is less in doubt: the table's figure is about 96%, and the research's reading of its subject lists, allowing for reader error, put it at 85 to 98%.
- **The body patterns' share.**
  - SwiftInferProperties' `Fixes #N` line adds 6 commits: 1 labelled fix, and 4 of 5 unlabelled read as fixes (90% Wilson interval 44 to 95%). Two of those four are judgement calls: `1a64684a6a` writes comparator stubs where accept printed "no stub writeout available", the same shape as a labelled fix; `8c9fbc3a86` removes wrong arity declines. Read the other way, it is 2 of 5. `73c2b97dd4`, a feature closing an issue, is the known false positive.
  - The rules package's body patterns add 17 commits: 2 labelled fixes, and all 15 unlabelled read as fixes (85 to 100%). Its body exclusion drops one subject match, the refactor `64ed68a76a` ("No behaviour change").
- **Before the window**, among the commits that touch Swift files, the counts rise from the defaults' 39 to the file's 52 of 1,141 on SwiftInferProperties and from 18 to 50 of 272 on the rules package. The body patterns add none there on SwiftInferProperties. On the rules package they add 5, of which 4 read as fixes. That is in-sample too: one pattern was narrowed after reading them.
- **The ceiling on SwiftInferProperties.** Its author writes a fix as the behaviour it corrects ("Follow a precondition one hop through a helper call"), and identical subjects carry both labels ("Pin SwiftPropertyLaws 4.10.0" is a fix; 4.9.1 and 4.8.0 are not). At 80% precision or more, a message regex tops out around 10 to 15% recall there.
- **The pins.** `FixPatternConfigTests` loads each file as `--config` does. It pins the exact lists, a window commit that only a body pattern counts for each body pattern (one for SwiftInferProperties, six for the rules package), and the check that no trailer matches. `FixDetectionPinTests` classifies each window under each file with the real classifier, sweeps included, and pins the count, the tally and a recall computed with the labels' own precision: 0.146 on SwiftInferProperties, where 8 of 8 counted labels are fixes, and 0.900 on the rules package. These are regression pins, not bars, and not estimates to quote; the eye-read figures above are the estimates.

**What was rejected, and why.**

- **Changing the product's defaults.** The proposed default exclusions would misfire in ordinary repositories: `\bforce unwraps?\b` excludes "Fix crash from a force unwrap…", and a `^(file|document|…)` opener excludes "Document picker crashes on…". The defaults stay as they were.
- **Adding configured lists to the defaults.** A configured list still replaces the default list, and `[]` still means none.
- **On SwiftInferProperties:**
  - ", not" in the subject reads 38 to 48% fixes before the window, at or below the 52% base rate ("… it is ours, not Apple's").
  - Inverted openers come out at about 50 to 55%.
  - The research's body terms come out at about 65% and count 135 window commits.
  - `Closes #N` here also closes proposals and bookkeeping: on top of `Fixes #N` it adds 7 unlabelled commits, of which 4 read as fixes (the two lines together add 12 unlabelled commits, 8 of them fixes, 67%).
  - The other body words tried turn up in measurements and features as often as in fixes: wrong, broken, bug, defect, regression, crash, silently, false positive, stale, "did not compile".
  - The repository-specific exclusions of the first candidate change nothing in the window, and before it they drop two arguable fixes.
- **On the rules package:**
  - Three pieces of the first candidate were each fitted to a single commit, and were removed: a lookahead that dropped one labelled not-fix, `^suppress`, and ", not … only".
  - The research's body set (about 85% precision, 127 counted) also flags "Add …" features that quote corpus counts or say "wrong".
  - A broad `(was|were) (reported|flagged)` misfired before the window on new rules and cleanups ("flagged by Periphery").
  - `\d+ false positives? on` reads a quoted corpus count, not a fix.
- **A structural rule**, a commit that changes both a production and a test Swift file and isn't a sweep. On SwiftInferProperties' labels it scores 14/1/2/13, and by eye-read about 60 to 70% for both precision and recall. It needs a new key, and in a test-first repository it is close to "every code commit", so the fix score would partly duplicate churn. Not built.
- **A report field naming what matched**, subject or body. It would bump the scan schema and stop older stored reports decoding. Not built.

**The fix definition.** The owner wrote it on 2026-12-08, and both holdout sheets quote it:

> A fix corrects wrong behaviour, output, build or findings. BOTH of these count as fixes: (a) a commit correcting tool output text that was false ("Stop claiming the kit verifies…"); (b) a commit mixing a refactor with a fix. Excluded: new rules/features, refactors, performance work, measurement, docs-only text, lint cleanups.

The 2026-12-03 labels came first. The definition states the rule they already imply: a rule reporting something it should have caught is a fix, and docs-only text is not. It also settles the two cases on which readers' precision swung by about 15 points: false output text, and refactors mixed with fixes.

**Effects on the signals.** Observed on 2026-12-08 with a v0.2.19 build. Each repository's labelled commit was scanned from a scratch clone into two stores, one with the defaults and one with its file, and each signal was read with `top <signal> --format json --limit 3000` and the same `--config` and `--store` (`--package Packages/SwiftProjectLintRules` for the rules package). The limit matters: the JSON keeps only the first `--limit` items, 20 by default. hotspot and bug-prone each keep the top 10% of their candidates, the production families with known history (2,472 and 4,313), and safe to leave every family meeting its condition, so those lists' members run well past 20.

| Members | Rules package, defaults | Rules package, its file | SwiftInferProperties, defaults | SwiftInferProperties, its file |
|---|---|---|---|---|
| hotspot | 292 | 292 | 499 | 499 |
| bug-prone | 69 | 249 | 116 | 356 |
| safe to leave | 634 | 593 | 1,609 | 1,588 |
| unstable fixes | 0 | 61 | 0 | 17 |

- **As PRD §8's rules predict.** bug-prone needs at least one fix in all history and ranks by the age-weighted fix score, so it gains members. safe to leave needs no fix in all history, so it shrinks. unstable fixes appear through repeated fixes, a fix to a family within 14 days of another. hotspot doesn't read fixes, and its ranked list is identical with and without each file; nor do the clone signals and hidden coupling.
- **bug-prone doesn't repeat hotspot.** About half the rules package's window commits (98 of 197) count as fixes, so the fix score might have tracked churn. It doesn't: 105 of bug-prone's 249 members are hotspot members (42%) and 144 aren't, and over the 329 families both signals rank, the Spearman correlation of their scores, tied scores sharing a rank, is 0.23. On SwiftInferProperties 92 of 356 are (26%), with a correlation of 0.04 over 151. The top of the rules package's list does agree with hotspot: its top 10 are all hotspot members, led by the two hotspots the owner labelled worth attention first.
- **Co-edited siblings rank together.** Ranks 11 to 16 on the rules package are six short `visit` and `visitPost` overloads of `DirectInstantiationVisitor` (cognitive 1), each with 4 fixes in all history and 3 changes in the window, all of them fixes, because the same commits edit all of them. bug-prone ranks by the fix score alone (PRD §8), so this is the signal as defined, not the patterns.
- **Against the owner's hotspot labels.** On the rules package 12 of the 14 hotspots labelled worth attention are bug-prone members, and 4 of the 6 labelled not. On SwiftInferProperties 3 of 12 are, and 4 of 8. Twenty labels per repository, all of them hotspots, can't say whether bug-prone membership tracks worth.
- **Stored data.** Snapshots scanned with a file differ from default-pattern ones in their history option lines, `historyCommit.fix`, the `familyHistory` fix columns, and the report's fix commit notes. `diff` between the two reports history as not comparable, with different options. Every snapshot from a v0.2.19 build records its history options in the new form, even with the defaults: each list as a quoted YAML flow sequence, plus the two body lines, empty. Its stored report can differ even with the defaults too: a revert note whose subject matches a fix exclusion is now stored as counted (`excluded` null). Older snapshots keep the lines they recorded, and the change to SwiftStats' sources gives the new build a different `swiftstats` identity anyway.

**The holdout, and how to label it.** `Scripts/fix-holdout.py <name>` drew a blind sheet per repository, `<name>.holdout.json`, from the label window's commits outside the 30 labelled. It reads the window from `<name>.window.json`, which `Scripts/fix-window.py` wrote. It classifies them under the file as the classifier does, and a test rederives the strata with the real classifier.

| Package | Counted by the file | Not counted | Listed |
|---|---|---|---|
| SwiftInferProperties | 25 of 25 | 76 of 381 (every 5th, from index 3) | 101 |
| SwiftProjectLintRules | 83 of 83 | 84 of 84 | 167 |

- **What a sheet shows.** The commits are shuffled by the SHA-256 of a fixed seed and the hash. A sheet shows each commit's hash and subject, and nothing says which stratum it is from. The first 20 in each sheet are flagged `secondLabeller`, and are listed again in `<name>.holdout-second.json` for a second person. Neither sheet shows the other's labels.
- **How to label.** For every commit, set `label` to `"fix"` or `"not-fix"` under the fix definition, judged from the whole message and diff (`git show <commit>` in the repository). Use `note` for anything doubtful. Don't run the patterns first. The second labeller fills in the second sheet without reading the first's labels, so the two measure how far labellers agree. Labels are filled in place, in SwiftStats.
- **The patterns are frozen.** Each sheet records its config file's SHA-256. Any edit to the file, even a comment, fails the tests until a fresh holdout is drawn.
- **Re-running the script.** It keeps the labels while the file and the seed are unchanged and every labelled commit is still drawn. Otherwise it refuses to overwrite a sheet holding labels; move such a sheet aside first.
- **Unlabelled by the owner, not unseen.** The lists' authors read many of these commits' messages while writing them: every uncounted body in the rules package's window, and every match and body addition on SwiftInferProperties. The owner's labels check that reading. Only commits after the window are truly out of sample.

Measuring the holdout is later work: post-stratified precision and recall with intervals, pinned, with bars chosen then.

## Decisions

These are recorded in the PRD (v0.2.9). Here are the ones the design review changed:

- **History runs in the snapshot scanner, not in `PackageScanner`.** A scan of an exported revision can still read the repository's history, and `--no-store` stays free of git.
- **A lineage starts from the analysed commit's own files**, parsed the same way as every past version, rather than from the scan. The scan's families are joined to it afterwards. On a dirty tree, a function that exists only in uncommitted code gets null history, never zero.
- **History-only matching rules** apply after `diff`'s rules: `module-moved-key`, `same-name` and `similar-body` (at least 3 lines and 70% shared, each the other's only best match). A pure move is not a change.
- **Sweeps** are commits that touch more than `bulk_files` (30) Swift files, or that `ignore_revs` or `.git-blame-ignore-revs` names. They are left out of churn, fixes, reverts and coupling, and counted separately.
- **Fix exclusions**: lint and warning cleanups and `style:`/`chore:` subjects are not fixes.
- **Ranked membership** keeps the nearest-rank top 10% of all candidates, with ties at the cut. `top` ranks beyond membership, so a 20-item list exists even where membership is shorter.
- **Nested packages** are scanned on their own. That is why the labelled SwiftProjectLint package is its rules package.
- **Backfill picks never move.** Every Nth counts from the package's first commit, and a weekly pick is the week's latest commit in UTC. No manifest cache is kept.

## Review

The design was critiqued before any code was written, and the decisions above came out of that critique. The finished code then had an adversarial review across four dimensions: the history walk, lineage, signals and store, and the commands. A verifier checked each claimed defect by reproducing it. 15 findings were kept and none refuted. Writing their regression tests turned up a 16th defect. Each defect is fixed and has a test. Each fix was also undone, one at a time, to confirm its test then fails.

- **Scope of the package's code.** The `Sources/<X>/` and `Tests/<X>/` fallback also covered files that exist at the analysed commit but that no target compiles. Fixtures, files a target excludes and files of commented-out targets became tests, test changes and sweep members. Now a file the commit holds counts only when a target compiles it.
  - Commits that changed none of the package's Swift files, such as docs or a nested package, were counted and listed as fixes. In SwiftInferProperties, 5 of the 8 fix commits sampled earlier were docs-only, and its commit count falls from 2,603 to 1,512.
  - A package its HEAD doesn't hold yet made history fail. Now its families get null history.
- **Git configuration.** The committer-date query ignored `log.showSignature`, so history failed on a signed HEAD for a user who shows signatures. Every git call that formats commit data now pins signatures off.
- **Moves to another target.**
  - Similar-body matching couldn't see a moved file's old bodies, so a rename during the move lost the lineage.
  - Declarations sharing a line swapped histories.
  - A move git detected was labelled `key`, while one it missed was labelled `module-moved-key`. Both are now `module-moved-key`.
- **Signals.**
  - A subscript with explicit `get`/`set` never had a cognitive score, so it could never be a hotspot or safe to leave. It now takes its accessors' highest.
  - A report's "N more" pointer sent users to `top`'s default 20. It now passes `--limit` when the members don't fit.
  - `top --format json` didn't say how many items it cut. It now records `ranked` and `members`.
- **Backfill.**
  - It looked up existing snapshots under HEAD's package name, so a snapshot holding history, taken before a rename, was replaced on every run. It now looks up by commit.
  - In a package newer than its repository, every pick before the package existed failed. Only commits holding the manifest are picked now.
  - `--rerun` could replace a snapshot whose dependency graph or tool results the new scan couldn't collect. It now keeps any snapshot holding results the new scan lacks.
- **Trend.**
  - A tool metric broke at every point when the tool ran on neither side. A break now needs a collector that ran on only one side, or results that don't compare.
  - The off-line count included snapshots of commits HEAD can't reach.
- **Found by the new tests: an M2 hang.** `BinaryIdentity` looked for a tool's `.build` directory by walking up with `deletingLastPathComponent`. Past `/`, that gives `/..` and never ends. Any tool binary outside a `.build` directory hung the snapshot scan. The search now uses the path's components.

## Not done

- **Measuring the per-repository fix patterns.** The two `<name>.swiftstats.yml` files are provisional, and their figures in-sample, until the owner labels `<name>.holdout.json` and a second labeller the 20 commits in `<name>.holdout-second.json`. Later work then measures post-stratified precision and recall on the holdout, with intervals, pins them, and only then sets bars. Only commits after the label windows would be fully out of sample.
- **SwiftInferProperties' fix recall stays low**, about 12% by estimate. Its fixes are written as the behaviour corrected, so a message regex that keeps 80% precision tops out around 10 to 15%. The structural rule and a report field naming what matched were considered and not built.
