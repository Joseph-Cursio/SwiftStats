/// Failing scenarios about functions only tests use.
extension StatsStepsTests {
    /// A function nothing uses, looked for.
    private static let unused = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              func one() {}
              \"\"\"
            And the file Tests/KitTests/Other.swift of module KitTests:
              \"\"\"
              import Testing

              @Test func nothing() {}
              \"\"\"
            When SwiftStats looks for functions that only tests use

        """

    /// The failing scenarios.
    static let failingForTestOnly: [FailingCase] = [
        FailingCase(
            "a function used by something else",
            unused + """
                Then the functions are used by:
                  | function        | used by    |
                  | Kit::func one() | tests only |

            """,
            failsAt: "the functions are used by:",
            saying: "+ | Kit::func one() | no other code |"
        ),
        FailingCase(
            "a count the report doesn't give",
            unused + """
                Then the report on them counts "2 with no reference from other code"

            """,
            failsAt: "the report on them counts",
            saying: "+ 1 with no reference from other code"
        ),
        FailingCase(
            "a count that is only the end of the report's",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  struct Kit {
                      func f0() {}; func f1() {}; func f2() {}; func f3() {}; func f4() {}
                      func f5() {}; func f6() {}; func f7() {}; func f8() {}; func f9() {}
                  }
                  \"\"\"
                And the file Tests/KitTests/Other.swift of module KitTests:
                  \"\"\"
                  import Testing

                  @Test func nothing() {}
                  \"\"\"
                When SwiftStats looks for functions that only tests use
                Then the report on them counts "0 with no reference from other code"

            """,
            failsAt: "the report on them counts",
            saying: "+ 10 with no reference from other code"
        ),
        FailingCase(
            "a list the report doesn't leave out",
            unused + """
                Then the report leaves the list out, since "the scan found no tests in the package"

            """,
            failsAt: "the report leaves the list out",
            saying: "it doesn't"
        )
    ]
}
