# SwiftStats

SwiftStats measures a Swift package one function at a time and keeps a snapshot for each commit. It then combines the measurements to answer questions such as:

- Which complex functions keep changing?
- Which code with a force unwrap has no test ever run?
- Where was a fix made in one copy of some code but not in the other?
- What got worse on this branch?

It's a command-line tool for SwiftPM packages on macOS. It reports, and leaves warnings and fixes to linters. It's still early (version 0.0.1), so its output format may change.

## Install

You need macOS 14 or later and a Swift 6.2 or later toolchain. SwiftStats is developed and tested with Swift 6.4.

```bash
git clone https://github.com/Joseph-Cursio/SwiftStats.git
cd SwiftStats
swift build -c release
```

The first build takes several minutes, mostly for swift-syntax. The tool is then at `.build/release/swiftstats`. To run it by name, link to it from a folder on your `PATH`:

```bash
sudo ln -s "$PWD/.build/release/swiftstats" /usr/local/bin/swiftstats
```

Link to it rather than copying it. The tool reads a table of Apple's types from a bundle beside the real file, and warns if it can't find it.

## Try it

In the folder that holds your `Package.swift`:

```bash
swiftstats scan
swiftstats report
```

`scan` reads the source and the git history, and stores a snapshot in `.swiftstats/`, which git ignores. On [swift-algorithms](https://github.com/apple/swift-algorithms) it takes a few seconds. `report` prints that snapshot as Markdown, starting with the lists of functions worth a look.

A scan covers one package. When it depends on local packages in its own folder, `scan` and `report` name them and say how much code they hold; scan each one by itself to measure it.

To see one list in full, name its signal:

```bash
swiftstats top safe-to-leave --limit 2
```

On swift-algorithms, that gives the most complex functions that haven't changed in the last 90 days and were never fixed:

| # | Function | Score | Cognitive | First seen |
| --- | --- | --- | --- | --- |
| 1 | `MutableCollection where Self: BidirectionalCollection::func partition(subrange: Range<Index>, by: (Element) throws -> Bool) rethrows -> Index` (Sources/Algorithms/Partition.swift:168) | 15 | 15 | 2020-10-07 |
| 2 | `SplitSequence.Iterator::func next() -> Element?` (Sources/Algorithms/Split.swift:102) | 15 | 15 | 2021-03-09 |

(Two columns are left out here.)

## Commands

| Command | What it does |
| --- | --- |
| `swiftstats scan` | Measures the package and stores a snapshot |
| `swiftstats report` | Shows a snapshot: signals first, then project and module figures |
| `swiftstats top <signal>` | Lists one signal's functions, highest score first |
| `swiftstats diff <older> [<newer>]` | Shows which functions and figures changed between two commits, and what got worse |
| `swiftstats trend <metric>` | Follows one figure, such as `cognitive.p90`, over the commits with snapshots |
| `swiftstats backfill` | Scans past commits, so trends have a history from the start |

`report`, `top`, `diff` and `trend` also take `--format json`. `swiftstats help <command>` lists every option.

## What it measures

A plain `scan` needs only the source files and git. The slower measurements are opt-in:

| Run | Adds | Needs |
| --- | --- | --- |
| `scan` | Size, complexity, coupling, risk markers such as `try!`, public API, tests, side effects, churn and bug fixes | Seconds for most packages, longer with the optional tools below |
| `scan --index` | Type-check times, compiler warnings, references between functions, dead code | A debug build |
| `scan --coverage` | Coverage for each function | A test run |
| `scan --mutation` | Mutation results for each function | Often an hour or more; `--since <rev>` retests only changed files |

When you scan the same code again without one of these, SwiftStats keeps the results it already has.

### Signals

Signals combine several measurements. Each is a list that `report` shows and `top` prints.

| Signal | Lists |
| --- | --- |
| `hotspot` | Complex functions that change often |
| `bug-prone` | Functions with many recent bug fixes |
| `unstable-fixes` | Functions reverted, or fixed again soon on the same lines |
| `tests-not-keeping-up` | Functions that change often, rarely in the same commit as any test file |
| `safe-to-leave` | Complex code that is old, stable and never needed a fix |
| `risky-untested` | Crash and data-race markers in code no test ran |
| `weak-tests` | Covered functions whose tests miss most mutants |
| `genuinely-under-tested` | Functions with low coverage and a low mutation score, in modules with little test code |
| `best-property-target` | Functions where a property test may catch mutants that survive today |
| `untested-property` | Likely algebraic properties that no property test checks |
| `missing-template` | Pure functions with no property suggested for them |
| `unchecked-laws` | Hand-written `==`, `<` and similar, with no check that they obey their laws |
| `tool-disagreement` | Functions that one tool calls idempotent and another doesn't |
| `divergent-clones` | Copied code where one copy changed and another didn't |
| `clone-hotspot` | Copied code that keeps changing |
| `uneven-clone-testing` | Copied code where one copy is well covered and another isn't |
| `uneven-clone-mutation` | Copied code where one copy's mutants are caught and another's aren't |
| `hidden-coupling` | Pairs of functions that change together with no reference between them |
| `dead-but-tested` | Unused functions that tests still run |
| `test-only-production` | Production functions that only tests use |

When a signal's data wasn't collected, or nothing in the package can be judged by it, the report says why instead of listing anything.

## Tools it can use

SwiftStats runs these when it finds them on your `PATH`, or at `collectors.<name>.path` in its configuration. They're all optional, and the report says which were missing.

| Tool | Adds |
| --- | --- |
| [SwiftLint](https://github.com/realm/SwiftLint) | Its violations, placed on functions |
| [SwiftProjectLint](https://github.com/Joseph-Cursio/SwiftProjectLint) | Findings across the whole project |
| [SwiftCloneDetector](https://github.com/Joseph-Cursio/SwiftCloneDetector) | Copied code, for the clone signals |
| [SwiftInferProperties](https://github.com/Joseph-Cursio/SwiftInferProperties) | Suggested properties, for the property signals |
| [SwiftMutator](https://github.com/Joseph-Cursio/SwiftMutator) | Mutation results, with `scan --mutation` |
| [outskirts](https://github.com/tiny-earth-moon/outskirts) | Dead code, with `scan --index` |

Complexity and coupling come from [SwiftCodeMetrics](https://github.com/Joseph-Cursio/SwiftCodeMetrics), and side effects from [SwiftEffectInference](https://github.com/Joseph-Cursio/SwiftEffectInference). Both are built in.

## Configuration

SwiftStats works without any configuration. To change something, put a `.swiftstats.yml` beside `Package.swift`:

```yaml
generated:
  - "**/*.generated.swift"
  - "**/Vendored/**"
history:
  window: 180d
signals:
  hotspot:
    threshold: 5
collectors:
  swiftlint:
    enabled: false
```

This treats matching files as generated code, reads 180 days of history instead of 90, lists the top 5% of hotspots instead of 10%, and skips SwiftLint. Setting `generated` replaces the default patterns. Every key is described in [§10.1 of the PRD](Docs/PRD.md#101-configuration).

## Limits

- It scans SwiftPM packages, not Xcode projects.
- The signals suggest where to look. In hand checks, some lists were mostly useful and others mostly noise, depending on the package.
- Without a build, it can't resolve every name, so some coupling figures are approximate. `scan --index` adds exact references and lists where the two differ.

## Development

```bash
swift test
```

The test suite includes property-based tests, described in [Docs/pbt-design.md](Docs/pbt-design.md), and [specs](Specs/README.md): scenarios in plain language that show what SwiftStats measures, such as [the key each function gets](Specs/Features/identity/function_keys.feature) and [which commits count as fixes](Specs/Features/history/fix_commits.feature). [Desired outcomes](Specs/OUTCOMES.md) says what you should be able to do with SwiftStats, and what is still missing. The full definition of every measurement and signal is in the [PRD](Docs/PRD.md), and each milestone's results are beside it in [Docs](Docs).

## Credits

SwiftStats was inspired by [Sitrep](https://github.com/twostraws/Sitrep) by Paul Hudson, which reports totals for a whole Swift project. SwiftStats includes compatible versions of Sitrep's counts, written from scratch.

## Licence

SwiftStats is available under the [MIT licence](LICENSE).
