Feature: Which types a type depends on
  SwiftStats finds the types each type names in two ways. Every scan reads the source, through SwiftCodeMetrics. A scan
  with --index also reads the compiler's index, and the report's "Syntax and index" section compares the two. Each
  difference has a kind, which says why the two readings differ. One that is `unclassified` has no known reason, so it
  may be a mistake of either.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, for macOS.

  Docs/PRD.md §6.2 and §7.6 give the whole rule.

  Rule: A type inside brackets, or before a question mark, is a dependency

    # The parser reads `[Release]` as an array holding a value. Without a look at what surrounds the name, the source
    # gave no dependency here, and the index's was `unclassified`.
    Scenario Outline: A type written as <written>
      Given the file Sources/Kit/Check.swift of module Kit:
        """swift
        struct Release: Hashable {}
        struct Check {
            func run() -> Any { <written> }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type  | depends on | found in |
        | Check | Release    | both     |

      Examples:
        | written                |
        | Release.self           |
        | [Release].self         |
        | [Release]()            |
        | [String: Release].self |
        | [Release?].self        |
        | Release?.self          |
        | (Release, Int).self    |
        | [(Release) -> Void]()  |

    # The two types are Int32 and Bool. EPERM and EACCES are none.
    Scenario: A constant inside brackets
      Given the file Sources/Kit/Check.swift of module Kit:
        """swift
        import Foundation

        struct Check {
            func isRefused(_ code: Int32) -> Bool { [EPERM, EACCES].contains(code) || [EPERM].contains(code) }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then there are no type dependencies
      And the type Check names 2 types from outside the package

  Rule: A dependency only code under an #if makes is explained by the build

    # The source is read whatever the conditions are, and the index holds only what was compiled.
    Scenario: A statement and a property that aren't compiled for macOS
      Given the file Sources/Kit/Runner.swift of module Kit:
        """swift
        struct Unsupported: Error {}
        struct Handle {}
        struct Runner {
            #if os(Linux)
            var handle: Handle?
            #endif
            func run() throws {
                #if !os(macOS)
                throw Unsupported()
                #endif
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on  | found in        | why                |
        | Runner | Handle      | the source only | buildConfiguration |
        | Runner | Unsupported | the source only | buildConfiguration |

    # A declaration's dependency comes without its file, and here either file's Runner could hold this one.
    Scenario: A property that isn't compiled, of a type with an extension in another file
      Given the file Sources/Kit/Handle.swift of module Kit:
        """swift
        struct Handle {}
        """
      And the file Sources/Kit/Runner.swift of module Kit:
        """swift
        struct Runner {
            #if os(Linux)
            var handle: Handle?
            #endif
        }
        """
      And the file Sources/Kit/Runner+Steps.swift of module Kit:
        """swift
        extension Runner {
            func step(_ count: Int) -> Int {
                count + 1
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on | found in        | why                |
        | Runner | Handle     | the source only | buildConfiguration |

    Scenario: A type both clauses of an #if name
      Given the file Sources/Kit/Runner.swift of module Kit:
        """swift
        struct Unsupported: Error {}
        struct Runner {
            func run() throws {
                #if os(Linux)
                throw Unsupported()
                #else
                throw Unsupported()
                #endif
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on  | found in | why |
        | Runner | Unsupported | both     |     |
