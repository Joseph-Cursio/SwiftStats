/// Failing scenarios about what a killed scan leaves running.
extension StatsStepsTests {
    /// The failing scenarios.
    static let failingForKilledScan: [FailingCase] = [
        FailingCase(
            "a process left running that is called another scan",
            """
                Given a scan --index that was killed while its build ran
                When SwiftStats scans the package again with --index
                Then that step fails, since "another scan --index is running in this package"

            """,
            failsAt: "that step fails",
            saying: "a process an earlier scan --index started is still running; stop it with `kill -INT N`"
        ),
        FailingCase(
            "a build beside the one left running",
            """
                Given a scan --coverage that was killed while its build ran
                When SwiftStats scans the package again with --coverage
                Then that step runs a build of its own

            """,
            failsAt: "that step runs",
            saying: "a process an earlier scan --coverage started is still running; stop it with `kill -INT N`"
        ),
        FailingCase(
            "a step held up by a build that has ended",
            """
                Given a scan --index that was killed while its build ran
                And that build has ended since
                When SwiftStats scans the package again with --index
                Then that step fails, since "another scan --index is running in this package"

            """,
            failsAt: "that step fails",
            saying: "The step ran a build."
        ),
        FailingCase(
            "a build beside a compile job that goes on",
            """
                Given a scan --index that Ctrl-C stopped while its build ran
                And a compile job of that build is still running
                When SwiftStats scans the package again with --index
                Then that step runs a build of its own, once the compile job has ended

            """,
            failsAt: "that step runs",
            saying: "a process an earlier scan --index started is still running; stop it with `kill -INT N`"
        ),
        FailingCase(
            "a build beside tests that go on",
            """
                Given a scan --coverage that was killed while its tests ran
                And its swift test was killed too, which left a test process running
                When SwiftStats scans the package again with --coverage
                Then that step runs a build of its own

            """,
            failsAt: "that step runs",
            saying: "a process an earlier scan --coverage started is still running; stop it with `kill -INT N`"
        ),
        FailingCase(
            "a build beside a killed SwiftMutator's tests",
            """
                Given a scan --mutation that was killed while its tests ran
                And its SwiftMutator was killed too, which left a test process running
                When SwiftStats scans the package again with --mutation
                Then that step runs a build of its own

            """,
            failsAt: "that step runs",
            saying: "a process an earlier scan --mutation started is still running; stop it with `kill -INT N`"
        ),
        FailingCase(
            "a second scan that never ran",
            """
                Then that step runs a build of its own

            """,
            failsAt: "that step runs",
            saying: "the When step this needs comes before it"
        )
    ]
}
