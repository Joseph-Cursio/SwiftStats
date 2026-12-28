Feature: Which commits are fixes
  SwiftStats counts the fixes each function has had, for the bug-prone, unstable-fixes and safe-to-leave lists, so it has
  to say which commits are fixes. A commit is one when its subject matches one of history.fix_patterns, its body one of
  history.fix_body_patterns, or the merge that brought it in is called a fix, unless its subject matches one of
  history.fix_exclude_patterns or its body one of history.fix_body_exclude_patterns, and unless it is a sweep: a commit
  that changed so many of the package's Swift files that it says nothing about any one function, or one the repository
  says to ignore.

  A merge is called a fix when the branch it merged matches one of history.fix_branch_patterns, or its title one of
  history.fix_patterns, and neither matches one of history.fix_exclude_patterns. The title is the first line after a
  subject that names a branch, where GitHub and GitLab put the pull request's title; any other subject is a title itself.

  The subject is the message's first paragraph and the body is the rest, trailers included, as git log gives them.

  The "why not" column is what the report says of a commit a fix pattern matches that doesn't count. It is empty for a
  fix, and for a commit no fix pattern matches, which the report doesn't list. The report also leaves out commits that
  changed none of the package's Swift files, and those older than history.window (90 days by default), though an older
  fix still counts in a function's all-time fixes.

  Docs/PRD.md §7.13 gives the rules and §10.1 the settings.

  Rule: By default a commit is a fix when its subject starts with fix, fixes, fixed or hotfix, or a line of its body with Fixes and an issue

    Scenario: The default fix patterns
      Given the commits:
        | subject                            |
        | Fix the total of an empty basket   |
        | fixes #12: the total is negative   |
        | Fixed the total                    |
        | fix(till): round to the penny      |
        | Hotfix for the till                |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                            | fix |
        | Fix the total of an empty basket   | yes |
        | fixes #12: the total is negative   | yes |
        | Fixed the total                    | yes |
        | fix(till): round to the penny      | yes |
        | Hotfix for the till                | yes |

    # Naming an issue to close says nothing of whether it was a bug or a feature.
    Scenario: The default body pattern
      Given the commits:
        | subject              | body                                                  |
        | Round to the penny   | Fixes #12                                             |
        | Round the total      | It was a penny out.\n\nfixed: ada/till#12             |
        | Round the tax        | Fixes https://github.com/ada/till/issues/12           |
        | Print the total      | Closes #12                                            |
        | Print the tax        | This also fixes #12.                                  |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject              | fix |
        | Round to the penny   | yes |
        | Round the total      | yes |
        | Round the tax        | yes |
        | Print the total      | no  |
        | Print the tax        | no  |

    Scenario: Subjects that only look like one
      Given the commits:
        | subject                         |
        | Add a till                      |
        | Fixture for an empty basket     |
        | Prefix each line with its price |
        | List the fixes in the report    |
        | Debug the till                  |
        | Close three bugs                |
        | Send bug reports to the owner   |
        | Add a regression test           |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                         | fix | why not |
        | Add a till                      | no  |         |
        | Fixture for an empty basket     | no  |         |
        | Prefix each line with its price | no  |         |
        | List the fixes in the report    | no  |         |
        | Debug the till                  | no  |         |
        | Close three bugs                | no  |         |
        | Send bug reports to the owner   | no  |         |
        | Add a regression test           | no  |         |

    Scenario: A revert isn't a fix for what the commit it undoes said
      The words in quotes, as git revert writes them, or after revert: are the undone commit's.

      Given the commits:
        | subject                     | body      |
        | Revert "Fix the total"      |           |
        | Revert "Round to the penny" | Fixes #12 |
        | revert: fix the total       | Fixes #12 |
        | revert(till): the total     | Fixes #12 |
        | revert!: the total          | Fixes #12 |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                     | fix | why not          |
        | Revert "Fix the total"      | no  |                  |
        | Revert "Round to the penny" | no  | excluded-subject |
        | revert: fix the total       | no  | excluded-subject |
        | revert(till): the total     | no  | excluded-subject |
        | revert!: the total          | no  | excluded-subject |

    Scenario: A revert is a fix when its own words say so
      Given the commits:
        | subject                                 | body                       |
        | Revert the new rounding                 | Fixes #12                  |
        | Fix the crash on an empty basket        | This reverts commit 1a2b3. |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                                 | fix |
        | Revert the new rounding                 | yes |
        | Fix the crash on an empty basket        | yes |

    Scenario: Lint and warning cleanups, and style: and chore: commits, aren't fixes
      A ! before the colon, which marks a breaking change, makes no difference.

      Given the commits:
        | subject                      | body      |
        | Fix SwiftLint line_length    |           |
        | Fix two lint violations      |           |
        | Fix a compiler warning       |           |
        | style: indent the till       | Fixes #12 |
        | chore(deps): bump GRDB       | Fixes #12 |
        | chore!: drop the workarounds | Fixes #12 |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                      | fix | why not          |
        | Fix SwiftLint line_length    | no  | excluded-subject |
        | Fix two lint violations      | no  | excluded-subject |
        | Fix a compiler warning       | no  | excluded-subject |
        | style: indent the till       | no  | excluded-subject |
        | chore(deps): bump GRDB       | no  | excluded-subject |
        | chore!: drop the workarounds | no  | excluded-subject |

  Rule: A commit is also a fix when the merge that brought it in is called one

    Scenario: By default a branch says so by starting with fix, bugfix or hotfix
      Given the commits:
        | subject         | merged by                                     |
        | Round the total | Merge pull request #7 from ada/fix/total      |
        | Round the tax   | Merge pull request #8 from ada/fix-tax        |
        | Round the tip   | Merge branch 'bugfix/tip'                     |
        | Round the fee   | Merge remote-tracking branch 'origin/fix/fee' |
        | Print the total | Merge pull request #9 from ada/print-total    |
        | Print the tax   | Merge branch 'fixtures/tax'                   |
        | Print the tip   | Merge branch 'main' into fix/tip              |
        | Print the fee   |                                               |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject         | fix |
        | Round the total | yes |
        | Round the tax   | yes |
        | Round the tip   | yes |
        | Round the fee   | yes |
        | Print the total | no  |
        | Print the tax   | no  |
        | Print the tip   | no  |
        | Print the fee   | no  |

    Scenario: A merge's title is read as a subject is
      Given the commits:
        | subject         | merged by                                                    |
        | Round the total | Merge pull request #7 from ada/total\n\nFix the total        |
        | Round the tax   | Merge branch 'tax' into 'main'\n\nFix the tax\n\nCloses #8   |
        | Round the tip   | Fix the tip (#9)                                             |
        | Print the total | Merge pull request #7 from ada/print\n\nPrint the fixed total |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject         | fix |
        | Round the total | yes |
        | Round the tax   | yes |
        | Round the tip   | yes |
        | Print the total | no  |

    Scenario: The exclusions hold for the merge, and for each commit it brought in
      Given the commits:
        | subject                  | merged by                                                     |
        | Wrap the long lines      | Merge pull request #7 from ada/fix-swiftlint-warnings         |
        | Wrap the long names      | Merge pull request #7 from ada/fix_lint_errors                |
        | Move the till            | Merge pull request #8 from ada/fix/till\n\nFix the violations |
        | Drop two lint exceptions | Merge pull request #9 from ada/fix/total                      |
        | Round the total          | Merge pull request #9 from ada/fix/total                      |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                  | fix | why not          |
        | Wrap the long lines      | no  |                  |
        | Wrap the long names      | no  |                  |
        | Move the till            | no  |                  |
        | Drop two lint exceptions | no  | excluded-subject |
        | Round the total          | yes |                  |

    Scenario: history.fix_branch_patterns takes the place of the default
      Given the configuration:
        """yaml
        history:
          fix_branch_patterns: ['^repair/']
        """
      And the commits:
        | subject         | merged by                 |
        | Round the total | Merge branch 'repair/sum' |
        | Round the tax   | Merge branch 'fix/tax'    |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject         | fix |
        | Round the total | yes |
        | Round the tax   | no  |

  Rule: A function's fixes are the ones that corrected it

    Scenario: The commit that adds a function isn't a fix of it
      Given the commits, oldest first, that each change total():
        | subject           |
        | Fix the basket    |
        | Print the total   |
      When SwiftStats reads the history
      Then total() has 2 changes
      And total() has 0 fixes, 0 of them repeated

    # Not every commit of such a branch is a fix, so together they say no more than that something was fixed.
    Scenario: Commits that only their branch calls fixes count as one
      Given the commits, oldest first, that each change total():
        | subject                | branch    |
        | Add the total          |           |
        | Round to the penny     | fix/penny |
        | Round once             | fix/penny |
        | Name the parts         | fix/penny |
      When SwiftStats reads the history
      Then total() has 4 changes
      And total() has 1 fixes, 0 of them repeated

    Scenario: Commits that say themselves that they are fixes each count
      Given the commits, oldest first, that each change total():
        | subject                | branch    |
        | Add the total          |           |
        | Fix the rounding       | fix/penny |
        | Fix the empty basket   | fix/penny |
        | Name the parts         | fix/penny |
      When SwiftStats reads the history
      Then total() has 2 fixes, 0 of them repeated

  Rule: A fix is repeated when it changes a line that another fix changed in the 14 days before

    Scenario: The same line, and another one
      Given the commits, oldest first, that each change total():
        | subject           | line |
        | Add the total     |      |
        | Fix the rounding  | 1    |
        | Fix the tax       | 2    |
        | Fix it for good   | 1    |
      When SwiftStats reads the history
      Then total() has 3 fixes, 1 of them repeated

    Scenario: Commits of one branch are one piece of work, and a second branch is another
      Given the commits, oldest first, that each change total():
        | subject           | branch      | line |
        | Add the total     |             |      |
        | Round to a penny  | fix/penny   | 1    |
        | Round it once     | fix/penny   | 1    |
        | Round the tax     | fix/penny   | 2    |
        | Round it down     | fix/penny-2 | 1    |
        | Round the tax up  | fix/penny-2 | 2    |
      When SwiftStats reads the history
      Then total() has 2 fixes, 1 of them repeated

  Rule: A repository's own patterns take the place of the defaults, list by list

    Scenario: Setting fix_patterns leaves the default exclusions in force
      Given the configuration:
        """yaml
        history:
          fix_patterns:
            - '^correct\b'
        """
      And the commits:
        | subject                     |
        | Correct the total           |
        | Correct a lint violation    |
        | Fix the total               |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                     | fix | why not          |
        | Correct the total           | yes |                  |
        | Correct a lint violation    | no  | excluded-subject |
        | Fix the total               | no  |                  |

    Scenario: Every pattern is case-insensitive, in every list
      Given the configuration:
        """yaml
        history:
          fix_patterns: ['^REPAIR\b']
          fix_exclude_patterns: ['\bDOCS\b']
          fix_body_patterns: ['^CLOSES #\d+']
          fix_body_exclude_patterns: ['^NO FUNCTIONAL CHANGE']
        """
      And the commits:
        | subject               | body                 |
        | repair the total      |                      |
        | repair the docs       |                      |
        | Round to the penny    | closes #12           |
        | repair the indents    | No functional change |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject               | fix | why not          |
        | repair the total      | yes |                  |
        | repair the docs       | no  | excluded-subject |
        | Round to the penny    | yes |                  |
        | repair the indents    | no  | excluded-body    |

  Rule: Each list reads only its own part of the message

    Scenario: The subject patterns never read the body
      Given the commits:
        | subject            | body                                |
        | Round to the penny | Fix a bug, a regression and #12.    |
        | Fix the total      | SwiftLint had no warnings about it. |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject            | fix | why not |
        | Round to the penny | no  |         |
        | Fix the total      | yes |         |

    Scenario: The body patterns never read the subject
      Given the configuration:
        """yaml
        history:
          fix_body_patterns: ['^closes #\d+']
          fix_body_exclude_patterns: ['\brefactor']
        """
      And the commits:
        | subject                      | body                  |
        | Closes #12                   |                       |
        | Fix the total and refactor   |                       |
        | Round to the penny           | Closes #12            |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                      | fix | why not |
        | Closes #12                   | no  |         |
        | Fix the total and refactor   | yes |         |
        | Round to the penny           | yes |         |

    Scenario: In a body, ^ and $ match at each line, and trailers are part of it
      Given the configuration:
        """yaml
        history:
          fix_body_patterns: ['^Closes: #\d+$']
        """
      And the commits:
        | subject            | body                                               |
        | Round to the penny | The total was a penny out.\n\nCloses: #12\nCo-Authored-By: Ada |
        | Print the total    | It closes: #12 and more.                           |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject            | fix |
        | Round to the penny | yes |
        | Print the total    | no  |

    Scenario: A body pattern that matches empty text matches a commit with no body
      Given the configuration:
        """yaml
        history:
          fix_body_patterns: ['.*']
        """
      And the commits:
        | subject         | body |
        | Print the total |      |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject         | fix |
        | Print the total | yes |

  Rule: Every commit is read, whatever characters its message holds

    # git's output marks where each commit starts with U+0001, a control character that a message can hold too, for
    # instance when a terminal's output was pasted into it.
    Scenario: A message that holds the control character that starts each commit in git's output
      Given the configuration:
        """yaml
        history:
          fix_body_patterns: ['^closes #\d+']
        """
      And the commits:
        | subject                  | body                          |
        | Fix one <U+0001> total   |                               |
        | Round to the penny       | It read <U+0001>.\nCloses #12 |
        | <U+0001>Print the total  | <U+0001>                      |
        | Fix the receipt          |                               |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                  | fix |
        | Fix one <U+0001> total   | yes |
        | Round to the penny       | yes |
        | <U+0001>Print the total  | no  |
        | Fix the receipt          | yes |

  Rule: An exclusion always wins

    Scenario: An excluded subject or body, whichever part said the commit is a fix
      Given the configuration:
        """yaml
        history:
          fix_body_patterns: ['^closes #\d+']
          fix_body_exclude_patterns: ['^no functional change']
        """
      And the commits:
        | subject                  | body                               |
        | Fix the total            | No functional change               |
        | Silence a warning        | Closes #12                         |
        | Round to the penny       | Closes #12\nNo functional change   |
        | Fix a lint violation     | No functional change               |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                  | fix | why not          |
        | Fix the total            | no  | excluded-body    |
        | Silence a warning        | no  | excluded-subject |
        | Round to the penny       | no  | excluded-body    |
        | Fix a lint violation     | no  | excluded-subject |

  Rule: A sweep never counts

    # Only Swift files that one of the package's targets compiles count, so documents and other Swift files don't.
    Scenario: A commit that changes more than 30 of the package's Swift files
      Given the commits:
        | subject                     | files |
        | Fix the total               | 30    |
        | Fix the total everywhere    | 31    |
        | Fix every lint violation    | 31    |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                     | fix | why not |
        | Fix the total               | yes |         |
        | Fix the total everywhere    | no  | sweep   |
        | Fix every lint violation    | no  | sweep   |

    Scenario: history.bulk_files sets how many files make a sweep
      Given the configuration:
        """yaml
        history:
          bulk_files: 2
        """
      And the commits:
        | subject                    | files |
        | Fix the total              | 2     |
        | Fix the total everywhere   | 3     |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                    | fix | why not |
        | Fix the total              | yes |         |
        | Fix the total everywhere   | no  | sweep   |

    # .git-blame-ignore-revs is read as the scanned commit holds it, so an edit that isn't committed does nothing.
    # .swiftstats.yml is read as it is on disk.
    Scenario: A commit the configuration or .git-blame-ignore-revs names, in full or by its first digits
      Given the configuration:
        """yaml
        history:
          ignore_revs: [1a2b3c4]
        """
      And .git-blame-ignore-revs holds:
        """
        # Reformat with swift-format
        5D6E7F8091A2B3C4D5E6F708192A3B4C5D6E7F80  # the whole package
        """
      And the commits:
        | subject                    | hash                                     |
        | Fix the total              | 1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d |
        | Fix the indents            | 5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80 |
        | Fix the receipt            | 9a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                    | fix | why not |
        | Fix the total              | no  | ignored |
        | Fix the indents            | no  | ignored |
        | Fix the receipt            | yes |         |

    # <0xE9> stands for that single byte, which is é in Latin-1 and is not valid UTF-8.
    Scenario: A comment in .git-blame-ignore-revs that isn't UTF-8
      Given .git-blame-ignore-revs holds:
        """
        # The caf<0xE9> menu, reformatted
        5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80
        """
      And the commits:
        | subject         | hash                                     |
        | Fix the indents | 5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80 |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject         | fix | why not |
        | Fix the indents | no  | ignored |

    Scenario: The report gives the first reason that applies: ignored, sweep, then excluded
      Given the configuration:
        """yaml
        history:
          ignore_revs: [1a2b3c4]
        """
      And the commits:
        | subject                     | hash                                     | files |
        | Fix a lint violation        | 1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d | 1     |
        | Fix the total everywhere    | 1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4e | 31    |
      When SwiftStats classifies the commits
      Then the commits are judged:
        | subject                     | fix | why not |
        | Fix a lint violation        | no  | ignored |
        | Fix the total everywhere    | no  | ignored |
