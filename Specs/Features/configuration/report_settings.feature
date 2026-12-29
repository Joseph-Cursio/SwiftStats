Feature: Settings that change what the lists show
  `.swiftstats.yml` says which files count as generated code by their names, how many days of history count as recent, and how long a list
  may get. The lists shown here are the hotspots: a function's changes in the recent days times its complexity.

  The limits' keys, defaults and ranges are in signal_thresholds.feature. Docs/PRD.md §8 and §10.1 give the whole
  rules.

  Rule: A function in generated code stays off the lists

    `generated:` replaces the default patterns, which match names such as Kit.generated.swift, so a file they match is
    ordinary code again unless the new list has them too. A file that starts with a known header, such as
    "DO NOT EDIT" or Sourcery's, is generated code whatever its name.

    Scenario Outline: With <patterns>, the hotspots are <first> and parse
      Given the configuration:
        """yaml
        generated: <generated>
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the file Sources/Kit/Kit.generated.swift of module Kit:
        """swift
        func made(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the file Sources/Kit/Vendored/Copy.swift of module Kit:
        """swift
        func copied(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the package's commits:
        | day | subject        | adds a line to      |
        | 0   | Add the reader |                     |
        | 100 | Read more      | parse, made, copied |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score |
        | <first>  | 1     |
        | parse    | 1     |

      # A key without a value counts as one that isn't there.
      Examples:
        | patterns              | generated          | first  |
        | the default patterns  |                    | copied |
        | a pattern of your own | ["**/Vendored/**"] | made   |

    Scenario: A file says that it is generated, and no pattern matches it
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And the file Sources/Kit/Made.swift of module Kit:
        """swift
        // Generated using Sourcery 2.0. DO NOT EDIT
        func made(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score |
        | parse    | 1     |

  Rule: `history.window` sets how many days of history count as recent

    # The last commit is on day 300, so parse, the more complex one, was changed 100 days before it.
    Scenario Outline: With <days>, the first hotspot is <first>
      Given the configuration:
        """yaml
        history:
          window: <window>
        """
      And the file Sources/Kit/Kit.swift of module Kit:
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
      And the package's commits:
        | day | subject        | adds a line to |
        | 0   | Add the reader |                |
        | 200 | Read more      | parse          |
        | 300 | Print it       | format         |
      And "swiftstats scan" is run in a terminal
      When "swiftstats top hotspot --limit 1" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score   |
        | <first>  | <score> |

      # A key without a value counts as one that isn't there.
      Examples:
        | days              | window | first  | score |
        | the default days  |        | format | 1     |
        | a window of 180d  | 180d   | parse  | 3     |

  Rule: A changed limit counts from the next report on a commit, without a new scan

    # 10% of these four functions is one, and 50% is two.
    Scenario: The report on a commit uses the new limit
      Given the configuration:
        """yaml
        signals:
          hotspot:
            threshold: 10
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func format(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func third() {}
        func fourth() {}
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report --commit HEAD" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score |
        | parse    | 3     |
      When the file .swiftstats.yml is changed to:
        """yaml
        signals:
          hotspot:
            threshold: 50
        """
      And "swiftstats report --commit HEAD" is run in a terminal
      Then the table under "Hotspots" is:
        | Function | Score |
        | parse    | 3     |
        | format   | 1     |

    # Docs/PRD.md §8 has the lists made with the limits set when a report is made. But §10 refuses a report on a working
    # tree that changed since its scan, and .swiftstats.yml counts as such a change, like any other file. Should a change
    # of limits alone be let through?
    # https://github.com/Joseph-Cursio/SwiftStats/issues/209
    @undecided
    Scenario: The report on the working tree asks for a new scan after a limit changed
      Given the configuration:
        """yaml
        signals:
          hotspot:
            threshold: 10
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func parse(_ isOpen: Bool, _ isLast: Bool) {
            if isOpen {
                if isLast { print("last") }
            }
        }
        func format(_ isOpen: Bool) {
            if isOpen { print("open") }
        }
        func third() {}
        func fourth() {}
        """
      And "swiftstats scan" is run in a terminal
      When the file .swiftstats.yml is changed to:
        """yaml
        signals:
          hotspot:
            threshold: 50
        """
      And "swiftstats report" is run in a terminal
      Then the exit code is 1
      And the error is "Package's working tree has changed since its last scan; run `swiftstats scan`, or pass --commit HEAD for HEAD's clean snapshot"
