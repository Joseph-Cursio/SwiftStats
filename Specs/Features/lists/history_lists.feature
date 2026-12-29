Feature: Which functions the lists based on history name
  Four lists come from a function's history in git. "hotspot" names complex functions that change often, "bug-prone"
  those with many fixes, the newer ones counting for more, "unstable-fixes" those whose fixes don't hold, and
  "safe-to-leave" complex ones that nobody has had to touch. All but "bug-prone" look at the last 90 days before the
  scanned commit, by default.

  `swiftstats top` prints one list. A member of hotspot and bug-prone is marked "yes", and the functions ranked below
  the members are printed too. The other two lists print only their members.

  The complexity is the cognitive one: here 1 for an `if`, and 3 for an `if` inside another. Which commits are fixes
  is in fix_commits.feature, and tests-not-keeping-up, which also comes from history, is in test_changes.feature. Docs/PRD.md §7.13 and §8 give
  the whole rules.

  Rule: A hotspot's score is its changes in the last 90 days times its complexity

    Scenario: A function that lacks either changes or complexity isn't ranked
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func load(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func format(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func plain() {
            print("plain")
        }
        func quiet(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        """
      And the package's commits:
        | day | subject         | adds a line to             |
        | 0   | Add the reader  |                            |
        | 100 | Read more       | parse, load, format, plain |
        | 110 | Read even more  | parse, format, plain       |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Changes | Cognitive |
        | parse    | 6     | 2       | 3         |
        | load     | 3     | 1       | 3         |
        | format   | 2     | 2       | 1         |

    # The last commit is on day 100, so these changes are 89 and 91 days before it.
    Scenario: A change 89 days ago counts, and one 91 days ago doesn't
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func inside(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func outside(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func plain() {
            print("plain")
        }
        """
      And the package's commits:
        | day | subject        | adds a line to |
        | 0   | Add the reader |                |
        | 9   | Read more      | outside        |
        | 11  | Read even more | inside         |
        | 100 | Print it       | plain          |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Changes |
        | inside   | 1     | 1       |

  Rule: The top 10% of the package's functions are hotspots, ties included, and tests and generated code don't count

    # A share that isn't whole is rounded up: 10% of 11 is two functions. Ten and a test's, or a generated one, would be
    # 11 as well.
    Scenario Outline: Of <count> functions, the second is a hotspot: <second>
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func first(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func second(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func third() {}
        func fourth() {}
        func fifth() {}
        func sixth() {}
        func seventh() {}
        func eighth() {}
        func ninth() {}
        func tenth() {}
        <one more>
        """
      And the file Sources/Kit/Kit.generated.swift of module Kit:
        """swift
        func made() {}
        """
      And the file Tests/KitTests/KitTests.swift of module KitTests:
        """swift
        func check() {}
        """
      And the package's commits:
        | day | subject        | adds a line to |
        | 0   | Add the reader |                |
        | 100 | Read more      | first, second  |
        | 110 | Read even more | first          |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Member   |
        | first    | 2     | yes      |
        | second   | 1     | <second> |

      Examples:
        | count | one more           | second |
        | 10    |                    | no     |
        | 11    | func eleventh() {} | yes    |

    Scenario: Two functions that share the last place are both hotspots
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func load(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func parse(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the package's commits:
        | day | subject        | adds a line to |
        | 0   | Add the reader |                |
        | 100 | Read more      | load, parse    |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score | Member |
        | load     | 1     | yes    |
        | parse    | 1     | yes    |

  Rule: A bug-prone function's score is its fixes, each worth half as much for every 90 days that have passed

    Scenario: Two fixes count for more than one, a new one for more than an old one, and other changes for nothing
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func fixedTwice() {
            print("twice")
        }
        func fixedNow() {
            print("now")
        }
        func fixedBefore() {
            print("before")
        }
        func fixedLongAgo() {
            print("long ago")
        }
        func changed() {
            print("changed")
        }
        """
      And the package's commits:
        | day | subject           | adds a line to          |
        | 0   | Add the reader    |                         |
        | 20  | Fix the header    | fixedLongAgo            |
        | 110 | Fix the total     | fixedBefore, fixedTwice |
        | 150 | Add a subtotal    | changed                 |
        | 200 | Fix the rounding  | fixedNow, fixedTwice    |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top bug-prone" is run in a terminal
      Then the table under "Bug-prone" is:
        | Function     | Score | Member |
        | fixedTwice   | 1.50  | yes    |
        | fixedNow     | 1     | no     |
        | fixedBefore  | 0.50  | no     |
        | fixedLongAgo | 0.25  | no     |

  Rule: Unstable fixes are changes undone in the last 90 days, and fixes of a line that a fix had changed 14 days before

    # The discount's change was undone 96 days before the last commit.
    Scenario: A function whose change was reverted is listed, and one whose change stayed isn't
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {
            print("total")
        }
        func tax() {
            print("tax")
        }
        func discount() {
            print("discount")
        }
        """
      And the package's commits:
        | day | subject                     | adds a line to | takes that line out of |
        | 0   | Add the till                |                |                        |
        | 5   | Round the discount          | discount       |                        |
        | 6   | Revert "Round the discount" |                | discount               |
        | 100 | Round the total             | total          |                        |
        | 101 | Round the tax               | tax            |                        |
        | 102 | Revert "Round the total"    |                | total                  |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top unstable-fixes" is run in a terminal
      Then the table under "Unstable fixes" is:
        | Function | Score | Reverts | Repeated fixes |
        | total    | 1     | 1       | 0              |

    # Each function is fixed on day 100, and changed once more, but for `fixedLongAgo`, fixed twice at the start, and
    # `fixedOnce`, whose line a change that isn't a fix added.
    Scenario: A second fix counts if it changes the same line and comes 14 days later, not 15
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func fixedAgain() {
            print("again")
        }
        func fixedElsewhere() {
            print("elsewhere")
        }
        func fixedMuchLater() {
            print("later")
        }
        func reworded() {
            print("reworded")
        }
        func fixedLongAgo() {
            print("long ago")
        }
        func fixedOnce() {
            print("once")
        }
        """
      And the package's commits:
        | day | subject             | adds a line to                                       | rewrites that line in |
        | 0   | Add the till        |                                                      |                       |
        | 5   | Fix the old total   | fixedLongAgo                                         |                       |
        | 7   | Fix the old one too |                                                      | fixedLongAgo          |
        | 99  | Word the total      | fixedOnce                                            |                       |
        | 100 | Fix the total       | fixedAgain, fixedElsewhere, fixedMuchLater, reworded | fixedOnce             |
        | 114 | Fix the total again | fixedElsewhere                                       | fixedAgain            |
        | 114 | Reword the total    |                                                      | reworded              |
        | 115 | Fix the total twice |                                                      | fixedMuchLater        |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top unstable-fixes" is run in a terminal
      Then the table under "Unstable fixes" is:
        | Function   | Score | Reverts | Repeated fixes |
        | fixedAgain | 1     | 0       | 1              |

  Rule: A function is safe to leave when it is complex, wasn't added or changed in the last 90 days, and was never fixed

    # The last commit is on day 100. `older` was last changed 91 days before it, and `touched` 89 days before.
    Scenario: A function that is simple, new, once fixed or lately changed stays off the list
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func settled(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func older(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func touched(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func fixed(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func plain() {
            print("plain")
        }
        func printed() {
            print("printed")
        }
        """
      And the package's commits:
        | day | subject        | adds a line to |
        | 0   | Add the reader |                |
        | 5   | Fix the reader | fixed          |
        | 9   | Read more      | older          |
        | 11  | Read even more | touched        |
      And the file Sources/Kit/New.swift of module Kit:
        """swift
        func new(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the files are committed on day 50 as "Add a writer"
      And the package's commits:
        | day | subject  | adds a line to |
        | 100 | Print it | printed        |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top safe-to-leave" is run in a terminal
      Then the table under "Safe to leave" is:
        | Function | Score | Cognitive | First seen |
        | settled  | 3     | 3         | 2026-01-01 |
        | older    | 1     | 1         | 2026-01-01 |
