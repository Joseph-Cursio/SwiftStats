Feature: Functions only tests use
  Production code that only tests use is either dead or missing its caller, so a scan with --index lists it. The
  compiler's index says what refers to each function. A function's references to itself don't count, and neither do
  those between a function and the functions inside it.

  The report gives the listed functions, and counts every other function by why it isn't listed.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, and no library product offers the
  package's public functions to other packages. Those of a library product are left out, since only its tests may use
  them.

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
      When SwiftStats looks for functions that only tests use
      Then the functions are used by:
        | function                                     | used by       |
        | Kit::Row::subscript(_: Int) -> Int           | no other code |
        | Kit::Row::subscript(_: Int) -> Int / { get } | no other code |
        | Kit::Row::subscript(_: Int) -> Int / { set } | no other code |
