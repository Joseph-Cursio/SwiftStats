Feature: Sitrep-compatible counts
  Sitrep, by Paul Hudson, reports totals for a whole project. SwiftStats takes the same counts by the same rules, in a
  report's sitrep block, so that the two tools can be checked against each other. The rules are Sitrep's, surprising
  ones included; SwiftStats' own measurements are elsewhere in the report. The counts cover the source files of all the
  package's targets, tests included, and no other file, such as Package.swift.

  Every file below ends with a line break, as an editor saves it.

  Docs/PRD.md §7.1 lists the counts, and Docs/m0-results.md how they were compared with Sitrep's own.

  Rule: Lines are counted over all the files joined end to end

    totalLinesOfCode counts every line of the files joined end to end, and one more after the last line break.
    totalStrippedLinesOfCode counts the lines that aren't empty: a comment counts, and so does a line that holds only
    spaces. For that count each file first loses its empty lines, its last line break with them. The files are then
    joined with nothing between them, so the last line of one runs into the first of the next, and each file after the
    first costs a line.

    Scenario: One file
      Its last line break starts one more line, which totalLinesOfCode counts.

      Given the file Sources/Lib/Till.swift of module Lib:
        """swift
        // The till.

        struct Till {
            let sum = 0
        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count                    | value |
        | scannedFiles             | 1     |
        | totalLinesOfCode         | 6     |
        | totalStrippedLinesOfCode | 4     |

    Scenario: Two files
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        struct Bag {
        }
        """
      And the file Sources/Lib/Till.swift of module Lib:
        """swift
        struct Till {
            let sum = 0
        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count                    | value |
        | scannedFiles             | 2     |
        | totalLinesOfCode         | 6     |
        | totalStrippedLinesOfCode | 4     |

    Scenario: A line that holds only spaces isn't empty
      The second line below holds two spaces, and the third nothing.

      Given the file Sources/Lib/Till.swift of module Lib:
        """swift
        struct Till {
          

        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count                    | value   |
        | totalLinesOfCode         | 5       |
        | totalStrippedLinesOfCode | 3       |
        | longestType              | Till: 3 |

    Scenario: A test target's files count too
      Given the file Sources/Lib/Till.swift of module Lib:
        """swift
        struct Till {}
        """
      And the file Tests/LibTests/TillTests.swift of module LibTests:
        """swift
        struct TillTests {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count        | value |
        | scannedFiles | 2     |
        | structs      | 2     |

  Rule: The longest file and type are measured in lines that aren't empty

    A type's lines include the comments right above it.

    Scenario: The longest file is given by its name alone, and a type's extensions add to it
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        struct Bag {
            let count = 0
            let limit = 9
        }
        """
      And the file Sources/Lib/Till/Till.swift of module Lib:
        """swift
        struct Till {
            let sum = 0
        }

        extension Till {
            var isEmpty: Bool { sum == 0 }
        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count       | value         |
        | longestFile | Till.swift: 6 |
        | longestType | Till: 6       |

    Scenario: A comment at the top of a file counts towards the type below it
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        import Foundation
        struct Bag {
            let limit = 9
        }
        """
      And the file Sources/Lib/Coin.swift of module Lib:
        """swift
        //
        // Coin.swift
        //
        struct Coin {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count       | value   |
        | longestType | Coin: 4 |

    Scenario: Types of one name in two modules add together
      Given the file Sources/App/Page.swift of module App:
        """swift
        struct Page {
        }
        """
      And the file Sources/Lib/Page.swift of module Lib:
        """swift
        struct Page {
        }
        struct Book {
            let pages = 1
        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count       | value         |
        | longestType | Page: 4       |

    # Sitrep takes whichever its dictionary, or the file system, gives first, so this is SwiftStats' own rule.
    Scenario: Of equals, the first file by path and the first type by name
      Given the file Sources/Lib/Till.swift of module Lib:
        """swift
        struct Alarm {}
        """
      And the file Sources/Lib/Bag.swift of module Lib:
        """swift
        struct Bag {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count       | value        |
        | longestFile | Bag.swift: 1 |
        | longestType | Alarm: 1     |

  Rule: Only the types Sitrep sees as top-level are counted

    Scenario: A type in another type or in a func isn't counted, and one in an actor or a closure is
      Sitrep doesn't know actors, so it counts none, and takes what is inside one, or inside a closure, for top-level.

      Given the file Sources/Lib/Till.swift of module Lib:
        """swift
        struct Till {
            struct Drawer {}
            enum Coin {}
        }
        func make() {
            class Helper {}
        }
        actor Clerk {
            enum Shift {}
        }
        let start = {
            class Opener {}
        }
        protocol Priced {}
        extension Till: Priced {}
        extension Till {
            struct Receipt {}
        }
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count      | value |
        | structs    | 1     |
        | classes    | 1     |
        | enums      | 1     |
        | protocols  | 1     |
        | extensions | 2     |

  Rule: Imports are counted by the text after import, the most imported first

    Scenario: Imports in two files
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        import UIKit
        import Foundation
        """
      And the file Sources/Lib/Till.swift of module Lib:
        """swift
        import Observation
        @testable import UIKit
        import struct Foundation.URL
        """
      When SwiftStats counts as Sitrep does
      Then the imports are:
        | module         | count |
        | UIKit          | 2     |
        | Foundation     | 1     |
        | Foundation.URL | 1     |
        | Observation    | 1     |

    Scenario: An import with a comment after it is counted apart
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        import Foundation
        """
      And the file Sources/Lib/Till.swift of module Lib:
        """swift
        import Foundation // For URL
        """
      When SwiftStats counts as Sitrep does
      Then the imports are:
        | module                | count |
        | Foundation            | 1     |
        | Foundation // For URL | 1     |

  Rule: A type is a view by what its own declaration names, and its lines follow its first parent

    UIViewController and UIView count the classes that name them first. SwiftUI.View counts the structs that name View.
    The lines go further. UIKit's include every class whose first parent, or that one's first parent and so on, is one
    of UIKit's own, and structs that wrap one for SwiftUI. SwiftUI's include every struct whose first parent is View, App, ButtonStyle, ShapeStyle,
    ViewModifier or Label. Both include the extensions of those types.

    Scenario: A view controller, a view, and a class below one
      The class below isn't a UIView by name, so it isn't counted as one, but its lines are UIKit's.

      Given the file Sources/Lib/Views.swift of module Lib:
        """swift
        class Page: UIViewController {}
        class Card: UIView {
            let edge = 1
        }
        class BigCard: Card {}
        class Model {}
        extension Card {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count            | value |
        | UIViewController | 1     |
        | UIView           | 1     |
        | uiKitLinesOfCode | 6     |

    Scenario: A struct that lists View counts, and its lines only when View comes first
      Given the file Sources/Lib/Views.swift of module Lib:
        """swift
        struct First: View {}
        struct Second: Equatable, View {}
        struct Third: Equatable {}
        struct Fourth: SwiftUI.View {}
        struct Fifth {}
        extension Fifth: View {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count              | value |
        | SwiftUI.View       | 2     |
        | swiftUILinesOfCode | 1     |

    # Sitrep keeps whichever declaration it reads last, in the file system's order, so this is SwiftStats' own rule.
    # A scan warns when the choice changes a count.
    Scenario: A class declared with two parents follows its first declaration, by path
      Given the file Sources/Lib/iOS/Base.swift of module Lib:
        """swift
        class Base: UIView {}
        """
      And the file Sources/Lib/macOS/Base.swift of module Lib:
        """swift
        class Base: NSView {}
        """
      And the file Sources/Lib/shared/Leaf.swift of module Lib:
        """swift
        class Leaf: Base {}
        """
      When SwiftStats counts as Sitrep does
      Then the counts include:
        | count            | value |
        | uiKitLinesOfCode | 3     |
