/// Failing scenarios about functions to delete with their tests.
extension StatsStepsTests {
    /// The failing scenarios.
    static let failingForDeadButTested: [FailingCase] = [
        FailingCase(
            "an unused function the report lists",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() {}
                  \"\"\"
                When production code uses none of these functions, and tests kill a mutant in each:
                  | function        |
                  | Kit::func one() |
                Then the report judges the unused functions:
                  | function        | delete with its tests |
                  | Kit::func one() | no                    |

            """,
            failsAt: "the report judges the unused functions:",
            saying: "+ | Kit::func one() | yes "
        ),
        FailingCase(
            "an unused function that isn't there",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() {}
                  \"\"\"
                When production code uses none of these functions, and tests kill a mutant in each:
                  | function        |
                  | Kit::func two() |

            """,
            failsAt: "production code uses none of these functions",
            saying: "No function is named Kit::func two(). There are: Kit::func one()"
        )
    ]
}
