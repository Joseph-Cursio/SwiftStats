/// Failing scenarios about changes to the working tree.
extension StatsStepsTests {
    /// A file of one function.
    private static let oneFunction = """
            Given the file Sources/Lib/One.swift of module Lib:
              \"""swift
              func one() -> Int { 1 }
              \"""

        """

    /// The failing scenarios.
    static let failingForWorkingTree: [FailingCase] = [
        FailingCase(
            "a changed tree whose scan is shown",
            oneFunction + """
                When SwiftStats scans the package, and the file notes.txt is written after that
                Then the report shows that scan

            """,
            failsAt: "the report shows",
            saying: "The report asks for a new scan."
        ),
        FailingCase(
            "an unchanged tree that needs a new scan",
            oneFunction + """
                When SwiftStats scans the package, and the file .build/.lock is written after that
                Then the report asks for a new scan

            """,
            failsAt: "the report asks",
            saying: "The report shows the scan."
        ),
        FailingCase(
            "a changed source in .build whose scan is shown",
            """
                Given the file .build/gen/Made.swift of module gen:
                  \"""swift
                  func made() -> Int { 1 }
                  \"""
                When SwiftStats scans the package, and the file .build/gen/Made.swift is written after that
                Then the report shows that scan

            """,
            failsAt: "the report shows",
            saying: "The report asks for a new scan."
        ),
        FailingCase(
            "a changed submodule whose scan is shown",
            oneFunction + """
                Given the submodule Vendor/Core holds the file Core.swift:
                  \"""swift
                  func core() -> Int { 1 }
                  \"""
                When SwiftStats scans the package, and the file Vendor/Core/New.swift is written after that
                Then the report shows that scan

            """,
            failsAt: "the report shows",
            saying: "The report asks for a new scan."
        ),
        FailingCase(
            "the report of no scan",
            oneFunction + """
                Then the report shows that scan

            """,
            failsAt: "the report shows",
            saying: "the When step this needs comes before it"
        )
    ]
}
