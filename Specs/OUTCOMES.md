# Desired outcomes

What people should be able to do with SwiftStats, the features that serve each outcome, and what is missing. **Twelve of the thirteen outcomes have features. The one with none is getting from the README to a first useful list.** The largest gap is in the lists. SwiftStats makes 20, and for 10 of them no scenario shows which functions get on. To choose what to do now, start with [what to work on next](#what-to-work-on-next).

SwiftStats is for people who write Swift packages and want to know what to work on next, and for someone reviewing a branch who wants to know whether it made anything worse. Comparing packages for research is a third use, and has no outcome of its own here.

Some words used below:

- A **scan** measures the package as it is now, and stores the result as a **snapshot** of the current commit.
- A **list**, which the README calls a signal, combines several measurements to name the functions worth a look.
- **Mutation testing** makes small changes to your code, called mutants, and checks that a test fails for each one.
- The **slow scans** are `--index`, `--coverage` and `--mutation`. Each builds the package, and the last two also run its tests.

A *feature* here is a file of *scenarios*, examples that [run as tests](README.md#reading-a-feature). Each is listed once, under the outcome it mainly serves. Passing scenarios show that SwiftStats does what its specs say, not that an outcome is met. So each outcome ends with a *met when*: how you could tell, and the evidence so far. Before that comes what falls short:

- A **gap** is something the docs promise that no scenario shows. It may work, and may have unit tests. The list of them is [issue 214](https://github.com/Joseph-Cursio/SwiftStats/issues/214).
- A **mismatch** is something the docs promise that isn't so. Each has an issue, unless it says otherwise.
- **Not met** is where SwiftStats does what its docs say, and that isn't enough.
- An **open question** is one that nobody has decided yet. Each has an issue.

What the README leaves out is in [issue 205](https://github.com/Joseph-Cursio/SwiftStats/issues/205), and the largest problems under *not met* link to issues of their own.

**How far to trust this page.** The gaps were found on 29 December 2026 by reading the docs, the features and the open issues, and by trying the commands on [swift-algorithms](https://github.com/apple/swift-algorithms) and on small packages made for it. Times and sizes with no link were measured that day, once, on one Mac. Only what matters most to a user is here. Some [rare problems](https://github.com/Joseph-Cursio/SwiftStats/issues/146) are kept in a list of their own. At the end are [how useful the lists were](#how-useful-the-lists-were) when checked by hand, and what is [planned and not built](#planned-and-not-built).

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion. The first four can tell a user something false, and the fifth costs time. Each was tried that day on small made-up packages, and still happens.

1. **A review can blame a branch for what `main` did.** Someone runs `swiftstats diff main` to review a branch. If `main` has made a function simpler since the branch started, the branch is shown as making it worse. *Decision first:* should `diff main` compare with the commit where the branch started, as a pull request does? *Then a fix, small: one place in the code picks the commit to compare with, and the docs would follow.* [Issue 207](https://github.com/Joseph-Cursio/SwiftStats/issues/207), outcome 5.
2. **`diff` can say "No changes" when there are some.** Someone who hasn't committed their edits yet gets a comparison without them, and no hint of it. *Fix, small: print a line that says so. The code that picks the commits already knows about the edits.* [Issue 205](https://github.com/Joseph-Cursio/SwiftStats/issues/205) has only the README's part, outcome 5.
3. **A quick mutation run can keep an old result after the tests change.** `scan --mutation --since` saves time by testing only the files that changed. If only a test changed, it tests nothing again. So a function you have just written a test for stays on `weak-tests`, the list of code that the tests hardly check. One whose test no longer checks anything keeps its good score. The report says so, but not where you would see it at once, and the scan doesn't. This is below `diff` because fewer people run mutation testing. *Fix, small for a warning: one place in the code already prints the scan's other warnings, and the README needs a sentence.* *Decision for more than that:* should a changed test make `--since` test everything again, which can take an hour? No issue yet, outcome 8.
4. **`unchecked-laws` lists code that is checked.** This list is for a hand-written `==` or `<` that nothing checks. It counts only checks made with one library, SwiftPropertyLaws, so someone who tests their `==` in another way finds it there too. Every scan makes this list. *Change to the wording, small: one row in the README, and the line above the list in the report.* No issue yet, outcome 2.
5. **You can wait an hour for a list, and then be told that it needs something else too.** Seven of the 20 lists need two things, and the report names only the first that is missing. For three of them, such as `weak-tests`, the first is mutation testing, which often takes an hour or more. Its results are kept while the code stays the same, so the hour isn't lost. *Fix, small: one function writes the message for every list, and stops at the first thing missing.* [Issue 210](https://github.com/Joseph-Cursio/SwiftStats/issues/210), outcome 2.

After these come the 10 lists that no scenario covers ([issue 214](https://github.com/Joseph-Cursio/SwiftStats/issues/214)). They are promises that no scenario checks, but they all have unit tests, so they are below the five. What is [planned and not built](#planned-and-not-built) has a list of its own.

## 1. I can see which code needs my attention, and which I can leave alone

- **Features:** [history_lists](Features/lists/history_lists.feature), [fix_commits](Features/history/fix_commits.feature), [diagnostics](Features/build/diagnostics.feature), [type_check_times](Features/build/type_check_times.feature) and [swiftlint](Features/findings/swiftlint.feature).
- **Not met:**
  - The README says that some lists were [mostly noise](../README.md#limits) on some packages. Neither the README nor a report says which.
  - `bug-prone` and `unstable-fixes` are only as good as the fixes they find. On two packages whose commits seldom say "fix", the default patterns found [7 of the 31 fixes](../Docs/m3-results.md#the-defaults-since-v0241-issue-179) that the owner had labelled.
- **Met when:** at least half of each top-10 list is worth acting on, over four weeks of use on two packages. That is the [product document's own goal](../Docs/PRD.md#12-success-criteria), and no result for it was found. The owner checked the top 20 of `hotspot` once on two packages, and [12 and 14 of them](../Docs/m3-results.md#done-when) were worth attention.

## 2. I can tell which test to write next

- **Features:** [test_changes](Features/history/test_changes.feature), [untested_markers](Features/risk/untested_markers.feature), [linked_tests](Features/coverage/linked_tests.feature), [property_tests](Features/properties/property_tests.feature) and [access_levels](Features/api/access_levels.feature).
- **Gaps:** no scenario shows what gets on these [lists](../README.md#signals):
  - `weak-tests`, code that the tests run and hardly check;
  - `genuinely-under-tested`, code with few checks in a part of the package with few tests;
  - `best-property-target`, code where a property test may catch what the other tests miss;
  - `unchecked-laws`, a hand-written `==` or `<` with no check from SwiftPropertyLaws;
  - `untested-property`, in part: the scenarios show which property tests count, not which suggestions get on the list;
  - `missing-template` and `tool-disagreement`, which mostly help the people who build the tools behind them.
- **Mismatches:**
  - The README says that a plain scan adds [risk markers such as `try!`](../README.md#what-it-measures). It counts `try!`, `as!` and force unwraps only when SwiftProjectLint is installed ([issue 204](https://github.com/Joseph-Cursio/SwiftStats/issues/204)).
  - The README says that `unchecked-laws` lists a hand-written `==` or `<` [with no check that it obeys its laws](../README.md#signals). It counts only checks made with [SwiftPropertyLaws](https://github.com/Joseph-Cursio/SwiftPropertyLaws). When tried, a type stayed on the list after its `==` got an ordinary test of those laws. There is no issue yet.
- **Not met:**
  - Seven of the 20 lists need two things, and the report names only the first that is missing ([issue 210](https://github.com/Joseph-Cursio/SwiftStats/issues/210)). `weak-tests` and `genuinely-under-tested` need `--mutation` and `--coverage`, and `best-property-target` needs `--mutation` and SwiftInferProperties. So you can wait an hour for mutation testing, only to be told that something else is missing too. The others are `risky-untested`, `uneven-clone-testing`, `uneven-clone-mutation` and `dead-but-tested`.
  - `genuinely-under-tested` looks only at modules with less test code than the rest of the package. With one module there is nothing to compare it with, so the list is left out until you set `signals.genuinely-under-tested.ratio` in `.swiftstats.yml`, which the report names.
- **Met when:** someone writes the test that a list points to, and it catches something the others didn't. Not measured. On a made-up package with one test that checked nothing, `weak-tests` named the right function.

## 3. When I change some code, I can find what else may need the same change

- **Features:** [divergent_clones](Features/clones/divergent_clones.feature) and [paired_functions](Features/clones/paired_functions.feature).
- **Gaps:** no scenario shows what gets on these [lists](../README.md#signals):
  - `hidden-coupling`, functions that change together though neither uses the other;
  - `clone-hotspot`, copied code that keeps changing;
  - `uneven-clone-testing` and `uneven-clone-mutation`, copies of which one is well tested and another isn't.
- **Not met:**
  - `divergent-clones` answers one of the README's [opening questions](../README.md#swiftstats): where was a fix made in one copy and not in the other? It needs SwiftCloneDetector, and an earlier snapshot made with it. So it is left out after a first scan, and after a plain `backfill`. The report says what to run, and the README doesn't.
  - The lists cover the whole package. You can't name a function and ask what else goes with it.
- **Met when:** someone fixes one copy of some code, and the list leads them to the others. Not measured.

## 4. I can find code I could delete

- **Features:** [unused_code](Features/usage/unused_code.feature), [test_only_functions](Features/usage/test_only_functions.feature) and [dead_but_tested](Features/usage/dead_but_tested.feature).
- **Not met:** `dead-but-tested` needs outskirts with `--index`, and `--mutation`. The report names only one of them at a time, as outcome 2 says.
- **Met when:** most of what is listed can be deleted, and the package still builds and passes its tests. Not measured.

## 5. I can tell whether a branch made anything worse

- **Features:** [diff](Features/comparing/diff.feature) and [function_keys](Features/identity/function_keys.feature).
- **Open question:** what should `swiftstats diff main` compare a branch with? Today it is the newest commit of `main`, so a function that `main` got after the branch started is listed as [removed by the branch](Features/comparing/diff.feature). A pull request compares with the commit where the branch started. When tried, a function that `main` had made simpler was also listed under Worse, though the branch never touched it. `swiftstats diff $(git merge-base main HEAD)` shows only what the branch did. See [issue 207](https://github.com/Joseph-Cursio/SwiftStats/issues/207).
- **Not met:**
  - What the slow scans measure, such as coverage, is compared only if both commits had that scan. `diff` runs none of them, and says what it left out.
  - `diff` leaves out changes that aren't committed, and doesn't say so. When they are all there is, it says "No changes." `--include-dirty` adds them, and the README doesn't mention it.
- **Left out on purpose:** a worse result doesn't fail a build. SwiftStats [reports, and leaves that to linters](../Docs/PRD.md#4-non-goals).
- **Met when:** a reviewer agrees with what is under Worse, and finds nothing worse that is missing. Not measured.

## 6. I can see whether my package is getting better or worse over time

- **Features:** [trend](Features/comparing/trend.feature), [past_commits](Features/snapshots/past_commits.feature) and [git_text](Features/history/git_text.feature).
- **Open question:** should `trend` refuse [a figure that doesn't exist](Features/comparing/trend.feature)? Today it prints dashes, as if the figure had never been measured, and the product document has a misspelt count [shown that way](../Docs/PRD.md#10-user-facing-behaviour). `trend mutation.score` does so, because the right name is `mutation.score.percent`. See [issue 208](https://github.com/Joseph-Cursio/SwiftStats/issues/208).
- **Not met:**
  - After you update SwiftStats, `diff` compares nothing that SwiftStats measures itself with an older snapshot, until you run it with `--rescan`. The message gives the reason, *different builds*, and not the remedy ([issue 212](https://github.com/Joseph-Cursio/SwiftStats/issues/212)). `trend` still shows the old figures, and marks where the version changed. The README says nothing about updates. This was tried with the version of 19 December.
  - You follow one figure at a time, by a name such as `cognitive.p90`, and no list of the names was found in the README or the help.
  - `backfill` runs no slow scan, so a trend of coverage or mutation results has a value only for the commits on which you ran one. It leaves out SwiftLint and the other tools too, unless you pass `--with-tools`.
- **Met when:** someone can say, for a package they work on, whether it is better or worse than some months ago, and in what. Not measured.

## 7. I can see how big my package is, and what it is made of

- **Features:** [counts](Features/sitrep/counts.feature), [type_dependencies](Features/coupling/type_dependencies.feature) and [module_dependencies](Features/coupling/module_dependencies.feature).
- **Gaps:** no scenario shows
  - the report's [figures for each module](../README.md#commands), such as its size and complexity;
  - the counts of [public API and side effects](../README.md#what-it-measures).
- **Met when:** someone new to a package can say from one report which parts are the largest and what they depend on. Not measured.

## 8. I can tell how far to trust a figure, or an empty list

- **Features:** [optional_tools](Features/tools/optional_tools.feature), [local_packages](Features/scan/local_packages.feature), [working_tree](Features/snapshots/working_tree.feature), [failed_tests](Features/coverage/failed_tests.feature) and [started_programs](Features/coverage/started_programs.feature).
- **Not met:**
  - `scan --mutation --since` keeps the earlier results for code that didn't change, [even when its tests did](../Docs/PRD.md#79-mutation-testing-t3-swiftmutator-m6). When tried, a function stayed on `weak-tests` with none of its 17 mutants caught, after a commit added a test that catches them all. After a commit that took the checks out of that test, the score stayed at 100%. A full `scan --mutation` puts it right. The report says so under Mutation, and in the long line above `weak-tests`. The scan itself doesn't, and the README says only that `--since` retests changed files. There is no issue yet.
  - A package that yours keeps in its own folder is [named and not measured](https://github.com/Joseph-Cursio/SwiftStats/issues/197). Scanning it by itself misses the coverage it gets from your main package's tests.
  - When a tool that every scan uses is missing, such as SwiftProjectLint, the scan itself doesn't say so. Only the report does.
- **Met when:** nobody takes "not measured" for "nothing wrong". Not measured. In these trials, every list that couldn't be made said why.

## 9. I don't wait twice for a slow result

- **Features:** [since_time_limit](Features/mutation/since_time_limit.feature) and [resumed_time_limit](Features/mutation/resumed_time_limit.feature), which show only how time limits are kept fair.
- **Gaps:**
  - Scanning the same code again [keeps the results](../README.md#what-it-measures) of an earlier slow scan. It did when tried.
  - `--since` [tests only the files that changed](../README.md#what-it-measures).
- **Not met:**
  - The results belong to one commit. After the next one, even if it only adds a README, the lists that need coverage or mutation results are left out until you run the slow scan again.
  - If you measure coverage with uncommitted changes and then edit a file, a plain `scan` refuses to run, until you measure again or pass `--drop-coverage`. The README doesn't say so.
  - The README doesn't mention `--resume`, which continues a mutation run that was interrupted. `swiftstats help scan` does.
- **Met when:** nobody waits for a slow result that they already had. Not met, for the reasons above. For mutation results, `--since` shortens the wait, but keeps old results when only the tests changed, as outcome 8 says.

## 10. Measuring my package leaves it, and my Mac, as they were

- **Features:** [copied_package](Features/mutation/copied_package.feature) and [killed_scan](Features/scan/killed_scan.feature).
- **Gap:** everything goes in `.swiftstats/`, [which git ignores](../README.md#try-it). When tried, `git status` stayed clean after every kind of scan.
- **Not met:**
  - All three slow scans leave build files in `.swiftstats/`. On swift-algorithms, those of `--index` and `--coverage` came to 300 MB, and one larger package's index build took [2.7 GB](../Docs/m7-results.md#8-sip-non-gating). The README doesn't say so, and no command removes them. Deleting the whole folder also deletes your snapshots. See [issue 213](https://github.com/Joseph-Cursio/SwiftStats/issues/213).
  - A scan that is killed can leave its build or its tests running. The [next one names the process](Features/scan/killed_scan.feature), and leaves you to stop it.
- **Met when:** after a scan, only `.swiftstats/` is new in the package, and nothing is still running. Met for the scans tried here, none of which was interrupted. SwiftPM also left some empty folders in the Mac's temporary folder.

## 11. I can make the lists fit my package

- **Features:** [report_settings](Features/configuration/report_settings.feature) and [signal_thresholds](Features/configuration/signal_thresholds.feature). The scan also [warns of a misspelt tool's name](Features/tools/optional_tools.feature), since a setting under it does nothing.
- **Open question:** should a changed limit show in the next plain `report`? The limits are [those set when a report is made](../Docs/PRD.md#8-derived-signals), but any change to `.swiftstats.yml` counts as a change to the package, so `report` [asks for a new scan](Features/configuration/report_settings.feature). `report --commit HEAD` doesn't, and uses the new limit. See [issue 209](https://github.com/Joseph-Cursio/SwiftStats/issues/209).
- **Not met:** the README explains [a few of the settings](../README.md#configuration). The rest are in the product document, mostly in long paragraphs written for the people who build SwiftStats.
- **Met when:** someone can take a kind of code they don't care about off every list, and keep the rest. Not measured.

## 12. I can read a list, and see why each function is on it

- **Features:** [commands](Features/reports/commands.feature), which also shows the JSON for scripts, and [function_names](Features/identity/function_names.feature).
- **Mismatches:** the README says that `top` shows [one list in full](../README.md#try-it), [highest score first](../README.md#commands). It stops at 20 rows unless you pass `--limit`, and `missing-template` and `tool-disagreement` have an order of their own ([issue 204](https://github.com/Joseph-Cursio/SwiftStats/issues/204)).
- **Not met:**
  - The line that explains a list can be longer than the list. For `weak-tests` and `risky-untested` it runs to about 250 words, in one paragraph, above a table that may have one row.
  - `swiftstats report > report.md`, run in the package's own folder, fails and leaves an empty file, because the new file counts as a change to the package. `-o report.md` works once, and then the next `report` asks for a new scan. See [issue 211](https://github.com/Joseph-Cursio/SwiftStats/issues/211).
- **Met when:** someone reads a list and can say why each function is on it. Not measured.

## 13. I can get from the README to a first useful list

- **Features:** none.
- **Not met:**
  - The only way to install SwiftStats is to [build it](../README.md#install), which takes several minutes. There are no releases.
  - With none of the [optional tools](../README.md#tools-it-can-use), a first scan makes 6 of the 20 lists. The README gives only hints of what each of the others needs, such as SwiftCloneDetector *for the clone signals*. The report names one missing thing for each, and seven lists need two.
  - The README doesn't give the names that the tools must have, such as `swift-infer` on your `PATH` for SwiftInferProperties, or `periphery` in `.swiftstats.yml` for outskirts. `swiftstats help scan` gives most of them, and so does the report.
- **Met when:** someone new gets from the README to a list for their own package, and finds something in it worth doing. Not measured. The two commands under *Try it* worked as written, and a first scan of swift-algorithms took 4 seconds, or 7 with four optional tools.

## How useful the lists were

These lists were read by hand, each once, during development. They are the nearest evidence there is that a list is worth your time. Most were read by an agent, not by the owner.

| List | Package | Worth attention | Read by |
|---|---|--:|---|
| `hotspot`, top 20 | SwiftInferProperties | [12 of 20](../Docs/m3-results.md#done-when) | the owner |
| `hotspot`, top 20 | SwiftProjectLint's rules | [14 of 20](../Docs/m3-results.md#done-when) | the owner |
| `weak-tests` | swift-algorithms | [0 of 5](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `weak-tests` | SwiftEffectInference | [17 of 20](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `genuinely-under-tested`, `ratio: 1.0` | swift-algorithms | [4 of 4](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `genuinely-under-tested`, `ratio: 1.0` | SwiftEffectInference | [7 of 8](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `best-property-target` | swift-algorithms | [3 of 4](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `best-property-target` | SwiftEffectInference | [15 of 20](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `uneven-clone-mutation` | swift-algorithms | [4 of 4](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `uneven-clone-mutation` | SwiftEffectInference | [5 of 5](../Docs/m6-results.md#4-the-four-lists) | an agent |
| `hidden-coupling` | SwiftInferProperties | [4 of 7](../Docs/m7-results.md#8-sip-non-gating) | an agent |
| `test-only-production` | SwiftInferProperties | [5 of 19](../Docs/m7-results.md#8-sip-non-gating) | an agent |
| `clone-hotspot`, top 3 of each | SwiftProjectLint's rules, SwiftInferProperties | [1 of 6](../Docs/m4-results.md#checking-the-signals) | not stated |
| `divergent-clones`, 3 of each | SwiftProjectLint's rules, SwiftInferProperties | [1 of 6](../Docs/m4-results.md#checking-the-signals) | not stated |

For `best-property-target`, the code was often worth a test, but the property it suggested fitted only 4 of the 20 on SwiftEffectInference, and 1 of the 4 on swift-algorithms. The last two lists have been [changed since](../Docs/m4-results.md#not-done), to leave out much of what wasn't worth attention.

## Planned and not built

These are in the [plan](../Docs/PRD.md#11-milestones), so they aren't gaps. Of these, the ones that would help a user most are:

- **What else may need the same change** (outcome 3): a list based on what depends on what. Today that is measured, and is on no list.
- **Code to delete** (outcome 4): whole types that only tests use, not only functions.
- **Over time** (outcome 6): charts of a trend.
- **Reading a list** (outcome 12): an app to view a report in.
- **Getting started** (outcome 13): Xcode projects, not only packages.

Two checks also wait for the owner: the four weeks of use under outcome 1, and [marking by hand](../Docs/m3-results.md#not-done) which commits of a test set are fixes, to measure how well a package's own patterns find them.
