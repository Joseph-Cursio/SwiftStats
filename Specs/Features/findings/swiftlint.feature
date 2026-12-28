Feature: SwiftLint's findings
  SwiftStats runs SwiftLint on the folders of the package's targets, under the package's own .swiftlint.yml, and lists
  what it finds. Docs/PRD.md §7.7 gives the whole rule.

  Rule: Each finding is listed once, for the targets' files that the configuration has linted

    Background:
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func kit(_ value: Any) -> Int { value as! Int }
        """
      And the file Sources/App/App.swift of module App:
        """swift
        func app(_ value: Any) -> Int { value as! Int }
        """
      And the file Examples/Example.swift of no target:
        """swift
        func example(_ value: Any) -> Int { value as! Int }
        """

    Scenario: The configuration lists no folders
      Given SwiftLint's configuration:
        """yaml
        only_rules: [force_cast]
        """
      When SwiftStats runs SwiftLint
      Then SwiftLint's findings are:
        | place                   | rule       |
        | Sources/App/App.swift:1 | force_cast |
        | Sources/Kit/Kit.swift:1 | force_cast |

    # For each folder it is given, SwiftLint lints the whole list. With two targets every finding came twice, and the
    # example's too.
    Scenario: The configuration lists folders to lint
      Given SwiftLint's configuration:
        """yaml
        only_rules: [force_cast]
        included:
          - Sources
          - Examples
        """
      When SwiftStats runs SwiftLint
      Then SwiftLint's findings are:
        | place                   | rule       |
        | Sources/App/App.swift:1 | force_cast |
        | Sources/Kit/Kit.swift:1 | force_cast |

    Scenario: The list leaves a target out
      Given SwiftLint's configuration:
        """yaml
        only_rules: [force_cast]
        included:
          - Sources/Kit
        """
      When SwiftStats runs SwiftLint
      Then SwiftLint's findings are:
        | place                   | rule       |
        | Sources/Kit/Kit.swift:1 | force_cast |
