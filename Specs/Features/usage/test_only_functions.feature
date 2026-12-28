Feature: Functions only tests use
  Production code that only tests use is either dead or missing its caller, so a scan with --index lists it. The
  compiler's index says what refers to each function. A function's references to itself don't count, and neither do
  those between a function and the functions inside it.

  The report gives the listed functions, and counts every other function by why it isn't listed.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, and no library product offers the
  package's public functions to other packages. Those of a library product are left out, since only its tests may use
  them. An app uses every module, unless a scenario says otherwise.

  Docs/PRD.md §8 gives the whole rule.

  Rule: A function is listed when tests refer to it and no production code does

    Scenario: A function only a test calls, and the one it calls
      Given the file Sources/Kit/Total.swift of module Kit:
        """swift
        public func total(_ list: [Int]) -> Int {
            list.reduce(0, sum)
        }
        func sum(_ left: Int, _ right: Int) -> Int { left + right }
        """
      And the file Tests/KitTests/TotalTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func adds() { #expect(total([1, 2]) == 3) }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                             | used by         |
        | Kit::func sum(_: Int, _: Int) -> Int | production code |
        | Kit::func total(_: [Int]) -> Int     | tests only      |

    # The macro moves the observer to a property of its own, _coins, so the compiler's index doesn't have it where it is
    # written. It used to be left out, and what it calls wasn't credited to it.
    Scenario: The didSet of a property of an @Observable class
      Given the file Sources/Kit/Till.swift of module Kit:
        """swift
        import Observation

        @Observable public final class Till {
            public init() {}
            public var coins = 0 {
                didSet { count() }
            }
            var notes = 0 {
                willSet { count() }
            }
        }
        func fill(_ till: Till) { till.notes = 1 }
        func count() {}
        """
      And the file Tests/KitTests/TillTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func pays() { Till().coins = 1 }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                           | used by         |
        | Kit::Till::init()                  | tests only      |
        | Kit::Till::var coins { didSet }    | tests only      |
        | Kit::Till::var notes { willSet }   | production code |
        | Kit::func count()                  | production code |
        | Kit::func fill(_: Till)            | no other code   |

    # The macro moves these functions with the observer. They used to be left out, and what they call counted as used by
    # the observer.
    Scenario: The functions in the didSet of a property of an @Observable class
      Given the file Sources/Kit/Till.swift of module Kit:
        """swift
        import Observation

        @Observable public final class Till {
            public init() {}
            public var coins = 0 {
                didSet {
                    func tell() { count() }
                    var isFull: Bool { coins > limit() }
                    if isFull { tell() }
                }
            }
        }
        func count() {}
        func limit() -> Int { 9 }
        """
      And the file Tests/KitTests/TillTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func pays() { Till().coins = 1 }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                                   | used by                 |
        | Kit::Till::init()                                          | tests only              |
        | Kit::Till::var coins { didSet }                            | tests only              |
        | Kit::Till::var coins { didSet } / func tell()              | only the code around it |
        | Kit::Till::var coins { didSet } / var isFull: Bool { get } | only the code around it |
        | Kit::func count()                                          | production code         |
        | Kit::func limit() -> Int                                   | production code         |

    # A protocol's requirements have no code, so SwiftStats has no function for them. The requirement area() used to be
    # taken for room's own, so room had two symbols in the index and was left out. Square's area() implements it, and
    # what a protocol asks for isn't judged.
    Scenario: A function with a protocol inside it
      Given the file Sources/Kit/Room.swift of module Kit:
        """swift
        public func room() -> Int {
            protocol Shape {
                func area() -> Int
            }
            struct Square: Shape {
                func area() -> Int { 4 }
            }
            let shapes: [any Shape] = [Square()]
            return shapes[0].area()
        }
        """
      And the file Tests/KitTests/RoomTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func rooms() { #expect(room() == 4) }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                             | used by    |
        | Kit::func room() -> Int                              | tests only |
        | Kit::func room() -> Int / Square::func area() -> Int | left out   |

    # Code in a macro's arguments has no function of its own in SwiftStats. The method of Stub used to be taken for
    # checkWidth's own, so checkWidth had two symbols in the index and was left out.
    Scenario: A function with a type inside an exit test's closure
      Given the file Sources/Kit/Checks.swift of module Kit:
        """swift
        import Testing

        public func checkWidth() async {
            await #expect(processExitsWith: .success) {
                struct Stub {
                    func width() -> Int { 1 }
                }
                precondition(Stub().width() == 1)
            }
        }
        """
      And the file Tests/KitTests/ChecksTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func checks() async { await checkWidth() }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                     | used by    |
        | Kit::func checkWidth() async | tests only |

  Rule: A local function isn't counted as one no code refers to

    # Only the function around it can use it, and that function's references don't count, so none is ever counted. The
    # report used to say "with no reference at all" of it, which reads as dead code.
    Scenario: A function inside another, which calls it
      Given the file Sources/Kit/Total.swift of module Kit:
        """swift
        public func total(_ list: [Int]) -> Int {
            func add(_ left: Int, _ right: Int) -> Int { left + right }
            return list.reduce(0, add)
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                                           | used by                 |
        | Kit::func total(_: [Int]) -> Int                                   | no other code           |
        | Kit::func total(_: [Int]) -> Int / func add(_: Int, _: Int) -> Int | only the code around it |
      And the report on them counts "1 local functions only the code around them can use"
      And the report on them counts "1 with no reference from other code"

    Scenario: The members of a type inside a function
      Given the file Sources/Kit/Size.swift of module Kit:
        """swift
        func size() -> Int {
            struct Box {
                var width: Int { 2 }
                func area() -> Int { width * width }
            }
            return Box().area()
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                              | used by                 |
        | Kit::func size() -> Int                               | no other code           |
        | Kit::func size() -> Int / Box::func area() -> Int     | only the code around it |
        | Kit::func size() -> Int / Box::var width: Int { get } | only the code around it |

    # The initial value is no function, so what is in it belongs to the function around the type.
    Scenario: A function in the initial value of a property of a type inside a function
      Given the file Sources/Kit/Size.swift of module Kit:
        """swift
        func size() -> Int {
            struct Box {
                var side: Int = {
                    func two() -> Int { 2 }
                    return two()
                }()
            }
            return Box().side
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                                                         | used by                 |
        | Kit::func size() -> Int                                                          | no other code           |
        | Kit::func size() -> Int / Box::var side: Int = <initializer> / func two() -> Int | only the code around it |
      And the report on them counts "1 local functions only the code around them can use"

  Rule: A function in a property's initial value is judged like any other

    # No function is around the type, so references from the initial value count.
    Scenario: Two functions in an initial value, one of them used
      Given the file Sources/Kit/Model.swift of module Kit:
        """swift
        struct Model {
            let size: Int = {
                func used() -> Int { 1 }
                func unused() -> Int { 2 }
                return used()
            }()
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                                         | used by         |
        | Kit::Model::let size: Int = <initializer> / func unused() -> Int | no other code   |
        | Kit::Model::let size: Int = <initializer> / func used() -> Int   | production code |
      And the report on them counts "0 local functions only the code around them can use"
      And the report on them counts "1 with no reference from other code"

  Rule: A function that only refers to itself has no reference from other code

    Scenario: A function that calls itself, and nothing else does
      Given the file Sources/Kit/Count.swift of module Kit:
        """swift
        func countDown(from start: Int) {
            if start > 0 { countDown(from: start - 1) }
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                       | used by       |
        | Kit::func countDown(from: Int) | no other code |
      And the report on them counts "0 local functions only the code around them can use"

    # A subscript's getter and setter belong to it, but aren't local functions.
    Scenario: A subscript no code uses
      Given the file Sources/Kit/Row.swift of module Kit:
        """swift
        struct Row {
            var cells: [Int]
            subscript(index: Int) -> Int {
                get { cells[index] }
                set { cells[index] = newValue }
            }
        }
        """
      And the file Tests/KitTests/Other.swift of module KitTests:
        """swift
        import Testing

        @Test func nothing() {}
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                     | used by       |
        | Kit::Row::subscript(_: Int) -> Int           | no other code |
        | Kit::Row::subscript(_: Int) -> Int / { get } | no other code |
        | Kit::Row::subscript(_: Int) -> Int / { set } | no other code |

  Rule: Code in a module only test targets depend on isn't judged

    # Such a module is usually a test helper, which only tests should use. Its functions used to head the list.
    Scenario: A helper module of the tests
      Given only test targets depend on module Helpers
      And the file Sources/Helpers/Check.swift of module Helpers:
        """swift
        public func check(_ value: Int) -> Bool { value > 0 }
        """
      And the file Sources/Kit/Total.swift of module Kit:
        """swift
        public func total() -> Int { 3 }
        """
      And the file Tests/KitTests/TotalTests.swift of module KitTests:
        """swift
        import Helpers
        import Kit
        import Testing

        @Test func adds() { #expect(check(total())) }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                            | used by    |
        | Helpers::func check(_: Int) -> Bool | left out   |
        | Kit::func total() -> Int            | tests only |
      And the report on them counts "1 in targets only test targets depend on (Helpers)"

    Scenario: The same module, which the app depends on too
      Given the file Sources/Helpers/Check.swift of module Helpers:
        """swift
        public func check(_ value: Int) -> Bool { value > 0 }
        """
      And the file Sources/Kit/Total.swift of module Kit:
        """swift
        public func total() -> Int { 3 }
        """
      And the file Tests/KitTests/TotalTests.swift of module KitTests:
        """swift
        import Helpers
        import Kit
        import Testing

        @Test func adds() { #expect(check(total())) }
        """
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                            | used by    |
        | Helpers::func check(_: Int) -> Bool | tests only |
        | Kit::func total() -> Int            | tests only |
      And the report on them counts "0 in targets only test targets depend on"

  Rule: Without tests, the report leaves the list out rather than showing an empty one

    Scenario: A package with no tests
      Given the file Sources/Kit/Total.swift of module Kit:
        """swift
        func total() -> Int { 1 }
        """
      When SwiftStats looks for functions that only tests use
      Then the report leaves the list out, since "the scan found no tests in the package"
