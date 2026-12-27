Feature: The time limit of a resumed run's mutants
  SwiftMutator stops a mutant's tests after a time limit. Left to itself, it
  works the limit out from how long the tests take, once for a run and again
  when `scan --mutation --resume` continues it. The two are rarely the same. A
  mutant that timed out under the shorter one might not under the longer one,
  so once the run is finished, SwiftStats has SwiftMutator test it again, under
  the longest limit any part of the run had. That takes longer, but every
  mutant is then judged alike.

  # The run has two mutants. It is interrupted once the first is tested, and
  # the resume tests the second.
  Background:
    Given the file Sources/Lib/Two.swift of module Lib:
      """swift
      func one() -> Bool { 1 < 2 }
      func two() -> Bool { 2 < 3 }
      """

  Scenario: A timeout before the interruption, under a shorter limit
    Given SwiftMutator gives the interrupted run a time limit of 20 seconds
    And SwiftMutator gives its resume a time limit of 30.39 seconds
    And the tests of the mutant tested before the interruption pass after 25 seconds
    When SwiftStats resumes the interrupted mutation run
    Then the mutant tested before the interruption "survived"
    And the mutation run has no note

  Scenario: A mutant that takes longer than both limits still times out
    Given SwiftMutator gives the interrupted run a time limit of 20 seconds
    And SwiftMutator gives its resume a time limit of 30.39 seconds
    And the tests of the mutant tested before the interruption pass after 3600 seconds
    When SwiftStats resumes the interrupted mutation run
    Then the mutant tested before the interruption "timed out"
    And the mutation run has no note

  # The rest of the run is finished, so its results stand.
  Scenario: SwiftMutator fails when it tests the timeout again
    Given SwiftMutator gives the interrupted run a time limit of 20 seconds
    And SwiftMutator gives its resume a time limit of 30.39 seconds
    And the tests of the mutant tested before the interruption pass after 25 seconds
    And SwiftMutator fails when it tests that mutant again
    When SwiftStats resumes the interrupted mutation run
    Then the mutant tested before the interruption "timed out"
    And the mutation run has the note "1 timeout came from a session with a shorter time limit than another's of its run, so it might not time out under the longer one; a full scan --mutation judges every mutant under one limit"

  Scenario: A limit in .swiftstats.yml is the only one
    Given the configuration:
      """yaml
      collectors:
        swiftmutator:
          options:
            timeout: 15
      """
    And SwiftMutator gives the interrupted run a time limit of 20 seconds
    And SwiftMutator gives its resume a time limit of 30.39 seconds
    And the tests of the mutant tested before the interruption pass after 18 seconds
    When SwiftStats resumes the interrupted mutation run
    Then the mutant tested before the interruption "timed out"
    And the mutation run has no note
