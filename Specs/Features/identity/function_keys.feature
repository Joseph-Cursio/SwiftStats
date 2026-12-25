Feature: Function keys
  Every metric SwiftStats takes is attached to a function by its key. The key is how one scan's function is found again
  in the next, so it is meant to hold what tells a function from every other (its module, its type, its name, and
  everything Swift lets overloads differ by) and to leave out what changes while the function stays the same: its body,
  its comments, its layout and, unless it is private or extends what names something private, its file. Two functions
  that still share a key each get their place added to it, and the scan warns.

  A change to a key's text changes the keys of stored functions. A snapshot from before the change then no longer
  matches one from after it, so a scenario that starts failing here is a decision to take, not a text to correct.

  Docs/PRD.md §6.1 gives the rules and §6.1a says what counts as a function.

  Rule: A key names the module, the type, the declaration and the types in its signature

    Scenario: A free function has no type
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func area(width: Double, height: Double) -> Double { width * height }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::func area(width: Double, height: Double) -> Double"

    Scenario Outline: The argument labels are in the key and the parameter names aren't: <declaration>
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Bag {
            <declaration>
        }
        """
      When SwiftStats collects the functions
      Then the key is "<key>"

      Examples:
        | declaration                                     | key                                     |
        | func index(after i: Int) -> Int { i + 1 }       | Lib::Bag::func index(after: Int) -> Int |
        | func index(after spot: Int) -> Int { spot + 2 } | Lib::Bag::func index(after: Int) -> Int |
        | func index(after: Int) -> Int { after + 1 }     | Lib::Bag::func index(after: Int) -> Int |
        | func index(of value: Int) -> Int? { nil }       | Lib::Bag::func index(of: Int) -> Int?   |
        | func index(_ value: Int) -> Int? { nil }        | Lib::Bag::func index(_: Int) -> Int?    |

    Scenario: Overloads have different keys
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func load() {}
        func load() async {}
        func load() -> Int { 1 }
        func load(_ id: Int) {}
        func load(id: Int) {}
        func load(id: Int...) {}
        func load(id: String) {}
        func load<Item>(id: Item) {}
        func load<Item: Equatable>(id: Item) {}
        func load<Item>(id: Item) where Item: Hashable {}
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func load()                                      |
        | Lib::func load() async                                |
        | Lib::func load() -> Int                               |
        | Lib::func load(_: Int)                                |
        | Lib::func load(id: Int)                               |
        | Lib::func load(id: Int...)                            |
        | Lib::func load(id: String)                            |
        | Lib::func load<Item>(id: Item)                        |
        | Lib::func load<Item: Equatable>(id: Item)             |
        | Lib::func load<Item>(id: Item) where Item: Hashable   |

    Scenario Outline: What a function throws is in the key: <effects>
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func load(id: Int) <effects> -> Int { id }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::func load(id: Int) <effects> -> Int"

      Examples:
        | effects                    |
        | throws                     |
        | throws(CancellationError)  |
        | async throws               |

    Scenario: Static and class members
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        class Sum {
            func reset() {}
            static func reset() {}
            class func make() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Sum::func reset()        |
        | Lib::Sum::static func reset() |
        | Lib::Sum::class func make()   |

    # Scans before 2026-12-22 left out both spaces where the code had only one, so the stored keys of such functions
    # changed: PRD §6.1.
    Scenario Outline: Uneven spaces around an operator don't change the key: <written>
      Swift takes `&` with a space after it only, and `==` with a space on either side only.
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func load<Item>(_ item: Item) where <written> {}
        """
      When SwiftStats collects the functions
      Then the key is "Lib::func load<Item>(_: Item) where <key>"

      Examples:
        | written                             | key                                 |
        | Item: Sequence & Equatable          | Item: Sequence & Equatable          |
        | Item: Sequence&Equatable            | Item: Sequence & Equatable          |
        | Item: Sequence& Equatable           | Item: Sequence & Equatable          |
        | Item: Sequence, Item.Element == Int | Item: Sequence, Item.Element == Int |
        | Item: Sequence, Item.Element==Int   | Item: Sequence, Item.Element == Int |
        | Item: Sequence, Item.Element ==Int  | Item: Sequence, Item.Element == Int |
        | Item: Sequence, Item.Element== Int  | Item: Sequence, Item.Element == Int |

    Scenario: Operators, by where they stand
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Sum {
            static prefix func - (sum: Sum) -> Sum { sum }
            static func - (left: Sum, right: Sum) -> Sum { left }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Sum::static prefix func -(_: Sum) -> Sum  |
        | Lib::Sum::static func -(_: Sum, _: Sum) -> Sum |

    # Scans before 2026-12-24 took the names for labels, so the stored key of nearly every operator changed: PRD §6.1.
    Scenario Outline: An operator's operands have no labels, so their names aren't in the key: <operands>
      Swift takes these for the same function.

      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Sum {
            static func + (<operands>) -> Sum { Sum() }
        }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::Sum::static func +(_: Sum, _: Sum) -> Sum"

      Examples:
        | operands              |
        | left: Sum, right: Sum |
        | lhs: Sum, rhs: Sum    |
        | _: Sum, _: Sum        |

    Scenario: Initialisers, deinitialisers and subscripts
      A subscript's parameter has a label only when it is written with two names.

      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        class Shelf {
            init(size: Int) {}
            init?(name: String) { nil }
            deinit {}
            subscript(index: Int) -> Int { index }
            subscript(row row: Int) -> Int { row }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Shelf::init(size: Int)              |
        | Lib::Shelf::init?(name: String)          |
        | Lib::Shelf::deinit                       |
        | Lib::Shelf::subscript(_: Int) -> Int     |
        | Lib::Shelf::subscript(row: Int) -> Int   |

    Scenario: Accessors are keyed by their property, and a subscript's under the subscript
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Dial {
            var half: Int { 2 }
            var turn: Int {
                get { 1 }
                set {}
            }
            var mark: Int = 0 {
                willSet {}
                didSet {}
            }
            static var top: Int { 9 }
            subscript(step: Int) -> Int {
                get { step }
                set {}
            }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Dial::var half: Int { get }                |
        | Lib::Dial::var turn: Int { get }                |
        | Lib::Dial::var turn: Int { set }                |
        | Lib::Dial::var mark: Int { willSet }            |
        | Lib::Dial::var mark: Int { didSet }             |
        | Lib::Dial::static var top: Int { get }          |
        | Lib::Dial::subscript(_: Int) -> Int             |
        | Lib::Dial::subscript(_: Int) -> Int / { get }   |
        | Lib::Dial::subscript(_: Int) -> Int / { set }   |

  Rule: What a function's identity doesn't depend on stays out of its key

    Scenario Outline: A key is the same however the function is <changed>
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Bag {
            <declaration>
        }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::Bag::func take(count: Int)"

      Examples:
        | changed                    | declaration                                               |
        | written                    | func take(count: Int) {}                                  |
        | given another body         | func take(count: Int) { print(count) }                    |
        | given a default argument   | func take(count: Int = 1) {}                              |
        | made public                | public func take(count: Int) {}                           |
        | made mutating              | mutating func take(count: Int) {}                         |
        | given an attribute         | @inlinable func take(count: Int) {}                       |
        | commented                  | /* takes */ func take(count: /* how many */ Int) { /**/ } |
        | spaced out                 | func  take ( count :Int )  { }                            |

    Scenario: A signature split over lines, with a comma after its last parameter
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        /// Pairs two values.
        func pair<
            First,
            Second,
        >(
            first: First,
            second: [Second],
        ) -> (
            First,
            Second
        )? {
            nil
        }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::func pair<First, Second>(first: First, second: [Second]) -> (First, Second)?"

    # Scans before 2026-12-01 kept this comma. Leaving it out changed the stored keys of every function whose where
    # clause, or whose extension's where clause, ends in one (PRD §6.1). Swift 6.4's compiler refuses such a comma;
    # swift-syntax, which SwiftStats reads with, takes it.
    Scenario: A comma that ends a where clause
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func same<Item>(_ items: [Item]) where Item: Equatable, Item: Sendable, {}
        extension Array where Element: Equatable, {
            func same() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func same<Item>(_: [Item]) where Item: Equatable, Item: Sendable |
        | Lib::Array where Element: Equatable::func same()                      |

  Rule: A member is keyed under the whole path of its type

    Scenario: Nested types, and extensions of them
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        enum Shop {
            struct Till {
                func open() {}
            }
        }
        extension Shop.Till {
            func close() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Shop.Till::func open()  |
        | Lib::Shop.Till::func close() |

    Scenario: An extension's where clause is part of the path
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        extension Array where Element == Int {
            func total() -> Int { 0 }
        }
        extension Array where Element == Double {
            func total() -> Int { 0 }
        }
        extension Array {
            func total() -> Int { 0 }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Array where Element == Int::func total() -> Int    |
        | Lib::Array where Element == Double::func total() -> Int |
        | Lib::Array::func total() -> Int                         |

    Scenario: Two modules may declare the same function
      Given the file Sources/Lib/Names.swift of module Lib:
        """swift
        func name() -> String { "" }
        """
      And the file Sources/App/Names.swift of module App:
        """swift
        func name() -> String { "" }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func name() -> String |
        | App::func name() -> String |

  Rule: The file is in the key only of what is private to it or extends what names something private

    Scenario Outline: A function that isn't private keeps its key when it moves to <file>
      Given the file <file> of module Lib:
        """swift
        func visible() {}
        struct Bag {
            func take() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func visible()    |
        | Lib::Bag::func take()  |

      Examples:
        | file                      |
        | Sources/Lib/Old.swift     |
        | Sources/Lib/Sub/New.swift |

    Scenario Outline: A private function is keyed by its file, <file>
      Given the file <file> of module Lib:
        """swift
        private func hidden() {}
        fileprivate func shared() {}
        struct Bag {
            private func take() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func hidden() @ <file>    |
        | Lib::func shared() @ <file>    |
        | Lib::Bag::func take() @ <file> |

      Examples:
        | file                      |
        | Sources/Lib/Old.swift     |
        | Sources/Lib/Sub/New.swift |

    Scenario: A member of a private type or extension is keyed by its file too
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        private struct Page {
            func turn() {}
        }
        extension Page {
            func fold() {}
        }
        struct Book {}
        private extension Book {
            func open() {}
        }
        extension Book {
            func close() {}
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Page::func turn() @ Sources/Lib/File.swift |
        | Lib::Page::func fold() @ Sources/Lib/File.swift |
        | Lib::Book::func open() @ Sources/Lib/File.swift |
        | Lib::Book::func close()                         |

    Scenario: A property whose setter alone is private, private(set), isn't keyed by its file
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Till {
            private(set) var sum: Int {
                get { 0 }
                set {}
            }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Till::var sum: Int { get } |
        | Lib::Till::var sum: Int { set } |

    Scenario Outline: A member of an extension that names something private is keyed by its file: <extension>
      Another file can write the same extension and mean a private Coin of its own.

      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        struct Purse<Money> {}
        private struct Coin {}
        private struct Stack<Money> {}
        private protocol Shiny {}
        private typealias Change = Int
        extension <extension> {
            func total() -> Int { 1 }
        }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::<extension>::func total() -> Int @ Sources/Lib/Bag.swift"

      Examples:
        | extension                              |
        | Array where Element == Coin            |
        | Array where Element: Sendable & Shiny  |
        | Array where Element == Change          |
        | Purse<Coin>                            |
        | [Coin]                                 |
        | Stack<Int>                             |
        | Lib.Coin                               |

    Scenario: Two files that each extend an array of their own private type
      Each key is the one its file gives alone, so adding a file changes no other's.

      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        private struct Coin {}
        extension Array where Element == Coin {
            func total() -> Int { count }
        }
        """
      And the file Sources/Lib/Till.swift of module Lib:
        """swift
        private struct Coin {}
        extension Array where Element == Coin {
            func total() -> Int { count + 1 }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Array where Element == Coin::func total() -> Int @ Sources/Lib/Bag.swift  |
        | Lib::Array where Element == Coin::func total() -> Int @ Sources/Lib/Till.swift |

    # The two are different functions, as each file means another module's Coin. Only what the files import tells that,
    # which a key doesn't hold.
    Scenario: Two functions that share a key all the same have their files added
      Given the file Sources/Lib/Bag.swift of module Lib:
        """swift
        import struct Euro.Coin
        extension Array where Element == Coin {
            func total() -> Int { count }
        }
        """
      And the file Sources/Lib/Till.swift of module Lib:
        """swift
        import struct Dollar.Coin
        extension Array where Element == Coin {
            func total() -> Int { count + 1 }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Array where Element == Coin::func total() -> Int @ Sources/Lib/Bag.swift  |
        | Lib::Array where Element == Coin::func total() -> Int @ Sources/Lib/Till.swift |

  Rule: A function declared inside other code is keyed under it

    Scenario: A function in a function, and a method of a type in one
      The file is named once, by the outer function, however private the inner ones are.

      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        private func outer() {
            func inner() {}
            struct Local {
                private func method() {}
            }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func outer() @ Sources/Lib/File.swift                          |
        | Lib::func outer() @ Sources/Lib/File.swift / func inner()           |
        | Lib::func outer() @ Sources/Lib/File.swift / Local::func method()   |

    Scenario: Functions of one name in two blocks of a function are numbered from the second
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        func open(wide: Bool) {
            if wide {
                func path() -> String { "a" }
            } else {
                func path() -> String { "b" }
            }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func open(wide: Bool)                              |
        | Lib::func open(wide: Bool) / func path() -> String      |
        | Lib::func open(wide: Bool) / func path() -> String #2   |

    Scenario: A function in a stored property's initial value, or in an attribute's argument
      Neither is a member of the type, so neither can be taken for one of the same name.

      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        struct Host {
            let first: Int = { func helper() -> Int { 1 }; return helper() }()
            @Wrapped({ func helper() -> Int { 2 }; return helper() }) static var worn: Int
            func helper() -> Int { 3 }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Host::let first: Int = <initializer> / func helper() -> Int      |
        | Lib::Host::static var worn: Int <attributes> / func helper() -> Int   |
        | Lib::Host::func helper() -> Int                                       |

    # Scans before 2026-12-24 read width() in the closure as a member of Shape.Pad, so the two shared a key.
    Scenario: A function in the default value of an enum case
      It is no member of the enum's nested type of that name.

      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        enum Shape {
            case circle(radius: Int = {
                struct Pad {
                    func width() -> Int { 1 }
                }
                return Pad().width()
            }())
            struct Pad {
                func width() -> Int { 3 }
            }
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::Shape::case circle <default> / Pad::func width() -> Int |
        | Lib::Shape.Pad::func width() -> Int                          |

    Scenario: A file's top-level code is one function, keyed by its file
      Given the file Sources/Tool/main.swift of module Tool:
        """swift
        func greet() {}
        greet()
        do {
            func greet() {}
            greet()
        }
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Tool::<top-level code> @ Sources/Tool/main.swift                  |
        | Tool::func greet()                                                |
        | Tool::<top-level code> @ Sources/Tool/main.swift / func greet()   |

  Rule: The condition of an #if is in the key of what it holds

    Every branch is read, since SwiftStats never evaluates a condition.

    Scenario: The branches of an #if
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        #if os(macOS)
        func home() {}
        #elseif os(iOS) || os(tvOS)
        func home() {}
        #else
        func home() {}
        #endif
        """
      When SwiftStats collects the functions
      Then the keys are:
        | Lib::func home() #if os(macOS)                                    |
        | Lib::func home() #if !(os(macOS)) && (os(iOS) \|\| os(tvOS))      |
        | Lib::func home() #if !(os(macOS)) && !(os(iOS) \|\| os(tvOS))     |

    Scenario: An #if inside another
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        #if DEBUG
        struct Log {
            #if os(macOS)
            func write() {}
            #endif
        }
        #endif
        """
      When SwiftStats collects the functions
      Then the key is "Lib::Log::func write() #if DEBUG && os(macOS)"

  Rule: Only code with a body has a key

    Scenario: Closures and protocol requirements have none, and a protocol extension's functions do
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        protocol Priced {
            var price: Int { get }
            func discount() -> Int
        }
        extension Priced {
            func discount() -> Int { 0 }
        }
        let twice: (Int) -> Int = { $0 * 2 }
        """
      When SwiftStats collects the functions
      Then the key is "Lib::Priced::func discount() -> Int"

    Scenario: Code passed to a freestanding macro has none
      Given the file Sources/Lib/File.swift of module Lib:
        """swift
        #Preview {
            func helper() {}
        }
        """
      When SwiftStats collects the functions
      Then there are no keys
