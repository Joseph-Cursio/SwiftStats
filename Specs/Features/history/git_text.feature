Feature: Odd names, messages and settings in git
  A function's history comes from git: the commits that changed it, which of them are fixes, and how the repository
  merges its branches. Git keeps names and messages as bytes, and nothing makes them UTF-8, so one old commit or one
  file added on another system can hold something else. A user's git settings can also change what git prints. Neither
  changes the history SwiftStats reads. A file with such a name can't be written on macOS, so a scan of that commit is
  made without it. When that scan fails, the reason given names the file too.

  <0xE9> stands for that single byte, which is é in Latin-1 and is not valid UTF-8.

  Docs/PRD.md §7.13 says how the history is read, and §10 how a past commit is scanned.

  Rule: A git setting never changes the history

    Scenario Outline: <setting> set to <value>
      Given the commits, oldest first, that each change total():
        | subject            |
        | Add the total (#1) |
        | Fix 合計 (#2)      |
        | Tidy up (#3)       |
      And the git setting <setting> is <value>
      When SwiftStats reads the history
      Then total() has 3 changes
      And the fixes in the history are:
        | subject       |
        | Fix 合計 (#2) |
      And the repository merges by squash

      Examples: The encoding git prints messages in
        | setting                | value     |
        | i18n.logOutputEncoding | SHIFT-JIS |
        | i18n.logOutputEncoding | UTF-16    |
        | i18n.commitEncoding    | UTF-16    |

      Examples: A file that isn't there, for the order git lists files in
        | setting        | value         |
        | diff.orderFile | no-such-order |

  Rule: One name or message that isn't UTF-8 spoils nothing else

    Scenario: A file name
      Given the commits, oldest first, that each change total():
        | subject       |
        | Add the total |
        | Fix the total |
        | Tidy up       |
      And a last commit adds the file caf<0xE9>.txt
      When SwiftStats reads the history
      Then total() has 3 changes

    # A repository merges by squash when fewer than a fifth of its commits are merges and at least half of its subjects
    # end in a pull request's number: here, two of four.
    Scenario: A commit's subject
      Given the commits, oldest first, that each change total():
        | subject                   |
        | Add the total             |
        | Fix caf<0xE9> prices (#2) |
        | Round to the penny (#3)   |
        | Print the total           |
      When SwiftStats reads the history
      Then the repository merges by squash
      And total() has 4 changes
      And the fixes in the history are:
        | subject              |
        | Fix café prices (#2) |

  Rule: A past commit is scanned without the files macOS can't hold, and the scan says which

    # Both check the commit out into a temporary folder. macOS refuses the name, which once failed the whole commit.
    Background:
      Given the commits, oldest first, that each change total():
        | subject       |
        | Add the total |
        | Fix the total |
      And a last commit adds the file Sources/Lib/caf<0xE9>.swift

    Scenario: A diff
      When SwiftStats diffs the first commit with the last
      Then the diff's only warning is "the newer snapshot left out 1 file whose path isn't UTF-8, which macOS can't hold: `Sources/Lib/caf\xE9.swift`"

    Scenario: A backfill
      When SwiftStats backfills every commit
      Then the backfill scans 3 commits, and says "left out 1 file whose path isn't UTF-8, which macOS can't hold: `Sources/Lib/caf\xE9.swift`"

  Rule: A past commit that can't be scanned without such a file fails, and the reason names the file

    # SwiftPM refuses a target with no source, and the commit's own copy of it has one.
    Scenario: The only file of a target
      Given the commits, oldest first, that each change total():
        | subject       |
        | Add the total |
        | Fix the total |
      And a last commit adds the target Only with the one file Sources/Only/caf<0xE9>.swift
      When SwiftStats backfills every commit
      Then the backfill scans 2 commits, and says "`swift package describe` exited with status 1: `error: Source files for target Only should be located under 'Sources/Only'`; the export left out 1 file whose path isn't UTF-8, which macOS can't hold: `Sources/Only/caf\xE9.swift`"
