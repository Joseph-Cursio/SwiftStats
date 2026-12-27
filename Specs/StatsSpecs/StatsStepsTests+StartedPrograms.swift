/// Failing scenarios about the programs the tests start.
extension StatsStepsTests {
    /// Two functions, of which a program the tests start runs one.
    private static let starting = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              func one() -> Int { 1 }
              func two() -> Int { 2 }
              \"\"\"
            And the tests start a program that runs:
              \"\"\"
              _ = one()
              \"\"\"

        """

    /// The failing scenarios.
    static let failingForStartedPrograms: [FailingCase] = [
        FailingCase(
            "a function no started program ran, said to be run by one",
            starting + """
                When SwiftStats measures the coverage of tests that themselves run:
                  \"\"\"
                  _ = two()
                  \"\"\"
                Then the functions were run so:
                  | function               | lines  | in a started program |
                  | Kit::func one() -> Int | 0 of 1 | yes                  |
                  | Kit::func two() -> Int | 1 of 1 | yes                  |

            """,
            failsAt: "the functions were run so:",
            saying: "not known"
        ),
        FailingCase(
            "a second started program",
            starting + """
                And the tests start a program that runs:
                  \"\"\"
                  _ = two()
                  \"\"\"

            """,
            failsAt: "the tests start a program that runs:",
            saying: "this is the second time"
        ),
        FailingCase(
            "a started program that doesn't compile",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() -> Int { 1 }
                  \"\"\"
                And the tests start a program that runs:
                  \"\"\"
                  missing()
                  \"\"\"
                When SwiftStats measures the coverage of tests that themselves run:
                  \"\"\"
                  _ = one()
                  \"\"\"

            """,
            failsAt: "SwiftStats measures the coverage of tests that themselves run:",
            saying: "cannot find 'missing' in scope"
        )
    ]
}
