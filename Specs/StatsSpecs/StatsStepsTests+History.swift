/// Failing scenarios about a repository's history.
extension StatsStepsTests {
    /// A history of two commits, one of them a fix.
    private static let twoCommits = """
            Given the commits, oldest first, that each change total():
              | subject       |
              | Add the total |
              | Fix the total |
            When SwiftStats reads the history

        """

    /// The failing scenarios.
    static let failingForHistory: [FailingCase] = [
        FailingCase(
            "a change too many",
            twoCommits + """
                Then total() has 3 changes

            """,
            failsAt: "total() has",
            saying: "2"
        ),
        FailingCase(
            "a commit wrongly listed as a fix",
            twoCommits + """
                Then the fixes in the history are:
                  | subject       |
                  | Add the total |
                  | Fix the total |

            """,
            failsAt: "the fixes in the history",
            saying: "the feature has 2 rows, and the result has 1 row"
        ),
        FailingCase(
            "a wrong way of merging",
            twoCommits + """
                Then the repository merges by squash

            """,
            failsAt: "the repository merges",
            saying: "linear"
        ),
        FailingCase(
            "a history that wasn't read",
            """
                Then total() has 0 changes

            """,
            failsAt: "total() has",
            saying: "the When step this needs comes before it"
        ),
        FailingCase(
            "a setting of no repository",
            """
                Given the git setting log.date is iso

            """,
            failsAt: "the git setting",
            saying: "No repository yet"
        ),
        FailingCase(
            "a repository made twice",
            twoCommits + """
                Given the commits, oldest first, that each change total():
                  | subject    |
                  | Add a till |

            """,
            failsAt: "the commits, oldest first",
            saying: "this is the second time"
        )
    ]
}
