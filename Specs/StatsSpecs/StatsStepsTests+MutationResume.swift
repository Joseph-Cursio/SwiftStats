/// Failing scenarios about resumed mutation runs.
extension StatsStepsTests {
    /// A file of two comparisons.
    private static let twoMutants = """
            Given the file Sources/Lib/Two.swift of module Lib:
              \"""swift
              func one() -> Bool { 1 < 2 }
              func two() -> Bool { 2 < 3 }
              \"""

        """
    /// The limits of the run and its resume, the first mutant passing under
    /// the resume's only.
    private static let bothLimits = """
            And SwiftMutator gives the interrupted run a time limit of 20 seconds
            And SwiftMutator gives its resume a time limit of 30 seconds
            And the tests of the mutant tested before the interruption pass after 25 seconds

        """
    /// The resume.
    private static let resumes = """
            When SwiftStats resumes the interrupted mutation run

        """

    /// The failing scenarios.
    static let failingForMutationResume: [FailingCase] = [
        FailingCase(
            "another end than the mutant's before the interruption",
            twoMutants + bothLimits + resumes + """
                Then the mutant tested before the interruption "timed out"

            """,
            failsAt: "the mutant tested before the interruption",
            saying: "The mutant survived."
        ),
        FailingCase(
            "a note on a run that has none",
            twoMutants + bothLimits + resumes + """
                Then the mutation run has the note "1 timeout"

            """,
            failsAt: "the mutation run has the note",
            saying: "The note is missing."
        ),
        FailingCase(
            "no note on a run that has one",
            twoMutants + bothLimits + """
                And SwiftMutator fails when it tests that mutant again

            """ + resumes + """
                Then the mutation run has no note

            """,
            failsAt: "the mutation run has no note",
            saying: "The note is \"1 timeout came from a session"
        ),
        FailingCase(
            "a resume with no time limits",
            twoMutants + resumes,
            failsAt: "SwiftStats resumes the interrupted",
            saying: "must say both runs' time limits"
        )
    ]
}
