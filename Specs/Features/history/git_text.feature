Feature: Odd names, messages and settings in git
  A function's history comes from git: the commits that changed it, which of them are fixes, and how the repository
  merges its branches. Git keeps names and messages as bytes, and nothing makes them UTF-8, so one old commit or one
  file added on another system can hold something else. A user's git settings can also change what git prints. Neither
  changes the history SwiftStats reads.

  <0xE9> stands for that single byte, which is é in Latin-1 and is not valid UTF-8.

  Docs/PRD.md §7.13 says how the history is read.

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
