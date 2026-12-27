Feature: What counts as a change to the working tree
  A scan is stored with the commit it was made at and the changes not yet
  committed. `swiftstats report` shows it only while both are still the same,
  and asks for a new scan once the working tree has changed. `scan --resume`
  goes by the same rule, and so does a scan that keeps earlier coverage,
  mutation or index results.

  Background:
    Given the file Sources/Lib/One.swift of module Lib:
      """swift
      func one() -> Int { 1 }
      """

  # SwiftPM writes its process's number in .build/.lock, so each build, and
  # each command that only reads the package, leaves another text there. The
  # package here has no .gitignore.
  Rule: What SwiftPM and SwiftStats write for themselves isn't a change

    Scenario Outline: Writing <file> leaves the scan current
      When SwiftStats scans the package, and the file <file> is written after that
      Then the report shows that scan

      Examples:
        | file                   |
        | .build/.lock           |
        | .build/debug/One.swift |
        | .swiftstats/notes.txt  |

  # A plugin's output can be committed there, and a target can take its sources from it.
  Rule: A committed file in .build is a change once it is edited, as git says

    Scenario: A source that is committed there
      Given the file .build/gen/Made.swift of module gen:
        """swift
        func made() -> Int { 1 }
        """
      When SwiftStats scans the package, and the file .build/gen/Made.swift is written after that
      Then the report asks for a new scan

    Scenario: SwiftPM's own file beside a committed one
      Given the file .build/gen/Made.swift of module gen:
        """swift
        func made() -> Int { 1 }
        """
      When SwiftStats scans the package, and the file .build/.lock is written after that
      Then the report shows that scan

  Rule: Any other file that git doesn't ignore is a change

    Scenario Outline: Writing <file> makes the scan out of date
      When SwiftStats scans the package, and the file <file> is written after that
      Then the report asks for a new scan

      Examples:
        | file                  |
        | Sources/Lib/One.swift |
        | Sources/Lib/Two.swift |
        | notes.txt             |
        | .builds/notes.txt     |

  # A build reads a submodule's files as they are on disk, new ones too.
  Rule: A change inside a submodule is a change

    Scenario Outline: Writing <file> with a submodule in <folder>
      Given the submodule <folder> holds the file Core.swift:
        """swift
        func core() -> Int { 1 }
        """
      When SwiftStats scans the package, and the file <file> is written after that
      Then the report asks for a new scan

      Examples:
        | folder           | file                        |
        | Vendor/Core      | Vendor/Core/Core.swift      |
        | Vendor/Core      | Vendor/Core/New.swift       |
        | DerivedData/Core | DerivedData/Core/Core.swift |

    Scenario: What SwiftPM writes in a submodule isn't a change
      Given the submodule Vendor/Core holds the file Core.swift:
        """swift
        func core() -> Int { 1 }
        """
      When SwiftStats scans the package, and the file Vendor/Core/.build/.lock is written after that
      Then the report shows that scan
