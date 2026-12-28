Feature: Functions to delete with their tests
  A function no production code uses can still cost time: tests run it, and so do mutation runs. When a scan has looked
  for unused code and run mutations, the report lists such functions, to delete together with their tests. A mutant that
  a test killed shows that a test runs the function.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, and no library product offers the
  package's public functions to other packages. An app depends on every module, unless a scenario says otherwise. What
  outskirts and SwiftMutator found is given, not looked for.

  Docs/PRD.md §8 gives the whole rule.

  Rule: Code in a module only test targets depend on isn't judged

    # Such a module is usually a test helper: that no production code uses it is what it is for, and deleting it would
    # break the tests. Its functions used to be listed.
    Scenario: A helper module of the tests
      Given only test targets depend on module Helpers
      And the file Sources/Helpers/Check.swift of module Helpers:
        """swift
        public func check(_ value: Int) -> Bool { value > 0 }
        """
      And the file Sources/Kit/Total.swift of module Kit:
        """swift
        public func isLarge(_ total: Int) -> Bool { total > 100 }
        """
      And the file Tests/KitTests/TotalTests.swift of module KitTests:
        """swift
        import Helpers
        import Kit
        import Testing

        @Test func large() { #expect(check(1) && isLarge(101)) }
        """
      When production code uses none of these functions, and tests kill a mutant in each:
        | function                            |
        | Helpers::func check(_: Int) -> Bool |
        | Kit::func isLarge(_: Int) -> Bool   |
      Then the report judges the unused functions:
        | function                            | delete with its tests |
        | Helpers::func check(_: Int) -> Bool | no                    |
        | Kit::func isLarge(_: Int) -> Bool   | yes                   |

    Scenario: The same module, which the app depends on too
      Given the file Sources/Helpers/Check.swift of module Helpers:
        """swift
        public func check(_ value: Int) -> Bool { value > 0 }
        """
      When production code uses none of these functions, and tests kill a mutant in each:
        | function                            |
        | Helpers::func check(_: Int) -> Bool |
      Then the report judges the unused functions:
        | function                            | delete with its tests |
        | Helpers::func check(_: Int) -> Bool | yes                   |

    Scenario: Nothing else is unused
      Given only test targets depend on module Helpers
      And the file Sources/Helpers/Check.swift of module Helpers:
        """swift
        public func check(_ value: Int) -> Bool { value > 0 }
        """
      And the file Tests/KitTests/CheckTests.swift of module KitTests:
        """swift
        import Helpers
        import Testing

        @Test func positive() { #expect(check(1)) }
        """
      When production code uses none of these functions, and tests kill a mutant in each:
        | function                            |
        | Helpers::func check(_: Int) -> Bool |
      Then the report leaves the list out, since "every function no production code uses (1) is in a target only test targets depend on (Helpers)"
