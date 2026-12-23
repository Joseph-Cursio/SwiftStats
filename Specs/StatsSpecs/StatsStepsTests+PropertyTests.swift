/// Failing scenarios about the property tests of each function.
extension StatsStepsTests {
    /// A function and a property test that checks it.
    private static let checked = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"\"\"
              public func one() {}
              \"\"\"
            And the file Tests/KitTests/KitTests.swift of module KitTests:
              \"\"\"
              import Testing
              @Test func calls() async { await propertyCheck(input: Gen.int()) { _ in one() } }
              \"\"\"

        """

    /// The failing scenario.
    static let failingForPropertyTests: [FailingCase] = [
        FailingCase(
            "a function said to have no property test",
            checked + """
                When SwiftStats looks for the property tests of the functions
                Then the property tests are:
                  | function         | property tests |
                  | Kit::func one()  | none           |

            """,
            failsAt: "the property tests are:",
            saying: "+ | Kit::func one() | calls          |"
        )
    ]
}
