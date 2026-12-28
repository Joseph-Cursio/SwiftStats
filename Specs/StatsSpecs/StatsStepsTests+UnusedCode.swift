/// Failing scenarios about unused code.
extension StatsStepsTests {
    /// The failing scenarios.
    static let failingForUnusedCode: [FailingCase] = [
        FailingCase(
            "a module whose public code doesn't count as used",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  public func one() {}
                  \"\"\"
                When SwiftStats decides whose public code counts as used
                Then the public code of these modules counts as used:
                  | module |
                  | Kit    |
                  | Other  |

            """,
            failsAt: "the public code of these modules counts as used:",
            saying: "- | Other"
        ),
        FailingCase(
            "a warning the report doesn't give",
            """
                When outskirts finds 11 of the package's 20 functions unused
                Then the report warns "nothing"

            """,
            failsAt: "the report warns",
            saying: "11 of 20 production functions read as unused"
        ),
        FailingCase(
            "a function only tests use, listed as unused by them",
            """
                When outskirts finds these functions unused:
                  | function | also when tests count as users |
                  | one()    | no                             |
                Then the report lists these unused declarations:
                  | name  | used by tests |
                  | one() | no            |

            """,
            failsAt: "the report lists these unused declarations:",
            saying: "+ | one() | yes"
        ),
        FailingCase(
            "no warning when there is one",
            """
                When outskirts finds 11 of the package's 20 functions unused
                Then the report doesn't doubt it

            """,
            failsAt: "the report doesn't doubt it",
            saying: "It warns: 11 of 20"
        ),
        FailingCase(
            "unused code left out for another reason",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() {} // swiftlint:disable:this unused_declaration
                  \"\"\"
                When outskirts lists as unused:
                  | kind          | name  | place                   |
                  | function.free | one() | Sources/Kit/Kit.swift:1 |
                Then the report leaves out:
                  | name  | place                   | reason          |
                  | one() | Sources/Kit/Kit.swift:1 | Codable support |

            """,
            failsAt: "the report leaves out:",
            saying: "marked as kept"
        ),
        FailingCase(
            "unused code the report leaves out",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() {} // swiftlint:disable:this unused_declaration
                  func two() {}
                  \"\"\"
                When outskirts lists as unused:
                  | kind          | name  | place                   |
                  | function.free | one() | Sources/Kit/Kit.swift:1 |
                  | function.free | two() | Sources/Kit/Kit.swift:2 |
                Then the report lists as unused:
                  | name  | place                   |
                  | one() | Sources/Kit/Kit.swift:1 |
                  | two() | Sources/Kit/Kit.swift:2 |

            """,
            failsAt: "the report lists as unused:",
            saying: "- | one()"
        )
    ]
}
