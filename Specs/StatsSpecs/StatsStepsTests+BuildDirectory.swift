/// Failing scenarios about what is left from scan to scan.
extension StatsStepsTests {
    /// A build directory holding a plugin of the package and one of a
    /// dependency, cleared.
    private static let cleared = """
            Given the package P with the targets:
              | name | type   |
              | Gen  | plugin |
            And the last scan's build directory holds:
              | file                 |
              | plugins/cache/Gen    |
              | plugins/cache/DepGen |
            When SwiftStats clears the build directory for the next build

        """

    /// The failing scenarios.
    static let failingForBuildDirectory: [FailingCase] = [
        FailingCase(
            "a file that was deleted",
            cleared + """
                Then the build directory holds:
                  | file                 |
                  | plugins/cache/DepGen |
                  | plugins/cache/Gen    |

            """,
            failsAt: "the build directory holds:",
            saying: "- | plugins/cache/Gen"
        ),
        FailingCase(
            "a file that is left, not listed",
            cleared + """
                Then the build directory holds:
                  | file |

            """,
            failsAt: "the build directory holds:",
            saying: "+ | plugins/cache/DepGen |"
        ),
        FailingCase(
            "a file outside the build directory",
            """
                Given the last scan's build directory holds:
                  | file        |
                  | ../elsewhere |

            """,
            failsAt: "the last scan's build directory holds:",
            saying: "isn't a path in the build directory"
        )
    ]
}
