Feature: What changed between two commits
  `swiftstats diff <older>` compares a commit with the current one, function by function, and says what got better and
  what got worse. A reviewer can ask it whether a branch made anything measurably worse.

  Only the rows about functions are shown here. The same tables also have rows for each module and for the whole
  project. Docs/PRD.md §6.6 gives the whole rule.

  Rule: A figure that is better low is under Worse when it went up, and under Better when it went down

    Scenario: One function got more complex and another got simpler
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen { print("open") }
        }
        func format(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen && isLast { print("open") }
        }
        """
      And the files are committed on day 0 as "Add the reader"
      And the file Sources/Kit/Kit.swift is changed to:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen && isLast { print("open") }
        }
        func format(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen { print("open") }
        }
        """
      And the files are committed on day 1 as "Read the last line"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the rows about functions under "Worse" are:
        | Where | Metric        | Before | After |
        | parse | cognitive     | 1      | 2     |
        | parse | decisionCount | 1      | 2     |
      And the rows about functions under "Better" are:
        | Where  | Metric        | Before | After |
        | format | cognitive     | 2      | 1     |
        | format | decisionCount | 2      | 1     |

  Rule: Each function that differs is listed once, with what happened to it

    Scenario: One commit adds, changes, moves and removes a function each
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func changed() {
            print("one")
        }
        func moved() {
            print("moved")
        }
        func removed() {
            print("removed")
        }
        func same() {
            print("same")
        }
        """
      And the files are committed on day 0 as "Add the reader"
      And the file Sources/Kit/Kit.swift is changed to:
        """swift
        func added() {
            print("added")
        }
        func changed() {
            print("two")
        }
        func same() {
            print("same")
        }
        """
      And the file Sources/Kit/More.swift of module Kit:
        """swift
        func moved() {
            print("moved")
        }
        """
      And the files are committed on day 1 as "Tidy up"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the table under "Functions" is:
        | Function | Change  | File                                           |
        | added    | added   | Sources/Kit/Kit.swift                          |
        | changed  | changed | Sources/Kit/Kit.swift                          |
        | moved    | moved   | Sources/Kit/Kit.swift → Sources/Kit/More.swift |
        | removed  | removed | Sources/Kit/Kit.swift                          |

    Scenario: A function with a new name and the same body is renamed
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func sum() {
            print("one")
            print("two")
        }
        """
      And the files are committed on day 0 as "Add a sum"
      And the file Sources/Kit/Kit.swift is changed to:
        """swift
        func total() {
            print("one")
            print("two")
        }
        """
      And the files are committed on day 1 as "Call it a total"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the table under "Functions" is:
        | Function        | Change  |
        | total (was sum) | renamed |

    # Many functions can have the same single line, so it doesn't show that two of them are one.
    Scenario: A renamed function with a body of one line is removed and added instead
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func sum() {
            print("one")
        }
        """
      And the files are committed on day 0 as "Add a sum"
      And the file Sources/Kit/Kit.swift is changed to:
        """swift
        func total() {
            print("one")
        }
        """
      And the files are committed on day 1 as "Call it a total"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the table under "Functions" is:
        | Function | Change  |
        | sum      | removed |
        | total    | added   |

    # `extra` was added to main after the branch started. The branch never had it, but the diff reads as if the branch
    # had removed it. Docs/PRD.md §5 has the reviewer of a pull request ask whether the branch made anything worse.
    # Should `swiftstats diff main` compare with the commit where the branch started, as a pull request does?
    # https://github.com/Joseph-Cursio/SwiftStats/issues/207
    @undecided
    Scenario: A function that main got after the branch started counts as removed by the branch
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {
            print("one")
        }
        """
      And the files are committed on day 0 as "Add a total"
      And the branch rounding is checked out
      And the package's commits:
        | day | subject         | adds a line to |
        | 1   | Round the total | total          |
      And the branch main is checked out
      And the file Sources/Kit/Extra.swift of module Kit:
        """swift
        func extra() {
            print("extra")
        }
        """
      And the files are committed on day 2 as "Add something else"
      And the branch rounding is checked out
      When "swiftstats diff main" is run in a terminal
      Then the table under "Functions" is:
        | Function | Change  |
        | extra    | removed |
        | total    | changed |

  Rule: What the two scans didn't both measure is under "Not compared", with the reason

    Scenario: Coverage that nobody asked for and a tool that isn't installed aren't compared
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
      Then the table under "Not compared" includes:
        | Collector | Outcome       | Why                                                                                                                                                                                                     |
        | coverage  | not-collected | skipped in the older snapshot: not requested; scan --coverage runs it; skipped in the newer snapshot: not requested; scan --coverage runs it                                                            |
        | swiftlint | not-collected | skipped in the older snapshot: `swiftlint` not found on PATH; set collectors.swiftlint.path; skipped in the newer snapshot: `swiftlint` not found on PATH; set collectors.swiftlint.path |

    Scenario: With SwiftLint installed, a new finding of its is under Worse
      Given SwiftLint 1.0.0 is on the PATH
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total(_ price: Any) {
            print(price as? Int)
        }
        """
      And the files are committed on day 0 as "Add a total"
      And the file Sources/Kit/Kit.swift is changed to:
        """swift
        func total(_ price: Any) {
            print(price as! Int)
        }
        """
      And the files are committed on day 1 as "Print whole prices"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the rows about functions under "Worse" are:
        | Where | Metric                        | Before | After |
        | total | findings.swiftlint.force_cast | 0      | 1     |

  Rule: A commit nobody has scanned is scanned by the diff

    Scenario: A commit that had no snapshot has one after the diff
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
      When "swiftstats report --commit HEAD~1" is run in a terminal
      Then the exit code is 1
      And the error is "no snapshot of Package at HEAD~1; run `swiftstats scan` first"
      When "swiftstats diff HEAD~1" is run in a terminal
      Then the exit code is 0
      When "swiftstats report --commit HEAD~1" is run in a terminal
      Then the exit code is 0
      And the first section is "Signals"
