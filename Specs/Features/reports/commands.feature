Feature: What the commands print
  `swiftstats report` shows everything a scan found, `top` one list, `diff` what changed between two commits, and
  `trend` one figure over time. Each prints Markdown for people, or JSON for programs.

  What gets a function onto a list is in history_lists.feature. Docs/PRD.md §9 and §10 give the whole rules.

  Rule: A report starts with the lists, and one that can't be made says why

    Scenario: A plain scan runs no mutations, so a list that needs them is left out
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the exit code is 0
      And the first section is "Signals"
      And the table under "Hotspots" is:
        | # | Function | Score |
        | 1 | parse    | 1     |
      And under "Weak tests" it says "Left out: needs swiftmutator: skipped, not requested; scan --mutation runs it."

  Rule: `top` prints one list in its own order, for most of them the highest score first

    # The others are missing-template and tool-disagreement. Docs/PRD.md §8 gives their orders.
    Scenario: Three functions are in the order of their scores, not of the file
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func low(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func high(_ isOpen: Bool, _ isLast: Bool, _ isEmpty: Bool) {
            if isOpen {
                if isLast {
                    if isEmpty { print("empty") }
                }
            }
        }
        func middle(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | # | Function | Score |
        | 1 | high     | 6     |
        | 2 | middle   | 3     |
        | 3 | low      | 1     |

  Rule: `top` prints 20 rows at most unless `--limit` says otherwise, and says how many functions there are

    # All 21 share the first place, so all are hotspots.
    Scenario Outline: "<command>" prints <rows> of 21 functions
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func a(_ isOpen: Bool) { if isOpen {} }
        func b(_ isOpen: Bool) { if isOpen {} }
        func c(_ isOpen: Bool) { if isOpen {} }
        func d(_ isOpen: Bool) { if isOpen {} }
        func e(_ isOpen: Bool) { if isOpen {} }
        func f(_ isOpen: Bool) { if isOpen {} }
        func g(_ isOpen: Bool) { if isOpen {} }
        func h(_ isOpen: Bool) { if isOpen {} }
        func i(_ isOpen: Bool) { if isOpen {} }
        func j(_ isOpen: Bool) { if isOpen {} }
        func k(_ isOpen: Bool) { if isOpen {} }
        func l(_ isOpen: Bool) { if isOpen {} }
        func m(_ isOpen: Bool) { if isOpen {} }
        func n(_ isOpen: Bool) { if isOpen {} }
        func o(_ isOpen: Bool) { if isOpen {} }
        func p(_ isOpen: Bool) { if isOpen {} }
        func q(_ isOpen: Bool) { if isOpen {} }
        func r(_ isOpen: Bool) { if isOpen {} }
        func s(_ isOpen: Bool) { if isOpen {} }
        func t(_ isOpen: Bool) { if isOpen {} }
        func u(_ isOpen: Bool) { if isOpen {} }
        """
      And "swiftstats scan" is run in a terminal
      When "<command>" is run in a terminal
      Then the table under "Hotspots" has <rows> rows
      And under "Hotspots" it says "21 members of 21 ranked (top 10% of 21 candidates by changes in the window × cognitive complexity); showing <rows>."

      Examples:
        | command                           | rows |
        | swiftstats top hotspot            | 20   |
        | swiftstats top hotspot --limit 21 | 21   |
        | swiftstats top hotspot --limit 1  | 1    |

  Rule: A list that doesn't exist is refused, and the error names those that do

    Scenario: A list called hotspots is refused, as its name is hotspot
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      When "swiftstats top hotspots" is run in a terminal
      Then the exit code is 64
      And the error is "The value 'hotspots' is invalid for '<signal>'. Please provide one of the following:"
      And the error lists:
        | hotspot                |
        | bug-prone              |
        | unstable-fixes         |
        | tests-not-keeping-up   |
        | safe-to-leave          |
        | risky-untested         |
        | weak-tests             |
        | genuinely-under-tested |
        | best-property-target   |
        | untested-property      |
        | missing-template       |
        | unchecked-laws         |
        | tool-disagreement      |
        | divergent-clones       |
        | clone-hotspot          |
        | uneven-clone-testing   |
        | uneven-clone-mutation  |
        | hidden-coupling        |
        | dead-but-tested        |
        | test-only-production   |

  Rule: With `--format json` a command prints the same figures as JSON

    Scenario: The report's JSON has the score, changes and complexity of a hotspot
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Changes | Cognitive |
        | parse    | 3     | 1       | 3         |
      When "swiftstats report --format json" is run in a terminal
      Then the JSON it prints holds:
        | path                                | value                              |
        | signals.0.name                      | hotspot                            |
        | signals.0.items                     | 1 item                             |
        | signals.0.items.0.subject           | Kit::func parse(_: Bool, _: Bool)  |
        | signals.0.items.0.score             | 3                                  |
        | signals.0.items.0.history.changes   | 1                                  |
        | signals.0.items.0.history.cognitive | 3                                  |

    Scenario: top's JSON has the same functions, scores and members
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func format(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Member |
        | parse    | 3     | yes    |
        | format   | 1     | no     |
      When "swiftstats top hotspot --format json" is run in a terminal
      Then the JSON it prints holds:
        | path                   | value                             |
        | signal.name            | hotspot                           |
        | signal.items           | 2 items                           |
        | signal.items.0.subject | Kit::func parse(_: Bool, _: Bool) |
        | signal.items.0.score   | 3                                 |
        | signal.items.0.member  | true                              |
        | signal.items.1.subject | Kit::func format(_: Bool)         |
        | signal.items.1.score   | 1                                 |
        | signal.items.1.member  | false                             |

    Scenario: diff's JSON has the same changed function and figure
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {
            print("one")
        }
        """
      And the package's commits:
        | day | subject     | adds a line to |
        | 0   | Add a total |                |
        | 1   | Print more  | total          |
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the table under "Functions" is:
        | Function | Change  |
        | total    | changed |
      And the rows about functions under "Worse" are:
        | Where | Metric        | Before | After |
        | total | strippedLines | 3      | 4     |
      When "swiftstats diff HEAD~1 --format json" is run in a terminal
      Then the JSON it prints holds:
        | path                         | value             |
        | families                     | 1 item            |
        | families.0.key               | Kit::func total() |
        | families.0.statuses.0        | changed           |
        | functions                    | 1 item            |
        | functions.0.key              | Kit::func total() |
        | functions.0.metrics          | 1 item            |
        | functions.0.metrics.0.metric | strippedLines     |
        | functions.0.metrics.0.before | 3                 |
        | functions.0.metrics.0.after  | 4                 |

    Scenario: trend's JSON has the same dates and values
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {
            print("one")
        }
        """
      And the package's commits:
        | day | subject     | adds a line to |
        | 0   | Add a total |                |
        | 1   | Print more  | total          |
      And "swiftstats backfill --every 1" is run in a terminal
      When "swiftstats trend fileLength.total" is run in a terminal
      Then the table under "Package: fileLength.total" is:
        | Date       | Value |
        | 2026-01-01 | 3     |
        | 2026-01-02 | 4     |
      When "swiftstats trend fileLength.total --format json" is run in a terminal
      Then the JSON it prints holds:
        | path           | value                |
        | metric         | fileLength.total     |
        | points         | 2 items              |
        | points.0.date  | 2026-01-01T00:00:00Z |
        | points.0.value | 3                    |
        | points.1.date  | 2026-01-02T00:00:00Z |
        | points.1.value | 4                    |
