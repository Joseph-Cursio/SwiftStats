/// Failing scenarios about type dependencies.
extension StatsStepsTests {
    /// A type that names another, compared.
    private static let compared = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              struct Part {}
              struct Kit { let part: Part }
              \"\"\"
            When SwiftStats compares the type dependencies with the index

        """

    /// The failing scenarios.
    static let failingForCoupling: [FailingCase] = [
        FailingCase(
            "a type dependency both readings found",
            compared + """
                Then the type dependencies are:
                  | type | depends on | found in        | why                |
                  | Kit  | Part       | the source only | buildConfiguration |

            """,
            failsAt: "the type dependencies are:",
            saying: "+ | Kit  | Part       | both            |                    |"
        ),
        FailingCase(
            "a module dependency both readings found",
            """
                Given the file Sources/Core/Core.swift of module Core:
                  \"\"\"
                  public struct Core {}
                  \"\"\"
                And the file Sources/App/App.swift of module App:
                  \"\"\"
                  import Core
                  \"\"\"
                When SwiftStats compares the type dependencies with the index
                Then the module dependencies are:
                  | module | depends on | found in       | why          |
                  | App    | Core       | the index only | unclassified |

            """,
            failsAt: "the module dependencies are:",
            saying: "+ | App    | Core       | both           |              |"
        ),
        FailingCase(
            "a type dependency there is",
            compared + """
                Then there are no type dependencies

            """,
            failsAt: "there are no type dependencies",
            saying: "There are some: Kit -> Part"
        ),
        FailingCase(
            "a type dependency under Tests/, which isn't compared",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  public struct Part {}
                  \"\"\"
                And the file Tests/KitTests/KitTests.swift of module KitTests:
                  \"\"\"
                  struct Helper {}
                  struct Suite { let helper: Helper }
                  \"\"\"
                When SwiftStats compares the type dependencies with the index
                Then the type dependencies are:
                  | type  | depends on |
                  | Suite | Helper     |

            """,
            failsAt: "the type dependencies are:",
            saying: "- | Suite | Helper     |"
        ),
        FailingCase(
            "a type that names a type from outside the package",
            compared + """
                Then the type Part names 1 types from outside the package

            """,
            failsAt: "the type Part names 1 types from outside the package",
            saying: "The type, then how many it names"
        )
    ]
}
