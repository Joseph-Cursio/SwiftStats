/// Failing scenarios about the Sitrep-compatible counts.
extension StatsStepsTests {
    /// One file, counted.
    private static let counted = """
            Given the file Sources/Lib/File.swift of module Lib:
              \"\"\"
              import Foundation
              struct Till {}
              \"\"\"
            When SwiftStats counts as Sitrep does

        """

    /// The failing scenarios.
    static let failingForCounts: [FailingCase] = [
        FailingCase(
            "a wrong count of imports",
            counted + """
                Then the imports are:
                  | module     | count |
                  | Foundation | 2     |

            """,
            failsAt: "the imports are:",
            saying: "+ | Foundation | 1     |"
        ),
        FailingCase(
            "a table with no counts",
            counted + """
                Then the counts include:
                  | count | value |

            """,
            failsAt: "the counts include:",
            saying: "The table has no rows"
        ),
        FailingCase(
            "a wrong count",
            counted + """
                Then the counts include:
                  | count   | value |
                  | structs | 2     |

            """,
            failsAt: "the counts include:",
            saying: "+ | structs | 1     |"
        ),
        FailingCase(
            "a wrong longest type",
            counted + """
                Then the counts include:
                  | count       | value   |
                  | longestType | Till: 2 |

            """,
            failsAt: "the counts include:",
            saying: "+ | longestType | Till: 1 |"
        ),
        FailingCase(
            "a count there isn't",
            counted + """
                Then the counts include:
                  | count  | value |
                  | actors | 0     |

            """,
            failsAt: "the counts include:",
            saying: "There is no count \"actors\"."
        ),
        FailingCase(
            "an import left out",
            counted + """
                Then the imports are:
                  | module | count |

            """,
            failsAt: "the imports are:",
            saying: "+ | Foundation | 1     |"
        ),
        FailingCase(
            "counting with no file",
            """
                When SwiftStats counts as Sitrep does

            """,
            failsAt: "SwiftStats counts",
            saying: "No Swift file yet"
        )
    ]
}
