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

    /// Five commits, the last of which adds the only test.
    private static let fiveCommits = """
            Given the commits, oldest first, that each change total():
              | subject      | also changes                      |
              | Start        |                                   |
              | Count        |                                   |
              | Round        |                                   |
              | Skip         |                                   |
              | Add the test | Tests/LibTests/InvoiceTests.swift |
            When SwiftStats looks for functions whose tests don't keep up

        """

    /// A package that depends on the folder around it.
    private static let exampleOfKit = """
            Given the package Kit/Example depends on .., in the repository Kit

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
            "a fix too many",
            twoCommits + """
                Then total() has 2 fixes, 0 of them repeated

            """,
            failsAt: "total() has 2 fixes",
            saying: "The number of fixes, then of repeated ones"
        ),
        FailingCase(
            "a line the function doesn't have",
            """
                Given the commits, oldest first, that each change total():
                  | subject       | line |
                  | Add the total | 4    |

            """,
            failsAt: "the commits, oldest first",
            saying: "a number from 1 to 3"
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
            "a function wrongly said not to be listed",
            fiveCommits + """
                Then the report doesn't list total()

            """,
            failsAt: "the report doesn't list total()",
            saying: "The report lists Lib::func total() -> Int."
        ),
        FailingCase(
            "a test change too many",
            fiveCommits + """
                Then the report lists total(), with 5 changes, 2 of them with a test change

            """,
            failsAt: "the report lists total()",
            saying: "The number of changes, then of those with a test change"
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
            "a warning of a diff that has none",
            twoCommits + """
                When SwiftStats diffs the first commit with the last
                Then the diff's only warning is "something is wrong"

            """,
            failsAt: "the diff's only warning",
            saying: "The warnings"
        ),
        FailingCase(
            "a backfill of a commit too many",
            twoCommits + """
                When SwiftStats backfills every commit
                Then the backfill scans 3 commits, and says ""

            """,
            failsAt: "the backfill scans",
            saying: "2"
        ),
        FailingCase(
            "a backfill said to say something",
            twoCommits + """
                When SwiftStats backfills every commit
                Then the backfill scans 2 commits, and says "something is wrong"

            """,
            failsAt: "the backfill scans",
            saying: "How many it scans, then what it says"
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
        ),
        FailingCase(
            "a package made twice",
            exampleOfKit + exampleOfKit,
            failsAt: "the package Kit/Example depends",
            saying: "this is the second time"
        ),
        FailingCase(
            "a function the diff doesn't add",
            exampleOfKit + """
                When SwiftStats diffs the first commit with the last
                Then the only function the diff adds is one()

            """,
            failsAt: "the only function the diff adds",
            saying: "later()"
        ),
        FailingCase(
            "a package it doesn't depend on",
            exampleOfKit + """
                When SwiftStats backfills every commit
                Then both scans say the package depends on example

            """,
            failsAt: "both scans say",
            saying: "kit"
        )
    ]
}
