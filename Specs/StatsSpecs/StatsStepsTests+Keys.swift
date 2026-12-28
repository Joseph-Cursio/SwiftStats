/// Failing scenarios about function keys.
extension StatsStepsTests {
    /// Two functions, collected.
    private static let collected = """
            Given the file Sources/Lib/File.swift of module Lib:
              \"\"\"
              func first() {}
              func second() {}
              \"\"\"
            When SwiftStats collects the functions

        """

    /// The failing scenarios.
    static let failingForKeys: [FailingCase] = [
        FailingCase(
            "a wrong key",
            """
                Given the file Sources/Lib/File.swift of module Lib:
                  \"\"\"
                  func first() {}
                  \"\"\"
                When SwiftStats collects the functions
                Then the key is "Lib::func last()"

            """,
            failsAt: "the key is",
            saying: "+ | Lib::func first() |"
        ),
        FailingCase(
            "a key left out",
            collected + """
                Then the keys are:
                  | Lib::func first() |

            """,
            failsAt: "the keys are:",
            saying: "+ | Lib::func second() |"
        ),
        FailingCase(
            "keys in the wrong order",
            collected + """
                Then the keys are:
                  | Lib::func second() |
                  | Lib::func first()  |

            """,
            failsAt: "the keys are:",
            saying: "the rows differ"
        ),
        FailingCase(
            "one key where there are two",
            collected + """
                Then the key is "Lib::func first()"

            """,
            failsAt: "the key is",
            saying: "the feature has 1 row, and the result has 2 rows"
        ),
        FailingCase(
            "no keys where there are two",
            collected + """
                Then there are no keys

            """,
            failsAt: "there are no keys",
            saying: "+ | Lib::func first()  |"
        ),
        FailingCase(
            "a wrong access level",
            collected + """
                Then the access levels are:
                  | function | access   |
                  | first    | internal |
                  | second   | public   |

            """,
            failsAt: "the access levels are:",
            saying: "+ | second   | internal |"
        ),
        FailingCase(
            "a name the report doesn't show",
            """
                Given the file Sources/Lib/File.swift of module Lib:
                  \"\"\"
                  func first(_ count: Int) {}
                  \"\"\"
                When SwiftStats collects the functions
                Then the report names the function "func first(_:) …"

            """,
            failsAt: "the report names the function",
            saying: "func first(_: Int)"
        ),
        FailingCase(
            "keys asked for before anything was collected",
            """
                Then there are no keys

            """,
            failsAt: "there are no keys",
            saying: "the When step this needs comes before it"
        ),
        FailingCase(
            "collecting with no file",
            """
                When SwiftStats collects the functions

            """,
            failsAt: "SwiftStats collects",
            saying: "No Swift file yet"
        ),
        FailingCase(
            "Swift that doesn't parse",
            """
                Given the file Sources/Lib/File.swift of module Lib:
                  \"\"\"
                  func first( -> Int { 1 }
                  \"\"\"

            """,
            failsAt: "the file",
            saying: "Sources/Lib/File.swift doesn't parse"
        ),
        FailingCase(
            "a file written twice",
            collected + """
                Given the file Sources/Lib/File.swift of module Lib:
                  \"\"\"
                  func third() {}
                  \"\"\"

            """,
            failsAt: "the file",
            saying: "Sources/Lib/File.swift is written twice"
        )
    ]
}
