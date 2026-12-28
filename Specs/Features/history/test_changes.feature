Feature: Tests that don't keep up
  A production function that changes often while tests don't is listed under "Tests not keeping up": at least three
  changes in the last 90 days, and a test file changed in under a quarter of those commits. Docs/PRD.md §7.13 and §8
  give the whole rule.

  Rule: A change to any test file counts, whatever the file is named for

    Most of a package's tests can be named for a feature rather than for a file or a type.

    Scenario: The tests are named for a feature
      Given the commits, oldest first, that each change total():
        | subject         | also changes                         |
        | Add a total     | Tests/LibTests/InvoiceTests.swift    |
        | Count the first | Tests/LibTests/InvoiceTests.swift    |
        | Count the rest  | Tests/LibTests/RoundingTests.swift   |
        | Round the total | Tests/LibTests/RoundingTests.swift   |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report doesn't list total()

    Scenario: Only the first of five commits changes a test
      Given the commits, oldest first, that each change total():
        | subject         | also changes                    |
        | Add a total     | Tests/LibTests/TotalTests.swift |
        | Count the first |                                 |
        | Count the rest  |                                 |
        | Round the total |                                 |
        | Skip the last   |                                 |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report lists total(), with 5 changes, 1 of them with a test change

    Scenario: No test is named for the function's file or type
      Given the commits, oldest first, that each change total():
        | subject         | also changes                      |
        | Add a total     | Tests/LibTests/InvoiceTests.swift |
        | Count the first |                                   |
        | Count the rest  |                                   |
        | Round the total |                                   |
        | Skip the last   |                                   |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report lists total(), with 5 changes, 1 of them with a test change

    # A fixture isn't a test file: only the Swift files of test targets are.
    Scenario: The commits change a file the tests only read
      Given the commits, oldest first, that each change total():
        | subject         | also changes                      |
        | Add a total     | Tests/LibTests/InvoiceTests.swift |
        | Count the first | Tests/LibTests/first.json         |
        | Count the rest  | Tests/LibTests/rest.json          |
        | Round the total | Tests/LibTests/rounded.json       |
        | Skip the last   | Tests/LibTests/last.json          |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report lists total(), with 5 changes, 1 of them with a test change

  Rule: Without tests it can follow, the report leaves the list out

    Scenario: A function that changes often in a package with no tests
      Given the commits, oldest first, that each change total():
        | subject         |
        | Add a total     |
        | Count the first |
        | Count the rest  |
        | Round the total |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report leaves the list out, since "the scan found no tests in the package"

    Scenario: The only tests aren't committed yet
      Given the commits, oldest first, that each change total():
        | subject         |
        | Add a total     |
        | Count the first |
        | Count the rest  |
        | Round the total |
      And the file Tests/LibTests/TotalTests.swift, with a test, isn't committed
      When SwiftStats looks for functions whose tests don't keep up
      Then the report leaves the list out, since "none of the package's tests has a history, as when they aren't committed yet or are in a submodule"
