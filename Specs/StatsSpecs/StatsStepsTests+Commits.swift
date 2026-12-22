/// Failing scenarios about commits.
extension StatsStepsTests {
    /// A fix, and a commit an exclusion stops, classified.
    private static let classified = """
            Given the commits:
              | subject       |
              | Fix the total |
              | Fix the lint  |
            When SwiftStats classifies the commits

        """

    /// The failing scenarios.
    static let failingForCommits: [FailingCase] = [
        FailingCase(
            "a table that says nothing about the commits",
            classified + """
                Then the commits are judged:
                  | subject       |
                  | Fix the total |
                  | Fix the lint  |

            """,
            failsAt: "the commits are judged:",
            saying: "no column that says anything about its rows"
        ),
        FailingCase(
            "commits given twice",
            classified + """
                Given the commits:
                  | subject    |
                  | Add a till |

            """,
            failsAt: "the commits:",
            saying: "this is the second time"
        ),
        FailingCase(
            "a commit wrongly called a fix",
            classified + """
                Then the commits are judged:
                  | subject       | fix |
                  | Fix the total | yes |
                  | Fix the lint  | yes |

            """,
            failsAt: "the commits are judged:",
            saying: "+ | Fix the lint  | no  |"
        ),
        FailingCase(
            "a wrong reason",
            classified + """
                Then the commits are judged:
                  | subject       | why not       |
                  | Fix the total |               |
                  | Fix the lint  | excluded-body |

            """,
            failsAt: "the commits are judged:",
            saying: "+ | Fix the lint  | excluded-subject |"
        ),
        FailingCase(
            "a commit left out",
            classified + """
                Then the commits are judged:
                  | subject       | fix |
                  | Fix the total | yes |

            """,
            failsAt: "the commits are judged:",
            saying: "the feature has 1 row, and the result has 2 rows"
        ),
        FailingCase(
            "a column the step doesn't know",
            classified + """
                Then the commits are judged:
                  | subject       | sweep |
                  | Fix the total | no    |
                  | Fix the lint  | no    |

            """,
            failsAt: "the commits are judged:",
            saying: "has a column \"sweep\". Its columns can be subject, fix, why not."
        ),
        FailingCase(
            "a column given twice",
            classified + """
                Then the commits are judged:
                  | subject       | fix | fix |
                  | Fix the total | yes | yes |
                  | Fix the lint  | no  | no  |

            """,
            failsAt: "the commits are judged:",
            saying: "has the column \"fix\" twice"
        ),
        FailingCase(
            "a table that doesn't name the commits first",
            classified + """
                Then the commits are judged:
                  | fix |
                  | yes |
                  | no  |

            """,
            failsAt: "the commits are judged:",
            saying: "The table's first column is \"subject\"."
        ),
        FailingCase(
            "a commit that changes no file",
            """
                Given the commits:
                  | subject       | files |
                  | Fix the total | 0     |

            """,
            failsAt: "the commits:",
            saying: "a number of at least 1"
        ),
        FailingCase(
            "classifying no commits",
            """
                When SwiftStats classifies the commits

            """,
            failsAt: "SwiftStats classifies",
            saying: "No commits yet"
        ),
        FailingCase(
            "classifying under a configuration that is refused",
            """
                Given the configuration:
                  \"\"\"
                  history:
                    bulk_files: 0
                  \"\"\"
                And the commits:
                  | subject       |
                  | Fix the total |
                When SwiftStats classifies the commits

            """,
            failsAt: "SwiftStats classifies",
            saying: "The configuration is refused"
        )
    ]
}
