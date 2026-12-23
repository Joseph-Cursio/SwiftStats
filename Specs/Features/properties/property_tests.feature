Feature: Property tests of a function
  Which property tests are taken to check a function that swift-infer suggests a property for. A suggestion with none is
  reported as an untested property. A property test is one that calls propertyCheck.

  SwiftStats goes by what a test writes. It never reads types, so this is a heuristic, and the report calls such a link
  "handwritten". Tests that swift-infer generated and @CheckProperty are matched exactly, by rules of their own.

  Docs/PRD.md §7.11 gives the whole rule and its known gaps.

  Rule: The test calls the function, not another one with its name

    # Every property test of a suite may end with tally.report(), so a shared name says nothing.
    Scenario: A method of the same name on another type
      Given the file Sources/Kit/Rows.swift of module Kit:
        """swift
        public struct BuildRows {
            public func report() -> [String] { [] }
        }
        """
      And the file Tests/KitTests/RowTests.swift of module KitTests:
        """swift
        @Test func addsUp() async {
            let tally = Tally()
            await propertyCheck(input: Gen.int()) { value in tally.count(value) }
            tally.report()
        }
        @Test func rowsAreSorted() async {
            await propertyCheck(input: Gen.int()) { value in
                let rows = BuildRows(count: value)
                #expect(rows.report() == rows.report().sorted())
            }
        }
        """
      When SwiftStats looks for the property tests of the functions
      Then the property tests are:
        | function                                  | property tests |
        | Kit::BuildRows::func report() -> [String] | rowsAreSorted  |

    Scenario: A static method is called on its type, with its labels
      Given the file Sources/Kit/Names.swift of module Kit:
        """swift
        public enum Names {
            public static func bare(from text: String) -> String { text }
        }
        """
      And the file Tests/KitTests/NameTests.swift of module KitTests:
        """swift
        @Test func bareTwice() async {
            await propertyCheck(input: Gen.string()) { text in
                #expect(Names.bare(from: Names.bare(from: text)) == Names.bare(from: text))
            }
        }
        @Test func otherLabels() async {
            await propertyCheck(input: Gen.string()) { text in _ = Names.bare(of: text) }
        }
        @Test func otherType() async {
            await propertyCheck(input: Gen.string()) { text in _ = (Names.self, Words.bare(from: text)) }
        }
        """
      When SwiftStats looks for the property tests of the functions
      Then the property tests are:
        | function                                              | property tests |
        | Kit::Names::static func bare(from: String) -> String  | bareTwice      |

  Rule: What a test reaches through its own tables and helpers counts

    Scenario: The functions are in a table outside the test
      Given the file Sources/Kit/Names.swift of module Kit:
        """swift
        public enum Names {
            public static func bare(from text: String) -> String { text }
            public static func stripped(_ text: String) -> String { text }
        }
        """
      And the file Tests/KitTests/NameTests.swift of module KitTests:
        """swift
        struct NameTests {
            private static let implementations: [(String) -> String] = [
                { Names.bare(from: $0) },
                Names.stripped
            ]
            @Test func allAgree() async {
                await propertyCheck(input: Gen.string()) { text in
                    #expect(Set(Self.implementations.map { $0(text) }).count == 1)
                }
            }
        }
        """
      When SwiftStats looks for the property tests of the functions
      Then the property tests are:
        | function                                              | property tests |
        | Kit::Names::static func bare(from: String) -> String  | allAgree       |
        | Kit::Names::static func stripped(_: String) -> String | allAgree       |

    # What builds an input isn't what the property checks, so normalized still needs a test of its own.
    Scenario: A generator kept outside the test only builds inputs
      Given the file Sources/Kit/Label.swift of module Kit:
        """swift
        public enum Names {
            public static func normalized(_ text: String) -> String { text }
        }
        public struct Label {
            public func shortened() -> Label { self }
        }
        """
      And the file Tests/KitTests/BadgeTests.swift of module KitTests:
        """swift
        struct BadgeTests {
            private static let labels = Gen.string().map { Label(text: Names.normalized($0)) }
            @Test func shorteningTwice() async {
                await propertyCheck(input: Self.labels) { label in
                    #expect(label.shortened().shortened() == label.shortened())
                }
            }
        }
        """
      When SwiftStats looks for the property tests of the functions
      Then the property tests are:
        | function                                                 | property tests  |
        | Kit::Label::func shortened() -> Label                    | shorteningTwice |
        | Kit::Names::static func normalized(_: String) -> String  | none            |

    # A helper that many files share builds inputs more often than it checks anything.
    Scenario: A helper of the test's own file counts, and one of another file doesn't
      Given the file Sources/Kit/Codec.swift of module Kit:
        """swift
        public enum Codec {
            public static func encoded(_ value: Int) -> String { "" }
            public static func parsed(_ text: String) -> Int { 0 }
        }
        """
      And the file Tests/KitTests/Support.swift of module KitTests:
        """swift
        func prepared(_ value: Int) -> String { Codec.encoded(value) }
        """
      And the file Tests/KitTests/ParsingTests.swift of module KitTests:
        """swift
        private func number(_ text: String) -> Int { Codec.parsed(text) }
        @Test func parsesBack() async {
            await propertyCheck(input: Gen.int()) { value in #expect(number(prepared(value)) == value) }
        }
        """
      When SwiftStats looks for the property tests of the functions
      Then the property tests are:
        | function                                           | property tests |
        | Kit::Codec::static func encoded(_: Int) -> String  | none           |
        | Kit::Codec::static func parsed(_: String) -> Int   | parsesBack     |
