# Specs: living documentation

What SwiftStats measures, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives some Swift code, commits, configuration or compiler output, and says exactly what SwiftStats makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `StatsSpecs` target, run against SwiftStatsCore, or against the built `swiftstats` when it is about what a command prints. A file that doesn't parse fails the run, naming its file and line, rather than being left out.

[Desired outcomes](OUTCOMES.md) groups the features by what they let you do, and says what is missing.

## Running them

```bash
swift test --filter '^StatsSpecs\.'
```

That runs the scenarios, and the tests of their steps. Each scenario's test case is named by its file, line and name, such as `function_keys.feature:14 A free function has no type`; an outline's line is its example row's. A failure says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

## Layout

| Path | Holds |
| --- | --- |
| [Features/identity/function_keys.feature](Features/identity/function_keys.feature) | The key every metric is attached to a function by: what is in it, what stays out, and when it names the file |
| [Features/identity/function_names.feature](Features/identity/function_names.feature) | How the Markdown reports shorten a function's name when its signature is very long |
| [Features/api/access_levels.feature](Features/api/access_levels.feature) | Which access level a function in an extension has, however the extension names its type |
| [Features/history/fix_commits.feature](Features/history/fix_commits.feature) | Which commits count as fixes, by their own message or the branch they came from, why one doesn't, and which of a function's changes were fixes |
| [Features/history/git_text.feature](Features/history/git_text.feature) | That names and messages that aren't UTF-8, and git's settings, leave the history as it is, and that a past commit is scanned without the files macOS can't hold |
| [Features/history/test_changes.feature](Features/history/test_changes.feature) | Which functions' tests don't keep up with them, by the commits that changed both, and when the report leaves the list out |
| [Features/lists/history_lists.feature](Features/lists/history_lists.feature) | Which functions are hotspots, bug-prone, safe to leave or have unstable fixes, by the commits that changed them |
| [Features/configuration/signal_thresholds.feature](Features/configuration/signal_thresholds.feature) | The limits under `signals:` in `.swiftstats.yml`, their defaults and their ranges |
| [Features/configuration/report_settings.feature](Features/configuration/report_settings.feature) | How `generated:`, `history.window:` and a changed limit change who is on a list, and which report uses a changed limit without a new scan |
| [Features/build/diagnostics.feature](Features/build/diagnostics.feature) | How a build's output becomes compiler warnings, which of them the report lists, and how every scan gets all of them |
| [Features/build/type_check_times.feature](Features/build/type_check_times.feature) | Which function, type or file each type-check time the compiler prints goes to |
| [Features/coverage/linked_tests.feature](Features/coverage/linked_tests.feature) | Which tests are linked to each public function, and which of them call it themselves |
| [Features/coverage/started_programs.feature](Features/coverage/started_programs.feature) | What the report says of a function that only a program the tests started ran |
| [Features/coverage/failed_tests.feature](Features/coverage/failed_tests.feature) | Which failed tests the report names, how, and when it says that others may have failed too |
| [Features/properties/property_tests.feature](Features/properties/property_tests.feature) | Which property tests are taken to check a function, by what they write |
| [Features/clones/divergent_clones.feature](Features/clones/divergent_clones.feature) | When a copy of a clone counts as edited since an earlier commit |
| [Features/clones/paired_functions.feature](Features/clones/paired_functions.feature) | Which functions of two near copies are compared |
| [Features/mutation/since_time_limit.feature](Features/mutation/since_time_limit.feature) | When a branch's timed-out mutant is tested again, under a longer time limit |
| [Features/mutation/resumed_time_limit.feature](Features/mutation/resumed_time_limit.feature) | When a resumed run's timed-out mutant is tested again, under a longer time limit |
| [Features/mutation/copied_package.feature](Features/mutation/copied_package.feature) | What is in the copy of the package that mutations are tested in, that a locked file doesn't keep it from being removed, when its submodules make the results no longer stand, and what a build that fails there says |
| [Features/risk/untested_markers.feature](Features/risk/untested_markers.feature) | When a force unwrap, `try!`, `as!` or `@unchecked Sendable` counts as run by a test |
| [Features/findings/swiftlint.feature](Features/findings/swiftlint.feature) | Which of SwiftLint's findings are listed when its configuration names the folders to lint |
| [Features/usage/test_only_functions.feature](Features/usage/test_only_functions.feature) | Which functions only tests use, and how the report counts the others |
| [Features/usage/dead_but_tested.feature](Features/usage/dead_but_tested.feature) | Which functions the report says to delete with their tests, and that it leaves test helpers out |
| [Features/usage/unused_code.feature](Features/usage/unused_code.feature) | Whose public code counts as used when unused code is looked for, when the report says the result is probably wrong, which unused code it leaves out because the compiler may use it or it is marked as kept, and how it lists what only tests use |
| [Features/coupling/type_dependencies.feature](Features/coupling/type_dependencies.feature) | Which types a type depends on, and why the source and the compiler's index can differ |
| [Features/coupling/module_dependencies.feature](Features/coupling/module_dependencies.feature) | Which modules a module depends on, and that a file `excluded:` leaves out adds none |
| [Features/snapshots/past_commits.feature](Features/snapshots/past_commits.feature) | That `diff` and `backfill` can scan a past commit of a package that depends on a folder around it |
| [Features/snapshots/working_tree.feature](Features/snapshots/working_tree.feature) | Which files count as a change to the working tree, after which the report asks for a new scan |
| [Features/comparing/diff.feature](Features/comparing/diff.feature) | What `diff` says got better or worse, which functions it calls added, renamed, moved or removed, and what it couldn't compare |
| [Features/comparing/trend.feature](Features/comparing/trend.feature) | Which commits a trend has a row for, and which ones `backfill` scans |
| [Features/scan/killed_scan.feature](Features/scan/killed_scan.feature) | What a scan does while a build, a compile job or tests that a killed or stopped scan started still run |
| [Features/scan/local_packages.feature](Features/scan/local_packages.feature) | Which local packages the scan and the report say weren't scanned |
| [Features/tools/optional_tools.feature](Features/tools/optional_tools.feature) | What a scan does without the six optional tools, how it finds one, and how one is turned off |
| [Features/reports/commands.feature](Features/reports/commands.feature) | What `report` starts with, how many rows `top` prints, how a list that doesn't exist is refused, and that the JSON has the same figures |
| [Features/sitrep/counts.feature](Features/sitrep/counts.feature) | The counts taken by Sitrep's rules |
| [OUTCOMES.md](OUTCOMES.md) | The same features by what they let you do, and what is missing |
| [STEPS.md](STEPS.md) | The step vocabulary: every phrase a feature may use, and what it does |
| [StatsSpecs](StatsSpecs) | The `StatsSpecs` target: the step definitions, their own tests, and the tests that run every feature |

The [PRD](../Docs/PRD.md) says why each rule is as it is, and these features say exactly what it does. Some of what it measures has no feature yet, such as its figures on types and modules, and most lists that need coverage or mutation results.

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only the `StatsSpecs` target uses, so a package that depends on SwiftStatsCore never fetches it. It reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule.
- Tables list everything found, in order, unless the step says `include` (or, for the limits, `exactly`, whose rows can be in any order). A column a table leaves out isn't checked.
- A comment above a scenario says what isn't plain from it: why a rule is so, or where the docs say otherwise.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen; its comment says what the question is. It runs like any other.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off.
- The issue where either is to be settled is linked on the line above the tag. A test fails without it.

A scenario of `function_keys.feature` that starts failing means that stored keys change. [PRD §6.1](../Docs/PRD.md#61-function-identity) says what that costs, so decide on it before you change the feature.
