Feature: The time limit of a branch's mutants
  SwiftMutator stops a mutant's tests after a time limit. Left to itself, it
  works the limit out from how long the tests take in each run, so two runs of
  one package rarely have the same. `scan --mutation --since` keeps an earlier
  run's results for the files that didn't change, and has SwiftMutator test the
  rest. A mutant whose tests end in time ends the same under a longer limit, so
  only one that timed out under a shorter limit than the earlier run's is tested
  again, under the earlier run's.

  Background:
    Given the file Sources/Lib/Two.swift of module Lib:
      """swift
      func one() -> Bool { 1 < 2 }
      """
    And the later commit "Edit" replaces "1 < 2" with "1 < 3" in the file Sources/Lib/Two.swift

  Scenario: A timeout under a shorter limit than the earlier run's is tested again
    Given SwiftMutator gives the first commit's mutant a time limit of 28.69 seconds
    And SwiftMutator gives the last commit's mutant a time limit of 20 seconds
    And the tests of the last commit's mutant pass after 25 seconds
    When SwiftStats runs the mutations of what changed since the first commit
    Then the last commit's mutant "survived"

  Scenario: A mutant that takes longer than both limits still times out
    Given SwiftMutator gives the first commit's mutant a time limit of 28.69 seconds
    And SwiftMutator gives the last commit's mutant a time limit of 20 seconds
    And the tests of the last commit's mutant pass after 3600 seconds
    When SwiftStats runs the mutations of what changed since the first commit
    Then the last commit's mutant "timed out"

  Scenario: Tests that became slower keep their own, longer limit
    Given SwiftMutator gives the first commit's mutant a time limit of 20 seconds
    And SwiftMutator gives the last commit's mutant a time limit of 60 seconds
    And the tests of the last commit's mutant pass after 45 seconds
    When SwiftStats runs the mutations of what changed since the first commit
    Then the last commit's mutant "survived"

  Scenario: A limit in .swiftstats.yml is the only one
    Given the configuration:
      """yaml
      collectors:
        swiftmutator:
          options:
            timeout: 15
      """
    And SwiftMutator gives the first commit's mutant a time limit of 28.69 seconds
    And SwiftMutator gives the last commit's mutant a time limit of 20 seconds
    And the tests of the last commit's mutant pass after 18 seconds
    When SwiftStats runs the mutations of what changed since the first commit
    Then the last commit's mutant "timed out"
