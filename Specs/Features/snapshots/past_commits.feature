Feature: A package that depends on a folder around it, at a past commit
  `swiftstats diff` and `swiftstats backfill` scan a past commit from a copy of the package in a temporary folder.
  SwiftPM names a package in a folder after that folder: for `.package(path: "..")`, after the one around the package.
  So the copy is in folders of the same names, and SwiftPM finds the package under the name the manifest uses.

  Docs/PRD.md §10 says how a past commit is scanned.

  Rule: A dependency keeps its name, wherever the folder is

    # The folder depended on is always Kit. SwiftPM writes the name in lower case.
    Scenario Outline: The package <package> depends on <path>
      Given the package <package> depends on <path>, in the repository <repository>
      When SwiftStats backfills every commit
      Then the backfill scans 2 commits, and says ""
      And both scans say the package depends on kit

      Examples: The folder is around the package
        | package         | path  | repository |
        | Kit/Example     | ..    | Kit        |
        | Kit/Samples/App | ../.. | Kit        |

      Examples: The folder is outside the repository
        | package | path | repository |
        | Kit/App | ..   | Kit/App    |

      Examples: The folder is beside the package
        | package  | path   | repository |
        | App      | ../Kit | App        |

    Scenario: A diff
      Given the package Kit/Example depends on .., in the repository Kit
      When SwiftStats diffs the first commit with the last
      Then the only function the diff adds is later()
