Feature: Access levels
  Each function carries its access level, as Swift works it out: what it writes, or its extension's modifier, capped by
  the type around it. SwiftStats counts the API by it, and looks for tests of the public functions. An extension whose
  where clause requires a type private to the file hides its functions from other files, so they are fileprivate.

  Docs/PRD.md §7.5 gives the rules. Each level here is the one swiftc 6.4.4 works out,
  except where a comment says otherwise.

  Rule: A name nested in the extended type hides the file's private type of that name

    Without the nested Coin, the clause would mean the private one, and total() would be fileprivate.

    Scenario Outline: However each extension spells the type: <nesting> and <extended>
      Given the file Sources/Lib/Table.swift of module Lib:
        """swift
        struct Table<T> {}
        typealias Desk = Table
        extension <nesting> { typealias Coin = Int }
        """
      And the file Sources/Lib/Total.swift of module Lib:
        """swift
        private struct Coin {}
        extension <extended> where T == Coin { func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access   |
        | total    | internal |

      Examples:
        | nesting   | extended  |
        | Table     | Table     |
        | Lib.Table | Table     |
        | Desk      | Table     |
        | Table     | Lib.Table |
        | Table     | Desk      |

    Scenario Outline: Whether the private type is on the left or the right: <clause>
      Given the file Sources/Lib/Total.swift of module Lib:
        """swift
        struct Table<T> {}
        typealias Desk = Table
        private struct Coin {}
        extension Desk where <clause> { func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access      |
        | total    | fileprivate |

      Examples:
        | clause    |
        | T == Coin |
        | Coin == T |

    # Here the nested name is private to the file too, so other files can't write what the clause requires.
    Scenario Outline: A private name nested in the extended type: <nesting> and <extended>
      Given the file Sources/Lib/Total.swift of module Lib:
        """swift
        struct Table<T> {}
        typealias Desk = Table
        private struct Coin {}
        extension <nesting> { fileprivate typealias Coin = Int }
        extension <extended> where T == Coin { func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access      |
        | total    | fileprivate |

      Examples:
        | nesting | extended |
        | Table   | Table    |
        | Table   | Desk     |
        | Desk    | Table    |

    # Conditions aren't evaluated, but the two branches of an #if are never compiled together.
    Scenario: A name nested in one branch of an #if doesn't count in the other
      Given the file Sources/Lib/Total.swift of module Lib:
        """swift
        struct Table<T> {}
        private struct Coin {}
        #if os(Linux)
        extension Table { typealias Coin = Int }
        extension Table where T == Coin { func linuxTotal() {} }
        #else
        extension Table where T == Coin { func total() {} }
        #endif
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function   | access      |
        | linuxTotal | internal    |
        | total      | fileprivate |

    # Built anywhere but on Linux, this one is fileprivate.
    Scenario: A name nested under an #if counts for an extension outside it, whatever the condition
      Given the file Sources/Lib/Total.swift of module Lib:
        """swift
        struct Table<T> {}
        private struct Coin {}
        #if os(Linux)
        extension Table { typealias Coin = Int }
        #endif
        extension Table where T == Coin { func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access   |
        | total    | internal |

  Rule: A type caps the functions of its extensions

    Scenario Outline: However the extension spells the type: <extended>
      Given the file Sources/Lib/Table.swift of module Lib:
        """swift
        struct Table<T> {}
        typealias Desk = Table
        extension <extended> { public func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access   |
        | total    | internal |

      Examples:
        | extended  |
        | Table     |
        | Lib.Table |
        | Desk      |

    # [Int] is Swift's own Array, whatever the module declares.
    Scenario Outline: A module with a type of its own called Array: <extended>
      Given the file Sources/Lib/Array.swift of module Lib:
        """swift
        struct Array {}
        extension <extended> { public func total() {} }
        """
      When SwiftStats collects the functions
      Then the access levels are:
        | function | access   |
        | total    | <access> |

      Examples:
        | extended    | access   |
        | Array       | internal |
        | Swift.Array | public   |
        | [Int]       | public   |
