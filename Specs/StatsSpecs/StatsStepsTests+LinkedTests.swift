/// Failing scenarios about the tests of each public function.
extension StatsStepsTests {
    /// Two files, linked without an index, which compiles nothing.
    private static let linked = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              public func one() {}
              \"\"\"
            And the file Tests/KitTests/KitTests.swift of module KitTests:
              \"\"\"
              import Testing
              @Test func calls() { one() }
              \"\"\"
            When SwiftStats links the tests to the functions without an index

        """

    /// The failing scenarios.
    static let failingForLinkedTests: [FailingCase] = [
        FailingCase(
            "a wrong count of tests",
            linked + """
                Then the tests of the public functions are:
                  | function         | tests |
                  | Kit::func one()  | 2     |

            """,
            failsAt: "the tests of the public functions are:",
            saying: "+ | Kit::func one() | 1     |"
        ),
        FailingCase(
            "a direct count when the tests were linked by names",
            linked + """
                Then the tests of the public functions are:
                  | function         | direct |
                  | Kit::func one()  | 1      |

            """,
            failsAt: "the tests of the public functions are:",
            saying: "not counted"
        ),
        FailingCase(
            "a test that doesn't compile",
            """
                Given the file Tests/KitTests/KitTests.swift of module KitTests:
                  \"\"\"
                  func calls() { missing() }
                  \"\"\"
                When SwiftStats links the tests to the functions

            """,
            failsAt: "SwiftStats links the tests to the functions",
            saying: "cannot find 'missing' in scope"
        )
    ]
}
