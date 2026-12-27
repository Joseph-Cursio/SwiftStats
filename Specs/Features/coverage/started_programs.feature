Feature: Code that only a started program ran
  The tests of a command-line tool often start the tool itself. A program built with coverage writes down what it ran,
  but not which test started it, nor whether it was built from today's code. So what it ran doesn't count as covered:
  a function's covered lines are those the tests ran themselves.

  The report says so beside each function such a program ran, because "0 lines covered" alone reads as if nothing ran
  it. It lists the functions that no test ran and a started program did. The same goes for a dynamic library the tests
  load.

  In every scenario the files are compiled for coverage by the Swift compiler Xcode has selected.

  Docs/PRD.md §7.8 gives the whole rule and its known gaps.

  Rule: A function a started program ran is noted, and its figures stay the tests' own

    Scenario: A command that the tests only run by starting the tool
      Given the file Sources/Tool/Tool.swift of module Tool:
        """swift
        func parse(_ text: String) -> Int? {
            Int(text)
        }

        func runCommand(_ text: String) -> Int {
            let number = parse(text) ?? 0
            return number * 2
        }

        func neverRun() {
        }
        """
      And the tests start a program that runs:
        """swift
        _ = runCommand("3")
        """
      When SwiftStats measures the coverage of tests that themselves run:
        """swift
        _ = parse("3")
        """
      Then the functions were run so:
        | function                                | lines  | in a started program |
        | Tool::func neverRun()                   | 0 of 2 | not known            |
        | Tool::func parse(_: String) -> Int?     | 3 of 3 | yes                  |
        | Tool::func runCommand(_: String) -> Int | 0 of 4 | yes                  |

    # The closure's lines count with the function it is written in. No test ran them, which the lines still say.
    Scenario: A function the tests ran only part of
      Given the file Sources/Tool/Tool.swift of module Tool:
        """swift
        struct Job {
            let work: () -> Int
        }

        func makeJob() -> Job {
            Job {
                1
            }
        }
        """
      And the tests start a program that runs:
        """swift
        _ = makeJob().work()
        """
      When SwiftStats measures the coverage of tests that themselves run:
        """swift
        _ = makeJob()
        """
      Then the functions were run so:
        | function                    | lines  | in a started program |
        | Tool::func makeJob() -> Job | 3 of 5 | yes                  |

  Rule: Nothing is noted when no program was started

    # "not known" rather than "no": a program that crashed or was killed writes nothing down.
    Scenario: Tests that start nothing
      Given the file Sources/Tool/Tool.swift of module Tool:
        """swift
        func runCommand() {
        }
        """
      When SwiftStats measures the coverage of tests that themselves run:
        """swift
        print("nothing of the tool")
        """
      Then the functions were run so:
        | function                | lines  | in a started program |
        | Tool::func runCommand() | 0 of 2 | not known            |
