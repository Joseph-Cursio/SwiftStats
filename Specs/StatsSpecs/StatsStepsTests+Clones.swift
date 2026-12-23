/// Failing scenarios about divergent clones.
extension StatsStepsTests {
    /// Two copies of a statement, and a commit that edits the first.
    private static let edited = """
            Given the file Sources/Lib/Two.swift of module Lib:
              \"""swift
              func one() { log(1) }
              func two() { log(1) }
              \"""
            And SwiftCloneDetector finds a renamed clone at:
              | file                  | lines |
              | Sources/Lib/Two.swift | 1-1   |
              | Sources/Lib/Two.swift | 2-2   |
            And the later commit "Edit" replaces "one() { log(1" with "one() { log(2" in the file Sources/Lib/Two.swift

        """

    /// The failing scenarios.
    static let failingForClones: [FailingCase] = [
        FailingCase(
            "a divergent clone, said not to be there",
            edited + """
                When SwiftStats compares the clones with the first commit's
                Then there are no divergent clones

            """,
            failsAt: "there are no divergent clones",
            saying: "func one() changed alone"
        ),
        FailingCase(
            "the copies the wrong way round",
            edited + """
                When SwiftStats compares the clones with the first commit's
                Then the divergent clones are:
                  | changed    | unchanged  |
                  | func two() | func one() |

            """,
            failsAt: "the divergent clones are:",
            saying: "+ | func one() | func two() |"
        ),
        FailingCase(
            "a comparison that wasn't made",
            edited + """
                Then there are no divergent clones

            """,
            failsAt: "there are no divergent clones",
            saying: "the When step this needs comes before it"
        ),
        FailingCase(
            "copies in no function",
            """
                Given the file Sources/Lib/Two.swift of module Lib:
                  \"""swift
                  let one = 1
                  let two = 1
                  \"""
                And SwiftCloneDetector finds a renamed clone at:
                  | file                  | lines |
                  | Sources/Lib/Two.swift | 1-1   |
                  | Sources/Lib/Two.swift | 2-2   |
                And the later commit "Edit one" replaces "one = 1" with "one = 2" in the file Sources/Lib/Two.swift
                When SwiftStats compares the clones with the first commit's

            """,
            failsAt: "SwiftStats compares the clones",
            saying: "no two copies in functions"
        ),
        FailingCase(
            "a kind of clone there isn't",
            """
                Given SwiftCloneDetector finds a distant clone at:
                  | file                  | lines |
                  | Sources/Lib/Two.swift | 1-1   |

            """,
            failsAt: "SwiftCloneDetector finds a distant clone",
            saying: "The kinds are near-miss, renamed, sequence"
        ),
        FailingCase(
            "lines that aren't lines",
            """
                Given SwiftCloneDetector finds a renamed clone at:
                  | file                  | lines |
                  | Sources/Lib/Two.swift | 5-3   |

            """,
            failsAt: "SwiftCloneDetector finds a renamed clone",
            saying: "isn't a first and a last line"
        ),
        FailingCase(
            "a text the file doesn't hold",
            """
                Given the file Sources/Lib/Two.swift of module Lib:
                  \"""swift
                  func one() {}
                  \"""
                And the later commit "Edit one" replaces "two" with "three" in the file Sources/Lib/Two.swift

            """,
            failsAt: "the later commit",
            saying: "doesn't hold \"two\" once"
        ),
        FailingCase(
            "a file outside Sources",
            """
                Given the file Sources/Lib/Two.swift of module Lib:
                  \"""swift
                  func one() {}
                  \"""
                And the later commit "Add a note" writes the file Notes/Two.swift:
                  \"""swift
                  func two() {}
                  \"""

            """,
            failsAt: "the later commit",
            saying: "isn't in a folder of Sources"
        ),
        FailingCase(
            "no later commit",
            """
                Given the file Sources/Lib/Two.swift of module Lib:
                  \"""swift
                  func one() {}
                  \"""
                And SwiftCloneDetector finds a renamed clone at:
                  | file                  | lines |
                  | Sources/Lib/Two.swift | 1-1   |
                When SwiftStats compares the clones with the first commit's

            """,
            failsAt: "SwiftStats compares the clones",
            saying: "There is no later commit"
        )
    ]
}
