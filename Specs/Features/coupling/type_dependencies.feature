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

  Rule: A type and the types nested in it don't depend on each other

    # An extension can name its type in more ways than one. The index's reading once went by the text, so only the
    # first of these gave no dependency.
    Scenario Outline: A type nested in an extension written as <extended>
      Given the file Sources/Kit/Plain.swift of module Kit:
        """swift
        struct Plain { func first(_ sub: Alias.Sub) {} }
        typealias Alias = Plain
        extension <extended> { struct Sub { func second(_ plain: Plain) {} } }
        """
      When SwiftStats compares the type dependencies with the index
      Then there are no type dependencies

      Examples:
        | extended   |
        | Plain      |
        | Kit.Plain  |
        | Kit::Plain |
        | Alias      |
        | `Plain`    |

  Rule: A type written after its module's name is found, with a dot or with ::

    # SwiftCodeMetrics makes no dependency of a default value, which is why the index's stands alone. Written with
    # `::`, it was once `unclassified`.
    Scenario Outline: A default value written as <written>
      Given the file Sources/Kit/User.swift of module Kit:
        """swift
        struct Policy {}
        struct User {
            func run(policy: Any.Type = <written>.self) {}
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type | depends on | found in       | why                 |
        | User | Policy     | the index only | signatureExpression |

      Examples:
        | written     |
        | Kit.Policy  |
        | Kit::Policy |

  Rule: A type inside a macro's closure isn't the type around the macro

    # SwiftStats doesn't measure code given to a macro. The index names Wrap, which was once taken for Host, so Host
    # seemed to depend on itself.
    Scenario: A type declared in a preview that is inside another type
      Given the file Sources/Kit/Host.swift of module Kit:
        """swift
        import SwiftUI

        struct Alpha {}
        struct Host {
            let alpha: Alpha
            #Preview {
                struct Wrap: View {
                    var body: some View { Text("wrapped") }
                }
                return Wrap()
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type | depends on | found in |
        | Host | Alpha      | both     |

  Rule: Two types of one name in two functions are two types

    # The source names the function each is in, and so does the compiler's name for each. Both dependencies of the Pads
    # were once `identityShared`: the comparison took the two for one type.
    Scenario: Two functions that each declare a type Pad
      Given the file Sources/Kit/Host.swift of module Kit:
        """swift
        struct Ledger {}
        struct Coin {}
        struct Host {
            func first() { struct Pad { let ledger: Ledger } }
            func second() { struct Pad { let coin: Coin } }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type | depends on | found in        | why                |
        | Host | Coin       | the index only  | localTypePlacement |
        | Host | Ledger     | the index only  | localTypePlacement |
        | Pad  | Coin       | the source only | localTypePlacement |
        | Pad  | Ledger     | the source only | localTypePlacement |

    # SwiftCodeMetrics names the case and not the value, so it counts the two Pads as one type. It does the same with two
    # in one function.
    Scenario: Two default values of one enum case that each declare a type Pad
      Given the file Sources/Kit/Shape.swift of module Kit:
        """swift
        struct Ledger {}
        struct Coin {}
        enum Shape {
            case box(
                width: Int = { struct Pad { let ledger: Ledger }; return 1 }(),
                height: Int = { struct Pad { let coin: Coin }; return 1 }()
            )
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type  | depends on | found in        | why                |
        | Pad   | Coin       | the source only | identityShared     |
        | Pad   | Ledger     | the source only | identityShared     |
        | Shape | Coin       | the index only  | localTypePlacement |
        | Shape | Ledger     | the index only  | localTypePlacement |

  Rule: A type declared in a property's initial value has its own dependencies

    # The index credits what such a type names to the type around it. The source credits the type itself, but of two with
    # one name it once found only the first, so FarTwo's dependency was `unclassified`.
    Scenario: Two types of one name, in two properties' initial values
      Given the file Sources/Kit/Far.swift of module Kit:
        """swift
        struct Alpha {}
        enum FarOne { static let value: Int = { struct Distant { let here = 1 }; return 1 }() }
        enum FarTwo { static let value: Int = { struct Distant { let alpha: Alpha }; return 1 }() }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type    | depends on | found in        | why                |
        | Distant | Alpha      | the source only | identityShared     |
        | FarTwo  | Alpha      | the index only  | localTypePlacement |

    Scenario: A type that uses the one its property's initial value declares
      Given the file Sources/Kit/Far.swift of module Kit:
        """swift
        enum FarOne { static let value: Int = { struct Distant { let here = 1 }; return Distant().here }() }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on | found in       | why           |
        | FarOne | Distant    | the index only | nestingFamily |

    # The two are inside a method, or in no function and no type. The index credits what Held names to the type of the
    # method, here Host, which was once `unclassified`, and else to the first type declared, here Outer.
    Scenario Outline: A type in the initial value of a property whose type is declared in <place>
      Given the file Sources/Kit/Host.swift of module Kit:
        """swift
        struct Lamp {}
        <before> struct Outer {
            let value: Int = { struct Held { let lamp: Lamp }; return 1 }()
        } <after>
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type       | depends on | found in        | why                |
        | Held       | Lamp       | the source only | localTypePlacement |
        | <credited> | Lamp       | the index only  | localTypePlacement |

      Examples:
        | place                    | before                     | after          | credited |
        | a method                 | struct Host { func run() { | } }            | Host     |
        | a global's initial value | let one: Int = {           | ; return 1 }() | Outer    |

    Scenario: A type declared in a method, whose property uses the type its initial value declares
      Given the file Sources/Kit/Host.swift of module Kit:
        """swift
        struct Host {
            func run() {
                struct Outer {
                    let value: Int = { struct Tally { let one = 1 }; return Tally().one }()
                }
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type | depends on | found in       | why           |
        | Host | Tally      | the index only | nestingFamily |

    # What Column's method names is Column's own dependency, so Shelf's comes from its default value alone. It was once
    # `localTypePlacement`, as if Column's property had named Lamp.
    Scenario: A default value, and a type declared in the method whose own method names the same type
      Given the file Sources/Kit/Shelf.swift of module Kit:
        """swift
        struct Lamp {}
        struct Shelf {
            func take(_ kind: Any.Type = Lamp.self) {
                struct Column { func light(_ lamp: Lamp) {} }
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on | found in       | why                 |
        | Column | Lamp       | both           |                     |
        | Shelf  | Lamp       | the index only | signatureExpression |

    # The index credits Shelf with a protocol of Column's, here through its alias.
    Scenario: A type declared in a method that conforms to two protocols by one alias
      Given the file Sources/Kit/Shelf.swift of module Kit:
        """swift
        protocol Lit {}
        protocol Tall {}
        typealias Shown = Lit & Tall
        struct Shelf {
            func take() { struct Column: Shown {} }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type   | depends on | found in        | why                |
        | Column | Lit        | the source only | localTypePlacement |
        | Column | Tall       | the source only | localTypePlacement |
        | Shelf  | Lit        | the index only  | localTypePlacement |
        | Shelf  | Tall       | the index only  | localTypePlacement |

  Rule: A type declared in a method belongs to the family of every type around it

    # SwiftCodeMetrics counts no dependency inside a family. Only the nearest type around Leaf was once looked at, here
    # Outer, so these were `unclassified`.
    Scenario Outline: A type two methods deep that names <named>
      Given the file Sources/Kit/Host.swift of module Kit:
        """swift
        struct Host {
            func first() {
                struct Outer {
                    func second() { struct Leaf { func use(_ it: <named>) {} } }
                }
            }
        }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type | depends on | found in       | why           |
        | Leaf | <named>    | the index only | nestingFamily |

      Examples: The nearest type, and the outermost
        | named |
        | Outer |
        | Host  |

  Rule: A dependency only an extension in another module makes is explained by where it is

    # SwiftCodeMetrics counts an extension apart from its type, and the index counts both as the type. It also doesn't
    # read a default value. Together the two were once `unclassified`.
    Scenario: An extension in another module, and a default value in the type's own
      Given the file Sources/Core/Core.swift of module Core:
        """swift
        public struct Lamp {}
        public struct Shelf {
            public func take(_ kind: Any.Type = Lamp.self) {}
        }
        """
      And the file Sources/Shop/Shop.swift of module Shop:
        """swift
        import Core

        extension Shelf { public func light(_ lamp: Lamp) {} }
        """
      When SwiftStats compares the type dependencies with the index
      Then the type dependencies are:
        | type  | depends on | found in       | why                |
        | Shelf | Lamp       | the index only | extensionPlacement |
