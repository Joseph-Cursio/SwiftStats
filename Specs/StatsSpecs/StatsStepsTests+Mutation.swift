/// Failing scenarios about mutation runs.
extension StatsStepsTests {
    /// A file of one comparison.
    private static let oneFile = """
            Given the file Sources/Lib/Two.swift of module Lib:
              \"""swift
              func one() -> Bool { 1 < 2 }
              \"""

        """
    /// A commit after it.
    private static let edit = """
            And the later commit "Edit" replaces "1 < 2" with "1 < 3" in the file Sources/Lib/Two.swift

        """
    /// The limits of both runs, the last commit's mutant passing under the
    /// first one's only.
    private static let limits = """
            And SwiftMutator gives the first commit's mutant a time limit of 28.69 seconds
            And SwiftMutator gives the last commit's mutant a time limit of 20 seconds
            And the tests of the last commit's mutant pass after 25 seconds

        """

    /// The failing scenarios.
    static let failingForMutation: [FailingCase] = [
        FailingCase(
            "another end than the mutant's",
            oneFile + edit + limits + """
                When SwiftStats runs the mutations of what changed since the first commit
                Then the last commit's mutant "timed out"

            """,
            failsAt: "the last commit's mutant",
            saying: "The mutant survived."
        ),
        FailingCase(
            "a mutant that wasn't tested",
            oneFile + edit + limits + """
                Then the last commit's mutant "survived"

            """,
            failsAt: "the last commit's mutant",
            saying: "the When step this needs comes before it"
        ),
        FailingCase(
            "mutations with no commit since",
            oneFile + limits + """
                When SwiftStats runs the mutations of what changed since the first commit

            """,
            failsAt: "SwiftStats runs the mutations",
            saying: "There is no later commit"
        )
    ]
}
