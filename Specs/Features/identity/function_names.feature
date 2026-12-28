Feature: Function names in the Markdown reports
  A function's key holds its whole signature, so one with many parameters can be hundreds of characters long. The
  Markdown reports leave out the module, and shorten a name longer than 120 characters: its parameter types, effects and
  result go, and the labels stay. That is done only beside the line the function starts on, which tells it from another
  function with the same labels. The JSON always has the whole key.

  Docs/PRD.md §10 gives the whole rule.

  Rule: A function with a very long signature is shown by its labels

    Scenario: An initialiser with many parameters
      Given the file Sources/Lib/Outcome.swift of module Lib:
        """swift
        struct Outcome {
            init(
                mutations: [String],
                coverage: Double,
                coverageSkipped: Bool,
                duration: Double,
                operators: [String],
                projectPath: String,
                reporter: String
            ) {}
        }
        """
      When SwiftStats collects the functions
      Then the report names the function "Outcome::init(mutations:coverage:coverageSkipped:+4 more) …"

    Scenario: A short signature is shown whole
      Given the file Sources/Lib/Outcome.swift of module Lib:
        """swift
        struct Outcome {
            func rate(of names: [String], isRounded: Bool) throws -> Double { 1 }
        }
        """
      When SwiftStats collects the functions
      Then the report names the function "Outcome::func rate(of: [String], isRounded: Bool) throws -> Double"
