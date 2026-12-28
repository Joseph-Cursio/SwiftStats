/// Failing scenarios about local packages a scan leaves out.
extension StatsStepsTests {
    /// The scan of a package with a local package in its folder.
    private static let scannedApp = """
            Given the packages:
              | folder             | depends on     | lines |
              | App                | Packages/Rules | 40    |
              | App/Packages/Rules |                | 900   |
            When SwiftStats scans the package App

        """

    /// The failing scenarios.
    static let failingForLeftOut: [FailingCase] = [
        FailingCase(
            "a wrong size",
            scannedApp + """
                Then the report says these packages weren't scanned:
                  | folder         | files | lines |
                  | Packages/Rules | 1     | 90    |

            """,
            failsAt: "the report says these packages",
            saying: "900"
        ),
        FailingCase(
            "a wrong note",
            scannedApp + """
                Then the scan says "Not scanned: nothing."

            """,
            failsAt: "the scan says",
            saying: "1 local package in this folder"
        ),
        FailingCase(
            "a package wrongly said not to be named",
            scannedApp + """
                Then the report doesn't say that a package wasn't scanned

            """,
            failsAt: "the report doesn't say",
            saying: "Not scanned"
        ),
        FailingCase(
            "a package without its number of lines",
            """
                Given the packages:
                  | folder | lines |
                  | App    | many  |

            """,
            failsAt: "the packages",
            saying: "a number"
        )
    ]
}
