Feature: Tests that don't keep up
  A production function that changes often while its tests don't is listed under "Tests not keeping up".

  Rule: Without tests, the report leaves the list out rather than showing an empty one

    Scenario: A function that changes often in a package with no tests
      Given the commits, oldest first, that each change total():
        | subject         |
        | Add a total     |
        | Count the first |
        | Count the rest  |
        | Round the total |
      When SwiftStats looks for functions whose tests don't keep up
      Then the report leaves the list out, since "the scan found no tests in the package"
