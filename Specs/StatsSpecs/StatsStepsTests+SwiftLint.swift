/// Failing scenarios about SwiftLint's findings.
extension StatsStepsTests {
    /// A file with one force cast.
    private static let castingFile = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"""swift
              func kit(_ value: Any) -> Int { value as! Int }
              \"""

        """

    /// The failing scenarios.
    static let failingForSwiftLint: [FailingCase] = [
        FailingCase(
            "a finding too many",
            castingFile + """
                Given SwiftLint's configuration:
                  \"""yaml
                  included:
                    - Sources
                  \"""
                When SwiftStats runs SwiftLint
                Then SwiftLint's findings are:
                  | place                   | rule       |
                  | Sources/Kit/Kit.swift:1 | force_cast |
                  | Sources/Kit/Kit.swift:1 | force_cast |

            """,
            failsAt: "SwiftLint's findings are",
            saying: "Sources/Kit/Kit.swift:1"
        ),
        FailingCase(
            "SwiftLint without a configuration",
            castingFile + """
                When SwiftStats runs SwiftLint

            """,
            failsAt: "SwiftStats runs SwiftLint",
            saying: "No configuration yet"
        )
    ]
}
