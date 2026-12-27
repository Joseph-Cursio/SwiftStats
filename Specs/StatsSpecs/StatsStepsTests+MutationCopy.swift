/// Failing scenarios about the copy a mutation run tests.
extension StatsStepsTests {
    /// A package with a submodule.
    private static let withSubmodule = """
            Given the file Sources/App/App.swift of module App:
              \"""swift
              func isLow(_ value: Int) -> Bool { value < 2 }
              \"""
            And the submodule Vendor/Core holds the file Core.swift:
              \"""
              let limit = 1
              \"""

        """
    /// The run.
    private static let runs = """
            When SwiftStats runs the mutations of the package

        """

    /// The failing scenarios.
    static let failingForMutationCopy: [FailingCase] = [
        FailingCase(
            "a file SwiftMutator is given with other text",
            withSubmodule + runs + """
                Then SwiftMutator is given the file Vendor/Core/Core.swift:
                  \"""
                  let limit = 2
                  \"""

            """,
            failsAt: "SwiftMutator is given the file",
            saying: "let limit = 1"
        ),
        FailingCase(
            "a file SwiftMutator isn't given",
            withSubmodule + runs + """
                Then SwiftMutator is given the file Vendor/Core/Other.swift:
                  \"""
                  let limit = 1
                  \"""

            """,
            failsAt: "SwiftMutator is given the file",
            saying: "It isn't given Vendor/Core/Other.swift."
        ),
        FailingCase(
            "a failure of a run that ran",
            withSubmodule + runs + """
                Then the mutation run fails, since "no reason"

            """,
            failsAt: "the mutation run fails",
            saying: "The mutation run didn't fail."
        ),
        FailingCase(
            "another reason than the failure's",
            withSubmodule + """
                And the tests build only with the file Keys.txt, which git ignores

            """ + runs + """
                Then the mutation run fails, since "no reason"

            """,
            failsAt: "the mutation run fails",
            saying: "git ignores them: `Keys.txt`"
        ),
        FailingCase(
            "a file SwiftMutator is given after all",
            withSubmodule + runs + """
                Then SwiftMutator isn't given the file Vendor/Core/Core.swift

            """,
            failsAt: "SwiftMutator isn't given the file",
            saying: "It is given Vendor/Core/Core.swift."
        ),
        FailingCase(
            "a file that isn't locked",
            withSubmodule + runs + """
                Then the copy is removed, and the file Vendor/Core/Core.swift is still locked

            """,
            failsAt: "the copy is removed",
            saying: "Vendor/Core/Core.swift isn't locked."
        ),
        FailingCase(
            "a scan that kept the mutation results",
            withSubmodule + """
                When SwiftStats scans the package again after its mutation run
                Then that scan can't keep the mutation results, since "the uncommitted changes differ"

            """,
            failsAt: "that scan can't keep the mutation results",
            saying: "The scan kept them."
        ),
        FailingCase(
            "another note than the mutation run's",
            withSubmodule + """
                And a later commit of the submodule Vendor/Core makes its file Core.swift:
                  \"""
                  let limit = 2
                  \"""
                When SwiftStats runs the mutations of what changed with the submodule's later commit
                Then the mutation run's note ends with "nothing changed"

            """,
            failsAt: "the mutation run's note ends with",
            saying: "1 submodule changed since"
        )
    ]
}
