/// Failing scenarios about the tests that failed while coverage was measured.
extension StatsStepsTests {
    /// A test target of which one XCTest test failed and another passed.
    private static let oneFailed = """
            Given the package's test targets:
              | target   |
              | KitTests |
            And XCTest printed:
              \"\"\"
              Test Case '-[KitTests.A testBad]' started.
              Test Case '-[KitTests.A testBad]' failed (0.001 seconds).
              Test Case '-[KitTests.A testGood]' started.
              Test Case '-[KitTests.A testGood]' passed (0.001 seconds).
              \"\"\"

        """

    /// The failing scenarios.
    static let failingForFailedTests: [FailingCase] = [
        FailingCase(
            "a test that passed, said to have failed",
            oneFailed + """
                When swift test exits with status 1
                Then the report says of the coverage run:
                  \"\"\"
                  tests failing (swift test exited 1), among them `KitTests.A/testBad`, `KitTests.A/testGood`;
                  coverage merged from the test processes' profiles
                  \"\"\"

            """,
            failsAt: "the report says of the coverage run:",
            saying: "among them `KitTests.A/testBad`; coverage merged"
        ),
        FailingCase(
            "XCTest's output given twice",
            oneFailed + """
                And XCTest printed:
                  \"\"\"
                  Test Case '-[KitTests.A testBad]' started.
                  \"\"\"

            """,
            failsAt: "XCTest printed:",
            saying: "this is the second time"
        ),
        FailingCase(
            "a run of no test targets",
            """
                When swift test exits with status 1

            """,
            failsAt: "swift test exits with status 1",
            saying: "names no test targets"
        )
    ]
}
