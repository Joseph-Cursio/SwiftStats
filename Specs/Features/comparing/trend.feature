Feature: How a figure changed over time
  `swiftstats trend <metric>` follows one figure over the branch's commits that have a snapshot, the oldest first. `swiftstats
  backfill` scans past commits, so that a trend doesn't start on the day someone first ran a scan.

  The figure here is fileLength.total: how many lines of production code the package has, comments and empty lines
  left out. `--part tests` would follow the tests instead. Day
  0 is Thursday 1 January 2026, and each commit is made at midnight UTC. In the time zone of these scenarios, New
  York's, that is still the evening before. Docs/PRD.md §7.13 and §10 give the whole rules.

  Background:
    Given the file Sources/Kit/Kit.swift of module Kit:
      """swift
      func total() {
          print("one")
      }
      """

  Rule: A trend has a row for each commit made on the branch itself that has a snapshot, and none for the others

    # The diff scans the two commits it compares, and leaves out the one between them.
    Scenario: The commit of 2 January was never scanned, so it has no row
      Given the package's commits:
        | day | subject       | adds a line to |
        | 0   | Add a total   |                |
        | 1   | Print more    | total          |
        | 2   | Print it all  | total          |
      And "swiftstats diff HEAD~2" is run in a terminal
      When "swiftstats trend fileLength.total" is run in a terminal
      Then the table under "Package: fileLength.total" is:
        | Date       | Value |
        | 2026-01-01 | 3     |
        | 2026-01-03 | 5     |

    Scenario: The commits of a merged branch have no row, and the merge has one
      Given the package's commits:
        | day | subject     | adds a line to |
        | 0   | Add a total |                |
      And "swiftstats scan" is run in a terminal
      And the branch longer is checked out
      And the package's commits:
        | day | subject    | adds a line to |
        | 1   | Print more | total          |
      And "swiftstats scan" is run in a terminal
      And the branch longer is merged into main on day 2
      And "swiftstats scan" is run in a terminal
      When "swiftstats trend fileLength.total" is run in a terminal
      Then the table under "Package: fileLength.total" is:
        | Date       | Value |
        | 2026-01-01 | 3     |
        | 2026-01-03 | 4     |
      And under "Package: fileLength.total" it says "1 snapshots of commits off the first-parent line are not shown."

  Rule: A figure that wasn't measured is shown as missing, not as 0

    Scenario: Coverage that nobody has measured has no value
      Given "swiftstats scan" is run in a terminal
      When "swiftstats trend coverage.lines.percent" is run in a terminal
      Then the table under "Package: coverage.lines.percent" is:
        | Date       | Value |
        | 2026-01-01 | —     |

    # The figure is called fileLength.total. Coverage that nobody measured looks the same in the scenario above, so a
    # reader can't tell a slip in the name from a figure that is missing. Docs/PRD.md §10 has a misspelt count shown so.
    # Should a name that no snapshot has be refused instead, as `top` refuses a list that doesn't exist?
    # https://github.com/Joseph-Cursio/SwiftStats/issues/208
    @undecided
    Scenario: A figure that doesn't exist is shown as missing too
      Given "swiftstats scan" is run in a terminal
      When "swiftstats trend fileLength.totals" is run in a terminal
      Then the exit code is 0
      And the table under "Package: fileLength.totals" is:
        | Date       | Value |
        | 2026-01-01 | —     |

  Rule: By default, a backfill scans the last commit of each week, from Monday to Sunday in UTC

    # 4 and 11 January are Sundays, and 5 and 12 January are Mondays.
    Scenario: Five commits in three weeks give three snapshots
      Given the package's commits:
        | day | subject      | adds a line to |
        | 0   | Add a total  |                |
        | 3   | Print more   | total          |
        | 4   | Print twice  | total          |
        | 10  | Print it all | total          |
        | 11  | Print again  | total          |
      And "swiftstats backfill" is run in a terminal
      When "swiftstats trend fileLength.total" is run in a terminal
      Then the table under "Package: fileLength.total" is:
        | Date       | Value |
        | 2026-01-04 | 4     |
        | 2026-01-11 | 6     |
        | 2026-01-12 | 7     |

  Rule: A backfill skips a commit that has a snapshot

    Scenario: Of three commits, the one that was scanned already is skipped
      Given the package's commits:
        | day | subject      | adds a line to |
        | 0   | Add a total  |                |
        | 1   | Print more   | total          |
        | 2   | Print it all | total          |
      And "swiftstats scan" is run in a terminal
      When "swiftstats backfill --every 1" is run in a terminal
      Then it says "Backfill of 3 commits: 2 scanned, 1 skipped, 0 kept, 0 failed."
      When "swiftstats trend fileLength.total" is run in a terminal
      Then the table under "Package: fileLength.total" is:
        | Date       | Value |
        | 2026-01-01 | 3     |
        | 2026-01-02 | 4     |
        | 2026-01-03 | 5     |
