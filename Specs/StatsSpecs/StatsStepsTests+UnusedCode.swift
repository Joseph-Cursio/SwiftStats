/// Failing scenarios about unused code.
extension StatsStepsTests {
    /// The failing scenarios.
    static let failingForUnusedCode: [FailingCase] = [
        FailingCase(
            "a module whose public code doesn't count as used",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  public func one() {}
                  \"\"\"
                When SwiftStats decides whose public code counts as used
                Then the public code of these modules counts as used:
                  | module |
                  | Kit    |
                  | Other  |

            """,
            failsAt: "the public code of these modules counts as used:",
            saying: "- | Other"
        ),
        FailingCase(
            "a warning the report doesn't give",
            """
                When outskirts finds 11 of the package's 20 functions unused
                Then the report warns "nothing"

            """,
            failsAt: "the report warns",
            saying: "11 of 20 production functions read as unused"
        ),
        FailingCase(
            "no warning when there is one",
            """
                When outskirts finds 11 of the package's 20 functions unused
                Then the report doesn't doubt it

            """,
            failsAt: "the report doesn't doubt it",
            saying: "It warns: 11 of 20"
        )
    ]
}
