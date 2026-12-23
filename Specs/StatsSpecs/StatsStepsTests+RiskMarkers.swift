/// Failing scenarios about risk markers.
extension StatsStepsTests {
    /// A force unwrap that no test ran, on a line that ran.
    private static let unwrapping = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              func first(_ list: [Int]?) -> Int { list == nil ? 0 : list![0] }
              \"\"\"

        """

    /// The failing scenarios.
    static let failingForRiskMarkers: [FailingCase] = [
        FailingCase(
            "a wrong verdict on a marker",
            unwrapping + """
                And SwiftProjectLint finds:
                  | rule        | place                    |
                  | forceUnwrap | Sources/Kit/Kit.swift:1  |
                When SwiftStats judges the risk markers once tests have run:
                  \"\"\"
                  _ = first(nil)
                  \"\"\"
                Then the risk markers are:
                  | place                   | verdict |
                  | Sources/Kit/Kit.swift:1 | tested  |

            """,
            failsAt: "the risk markers are:",
            saying: "untested"
        ),
        FailingCase(
            "a finding with no line",
            unwrapping + """
                And SwiftProjectLint finds:
                  | rule        | place                 |
                  | forceUnwrap | Sources/Kit/Kit.swift |

            """,
            failsAt: "SwiftProjectLint finds:",
            saying: "isn't a file and a line"
        ),
        FailingCase(
            "tests that don't compile",
            unwrapping + """
                When SwiftStats judges the risk markers once tests have run:
                  \"\"\"
                  missing()
                  \"\"\"

            """,
            failsAt: "SwiftStats judges the risk markers once tests have run:",
            saying: "cannot find 'missing' in scope"
        )
    ]
}
