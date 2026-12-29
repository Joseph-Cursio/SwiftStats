/// Failing scenarios about the package `swiftstats` is run on: what the steps
/// that make it refuse, so that a commit is never one the scenario didn't
/// mean, and nothing is written outside the scenario's folder.
extension StatsStepsTests {
    /// A package with one function, whose braces are on lines of their own.
    static let totalFile = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"""swift
              func total() {
                  print("one")
              }
              \"""

        """

    /// The failing scenarios.
    static let failingForPackageStory: [FailingCase] = failingCommits + failingFiles + failingPaths

    /// Those about commits.
    private static let failingCommits: [FailingCase] = [
        FailingCase(
            "a first commit that changes a function",
            totalFile + """
                Given the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total | total          |

            """,
            failsAt: "the package's commits",
            saying: "The first commit adds the files as they are"
        ),
        FailingCase(
            "a later commit that changes nothing",
            totalFile + """
                Given the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total |                |
                  | 1   | Print more  |                |

            """,
            failsAt: "the package's commits",
            saying: "\"Print more\" changes no function"
        ),
        FailingCase(
            "a function the package doesn't have",
            totalFile + """
                Given the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total |                |
                  | 1   | Print more  | sum            |

            """,
            failsAt: "the package's commits",
            saying: "0 functions sum() to change"
        ),
        FailingCase(
            "a line that no commit added",
            totalFile + """
                Given the package's commits:
                  | day | subject     | takes that line out of |
                  | 0   | Add a total |                        |
                  | 1   | Print less  | total                  |

            """,
            failsAt: "the package's commits",
            saying: "No commit added a line to total()"
        ),
        FailingCase(
            "a commit before the last one",
            totalFile + """
                Given the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total |                |
                  | 2   | Print more  | total          |
                  | 1   | Print again | total          |

            """,
            failsAt: "the package's commits",
            saying: "Day 1 is before day 2"
        ),
        FailingCase(
            "days that don't start at 0",
            totalFile + """
                Given the files are committed on day 3 as "Add a total"

            """,
            failsAt: "the files are committed",
            saying: "The first commit is on day 0"
        ),
        FailingCase(
            "a branch before the first commit",
            totalFile + """
                Given the branch rounding is checked out

            """,
            failsAt: "the branch rounding",
            saying: "Nothing is committed yet"
        ),
        FailingCase(
            "a branch that would take uncommitted files along",
            totalFile + """
                Given the files are committed on day 0 as "Add a total"
                And the file Sources/Kit/Kit.swift is changed to:
                  \"""swift
                  func sum() {}
                  \"""
                And the branch rounding is checked out

            """,
            failsAt: "the branch rounding",
            saying: "aren't committed yet"
        )
    ]

    /// Those about files.
    private static let failingFiles: [FailingCase] = [
        FailingCase(
            "a change to a file the package doesn't have",
            totalFile + """
                Given the file Sources/Kit/Other.swift is changed to:
                  \"""swift
                  func other() {}
                  \"""

            """,
            failsAt: "the file Sources/Kit/Other.swift",
            saying: "has no Sources/Kit/Other.swift"
        ),
        FailingCase(
            "a change to code that doesn't parse",
            totalFile + """
                Given the file Sources/Kit/Kit.swift is changed to:
                  \"""swift
                  func total( {
                  \"""

            """,
            failsAt: "the file Sources/Kit/Kit.swift is changed",
            saying: "doesn't parse"
        ),
        FailingCase(
            "a change to the manifest",
            totalFile + """
                Given the file Package.swift is changed to:
                  \"""swift
                  import PackageDescription
                  \"""

            """,
            failsAt: "the file Package.swift",
            saying: "a scenario can't change it"
        ),
        FailingCase(
            "SwiftLint of a version that isn't one",
            """
                Given SwiftLint latest is on the PATH

            """,
            failsAt: "SwiftLint latest",
            saying: "isn't a version"
        )
    ]

    /// Those that would leave the scenario's folder.
    private static let failingPaths: [FailingCase] = [
        FailingCase(
            "a file outside the package",
            """
                Given the file Sources/Kit/../../../Kit.swift of module Kit:
                  \"""swift
                  func total() {}
                  \"""
                And the files are committed on day 0 as "Add a total"

            """,
            failsAt: "the files are committed",
            saying: "isn't a path inside the package's folder"
        ),
        FailingCase(
            "a change to a file outside the package",
            totalFile + """
                Given the file ../tools/swiftlint is changed to:
                  \"""
                  #!/bin/sh
                  \"""

            """,
            failsAt: "the file ../tools/swiftlint",
            saying: "isn't a path inside the package's folder"
        ),
        FailingCase(
            "a change to git's own files",
            totalFile + """
                Given the file .git/config is changed to:
                  \"""
                  [core]
                  \"""

            """,
            failsAt: "the file .git/config",
            saying: "isn't a path inside the package's folder"
        ),
        FailingCase(
            "a stand-in outside the package",
            """
                Given SwiftLint 1.0.0 is at /usr/local/bin/swiftlint in the package

            """,
            failsAt: "SwiftLint 1.0.0 is at",
            saying: "isn't a path inside the package's folder"
        ),
        FailingCase(
            "a store outside the package",
            totalFile + """
                Given the configuration:
                  \"""yaml
                  store: ../snapshots
                  \"""
                When "swiftstats scan" is run in a terminal

            """,
            failsAt: "\"swiftstats scan\" is run",
            saying: "\"../snapshots\" isn't a path inside the package's folder"
        ),
        FailingCase(
            "a tool of the user's own",
            totalFile + """
                Given the configuration:
                  \"""yaml
                  collectors:
                    swiftlint:
                      path: /opt/homebrew/bin/swiftlint
                  \"""
                When "swiftstats scan" is run in a terminal

            """,
            failsAt: "\"swiftstats scan\" is run",
            saying: "\"/opt/homebrew/bin/swiftlint\" isn't a path inside the package's folder"
        )
    ]
}
