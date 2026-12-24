Feature: Tests per public function
  How many tests are linked to each public function, once a scan with --coverage has run them. A test is linked to a
  function when its target ran the function and the test refers to it. The coverage build's index says what each test
  refers to: the compiler resolved every call, so it knows which function each one means.

  Two numbers are given. "tests" also counts the tests that reach the function through the helpers and fixtures of
  their target. "direct" counts only those that refer to it themselves. Everything a helper refers to counts for each
  test that uses the helper, whichever part of it the test needs, so a much used one gives a large "tests" that says
  little.

  In every scenario the test targets ran every function. The files under Sources are compiled first, then those under
  Tests, by the Swift compiler Xcode has selected.

  Docs/PRD.md §7.8 gives the whole rule and its known gaps.

  Rule: A call counts for the function it calls, and for no other

    Scenario: Two functions that differ only in a type
      Given the file Sources/Kit/Pad.swift of module Kit:
        """swift
        public func pad(by count: Int) {}
        public func pad(by text: String) {}
        """
      And the file Tests/KitTests/PadTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func padsByCount() { pad(by: 1) }
        @Test func padsByText() { pad(by: "-") }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                   | tests | direct |
        | Kit::func pad(by: Int)     | 1     | 1      |
        | Kit::func pad(by: String)  | 1     | 1      |

    # Names alone can't tell the two apart, so both tests count for both. The report warns when the index wasn't read,
    # and its rule says "by name".
    Scenario: The same functions, when the index can't be read
      Given the file Sources/Kit/Pad.swift of module Kit:
        """swift
        public func pad(by count: Int) {}
        public func pad(by text: String) {}
        """
      And the file Tests/KitTests/PadTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func padsByCount() { pad(by: 1) }
        @Test func padsByText() { pad(by: "-") }
        """
      When SwiftStats links the tests to the functions without an index
      Then the tests of the public functions are:
        | function                   | tests | direct      |
        | Kit::func pad(by: Int)     | 2     | not counted |
        | Kit::func pad(by: String)  | 2     | not counted |

    Scenario: A call that doesn't name the type it calls
      Given the file Sources/Kit/Event.swift of module Kit:
        """swift
        public struct Event {
            public init(name: String) {}
            public static func + (lhs: Event, rhs: Event) -> Event { lhs }
        }

        public func emit(_ event: Event) {}
        """
      And the file Tests/KitTests/EventTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func emits() { emit(.init(name: "a")) }
        @Test func adds() { emit(.init(name: "a") + .init(name: "b")) }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                                                | tests | direct |
        | Kit::Event::init(name: String)                          | 2     | 2      |
        | Kit::Event::static func +(_: Event, _: Event) -> Event  | 1     | 1      |
        | Kit::func emit(_: Event)                                | 2     | 2      |

  Rule: What a test reaches through helpers and fixtures counts, but not as direct

    Scenario: A helper and a stored fixture
      "reads" reads the fixture, so what builds the fixture counts for it. "nothing" uses neither the helper nor the
      fixture.

      Given the file Sources/Kit/Meter.swift of module Kit:
        """swift
        public struct Meter {
            public init(level: Int) {}
            public func read() -> Int { 0 }
            public func reset() {}
        }
        """
      And the file Tests/KitTests/MeterTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        struct MeterTests {
            let meter = Meter(level: 1)

            func check(_ meter: Meter) { meter.reset() }

            @Test func reads() { #expect(meter.read() == 0) }
            @Test func resets() { check(Meter(level: 2)) }
            @Test func nothing() {}
        }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                      | tests | direct |
        | Kit::Meter::func read() -> Int | 1    | 1      |
        | Kit::Meter::func reset()      | 1     | 0      |
        | Kit::Meter::init(level: Int)  | 2     | 1      |

    Scenario: What a suite does before each test
      Swift Testing makes a new MeterTests for each test, but not for a static one.

      Given the file Sources/Kit/Meter.swift of module Kit:
        """swift
        public struct Meter {
            public init(level: Int) {}
        }
        """
      And the file Tests/KitTests/MeterTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        struct MeterTests {
            let meter: Meter

            init() { meter = Meter(level: 1) }

            @Test func first() {}
            @Test func second() {}
            @Test static func third() {}
        }

        @Test func elsewhere() {}
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                     | tests | direct |
        | Kit::Meter::init(level: Int) | 2     | 0      |

  Rule: What decides whether a test runs isn't what it tests

    Scenario: A trait and an argument
      The trait's call doesn't count. The argument's does: the test is run with its value.

      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        public func isReady() -> Bool { true }
        public func levels() -> [Int] { [1, 2] }
        """
      And the file Tests/KitTests/LevelTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test(.enabled(if: isReady()), arguments: levels()) func level(_ level: Int) {}
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                      | tests | direct |
        | Kit::func isReady() -> Bool   | 0     | 0      |
        | Kit::func levels() -> [Int]   | 1     | 1      |

  Rule: A call through a protocol counts for the types the test uses

    Scenario: Two types with the same requirement
      The test names Dog and not Cat, so only Dog's speak counts.

      Given the file Sources/Kit/Speaker.swift of module Kit:
        """swift
        public protocol Speaker {
            func speak() -> String
        }

        public struct Dog: Speaker {
            public init() {}
            public func speak() -> String { "woof" }
        }

        public struct Cat: Speaker {
            public init() {}
            public func speak() -> String { "meow" }
        }
        """
      And the file Tests/KitTests/SpeakerTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func speaks() {
            let speaker: any Speaker = Dog()
            #expect(speaker.speak() == "woof")
        }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                         | tests | direct |
        | Kit::Cat::func speak() -> String | 0     | 0      |
        | Kit::Cat::init()                 | 0     | 0      |
        | Kit::Dog::func speak() -> String | 1     | 1      |
        | Kit::Dog::init()                 | 1     | 1      |

    Scenario: A type that inherits the requirement
      Crate has no volume of its own, so calling it runs Box's. A crate is also made with the initialiser its class
      inherits.

      Given the file Sources/Kit/Crate.swift of module Kit:
        """swift
        public protocol Solid {
            func volume() -> Int
        }

        public protocol Box: Solid {}

        extension Box {
            public func volume() -> Int { 8 }
        }

        open class Container {
            public init(size: Int) {}
        }

        public final class Crate: Container, Box {}
        """
      And the file Tests/KitTests/VolumeTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func measures() {
            let solid: any Solid = Crate(size: 2)
            #expect(solid.volume() == 8)
        }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                       | tests | direct |
        | Kit::Box::func volume() -> Int | 1     | 1      |
        | Kit::Container::init(size: Int) | 1    | 1      |

    Scenario: A type with a function nearer than the inherited one
      QuickLoader runs the load of CachedLoader, its nearest superclass with one, and Large runs its own size instead
      of the protocol's default.

      Given the file Sources/Kit/Loader.swift of module Kit:
        """swift
        public protocol Loader {
            func load() -> Int
            func size() -> Int
        }

        extension Loader {
            public func size() -> Int { 0 }
        }

        open class NetLoader: Loader {
            public init() {}
            open func load() -> Int { 1 }
        }

        open class CachedLoader: NetLoader {
            override open func load() -> Int { 2 }
        }

        public final class QuickLoader: CachedLoader {}

        public struct Large: Loader {
            public init() {}
            public func load() -> Int { 3 }
            public func size() -> Int { 9 }
        }
        """
      And the file Tests/KitTests/NearestTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func loads() {
            let loader: any Loader = QuickLoader()
            #expect(loader.load() == 2)
        }

        @Test func sizes() {
            let loader: any Loader = Large()
            #expect(loader.size() == 9)
        }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                               | tests | direct |
        | Kit::CachedLoader::func load() -> Int  | 1     | 1      |
        | Kit::Large::func load() -> Int         | 0     | 0      |
        | Kit::Large::func size() -> Int         | 1     | 1      |
        | Kit::Large::init()                     | 1     | 1      |
        | Kit::Loader::func size() -> Int        | 0     | 0      |
        | Kit::NetLoader::func load() -> Int     | 0     | 0      |
        | Kit::NetLoader::init()                 | 1     | 1      |

    Scenario: A test double, and a file named for a type
      "forecasts" calls Fake's speak, which calls depth, so depth counts through it. "everySpeaker" names no type that
      has a speak, but its file is named for Cat.

      Given the file Sources/Kit/Speaker.swift of module Kit:
        """swift
        public protocol Speaker {
            func speak() -> Int
        }

        public struct Cat: Speaker {
            public func speak() -> Int { 2 }
        }

        public func depth() -> Int { 1 }
        public func everyone() -> [any Speaker] { [Cat()] }
        """
      And the file Tests/KitTests/FakeTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        struct Fake: Speaker {
            func speak() -> Int { depth() }
        }

        @Test func forecasts() {
            let speaker: any Speaker = Fake()
            #expect(speaker.speak() == 1)
        }
        """
      And the file Tests/KitTests/CatTests.swift of module KitTests:
        """swift
        import Kit
        import Testing

        @Test func everySpeaker() {
            for speaker in everyone() { #expect(speaker.speak() == 2) }
        }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                           | tests | direct |
        | Kit::Cat::func speak() -> Int      | 1     | 1      |
        | Kit::func depth() -> Int           | 1     | 0      |
        | Kit::func everyone() -> [any Speaker] | 1  | 1      |

  Rule: A standard protocol's requirement has no count

    Scenario: An Encodable type
      JSONEncoder calls encode(to:), and no test refers to it, so the report says it is reached generically instead of
      counting no tests. So it is with Equatable, Hashable, Sequence and the like.

      Given the file Sources/Kit/Event.swift of module Kit:
        """swift
        public struct Event: Encodable {
            public init() {}
            public func encode(to encoder: any Encoder) throws {}
            public func encode(to text: String) {}
        }
        """
      And the file Tests/KitTests/EventTests.swift of module KitTests:
        """swift
        import Foundation
        import Kit
        import Testing

        @Test func encodes() throws { _ = try? JSONEncoder().encode(Event()) }
        """
      When SwiftStats links the tests to the functions
      Then the tests of the public functions are:
        | function                                              | tests              | direct      |
        | Kit::Event::func encode(to: String)                   | 0                  | 0           |
        | Kit::Event::func encode(to: any Encoder) throws       | reached generically | not counted |
        | Kit::Event::init()                                    | 1                  | 1           |
