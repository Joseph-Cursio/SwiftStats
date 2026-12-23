Feature: Risk markers no test ran
  SwiftProjectLint finds code that can crash (force unwraps, try! and as!) or race (@unchecked Sendable). The report's
  "Risky + untested" lists the functions and types holding such a marker that no test ran, by the coverage of a scan
  with --coverage.

  In every scenario the files are compiled for coverage by the Swift compiler Xcode has selected, and the code under
  "once tests have run" is all that runs.

  Docs/PRD.md §8 gives the whole rule and its known gaps.

  Rule: A crash marker is untested when its own code didn't run, even on a line that did

    Scenario: The side of a condition no test took
      Given the file Sources/Kit/First.swift of module Kit:
        """swift
        func first(_ list: [Int]?) -> Int {
            list == nil ? 0 : list![0]
        }
        func either(_ one: Int?, _ two: Int?, _ flag: Bool) -> Int {
            flag ? one! : two!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/First.swift:2 |
        | forceUnwrap | Sources/Kit/First.swift:5 |
        | forceUnwrap | Sources/Kit/First.swift:5 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = first(nil)
        _ = either(1, nil, true)
        """
      # SwiftProjectLint gives no column, so of the two on line 5 the report can only say that one ran.
      Then the risk markers are:
        | place                     | verdict  |
        | Sources/Kit/First.swift:2 | untested |
        | Sources/Kit/First.swift:5 | untested |
        | Sources/Kit/First.swift:5 | tested   |

    Scenario: A closure nothing called
      Given the file Sources/Kit/Button.swift of module Kit:
        """swift
        struct Button {
            var onTap: (Int?) -> Int = { $0! }
            var title = Int("1")!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Button.swift:2 |
        | forceUnwrap | Sources/Kit/Button.swift:3 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Button()
        """
      Then the risk markers are:
        | place                      | verdict  |
        | Sources/Kit/Button.swift:2 | untested |
        | Sources/Kit/Button.swift:3 | tested   |

    Scenario: A getter that ran beside a setter that didn't
      Given the file Sources/Kit/Level.swift of module Kit:
        """swift
        struct Level {
            var raw: Int? = 1
            var value: Int { get { raw! } set { raw = newValue } }
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/Level.swift:3 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Level().value
        """
      Then the risk markers are:
        | place                     | verdict |
        | Sources/Kit/Level.swift:3 | tested  |

  Rule: A crash marker that code beside it can skip is tested but unsure when the compiler counts the two together

    Scenario: A later condition, code after ?. and a case's pattern
      Given the file Sources/Kit/Skip.swift of module Kit:
        """swift
        func isOrdered(_ one: Int?, _ two: Int?) -> Bool {
            if let one, one < two! { return true }
            return false
        }
        func index(_ list: [Int]?, _ place: Int?) -> Int? {
            list?.index(after: place!)
        }
        func matches(_ one: Int, _ two: Int?) -> Bool {
            switch one {
            case two!: return true
            default: return false
            }
        }
        final class Sum { var total = 0 }
        func add(_ one: Int?, to sum: Sum?) {
            sum?.total += one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/Skip.swift:2  |
        | forceUnwrap | Sources/Kit/Skip.swift:6  |
        | forceUnwrap | Sources/Kit/Skip.swift:10 |
        | forceUnwrap | Sources/Kit/Skip.swift:16 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = isOrdered(nil, nil)
        _ = index(nil, nil)
        _ = matches(1, 2)
        add(nil, to: nil)
        """
      Then the risk markers are:
        | place                     | verdict        |
        | Sources/Kit/Skip.swift:2  | tested, unsure |
        | Sources/Kit/Skip.swift:6  | tested, unsure |
        | Sources/Kit/Skip.swift:10 | tested, unsure |
        | Sources/Kit/Skip.swift:16 | tested, unsure |

    Scenario: Code after an error that no call threw
      Given the file Sources/Kit/Reading.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Reading {
            var value: Int { get throws { throw Failure() } }
            func read() throws -> Int { throw Failure() }
        }
        func byProperty(_ reading: Reading, _ one: Int?) throws -> Int {
            let value = try reading.value
            return value + one!
        }
        func byCall(_ reading: Reading, _ one: Int?) throws -> Int {
            let value = try reading.read()
            return value + one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                        |
        | forceUnwrap | Sources/Kit/Reading.swift:8  |
        | forceUnwrap | Sources/Kit/Reading.swift:12 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? byProperty(Reading(), nil)
        _ = try? byCall(Reading(), nil)
        """
      # The compiler counts the code after a call that threw apart, but not after a getter that did.
      Then the risk markers are:
        | place                        | verdict        |
        | Sources/Kit/Reading.swift:8  | tested, unsure |
        | Sources/Kit/Reading.swift:12 | untested       |

    Scenario: Code after an if with no else in a result builder
      Given the file Sources/Kit/Page.swift of module Kit:
        """swift
        @resultBuilder enum Page {
            static func buildBlock(_ parts: String...) -> String { parts.joined() }
            static func buildOptional(_ part: String?) -> String { part ?? "" }
        }
        @Page func page(_ badge: String?, _ title: String?) -> String {
            if let badge {
                badge
            }
            title!
        }
        @Page func inElse(_ badge: String?, _ isShort: Bool, _ title: String?) -> String {
            if let badge {
                badge
            }
            isShort ? "short" : title!
        }
        @Page func afterOuter(_ badge: String?, _ isLoaded: Bool, _ title: String?) -> String {
            if isLoaded {
                if let badge {
                    badge
                }
            }
            title!
        }
        func plain(_ isDone: Bool, _ title: String?) -> String {
            if isDone {
                return "done"
            }
            return title!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/Page.swift:9  |
        | forceUnwrap | Sources/Kit/Page.swift:15 |
        | forceUnwrap | Sources/Kit/Page.swift:23 |
        | forceUnwrap | Sources/Kit/Page.swift:29 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = page(nil, "title")
        _ = inElse(nil, true, nil)
        _ = afterOuter(nil, true, "title")
        _ = plain(true, nil)
        """
      # Lines 9 and 23 ran and line 15 didn't, but the compiler counts each from the body of an if that wasn't taken.
      Then the risk markers are:
        | place                     | verdict        |
        | Sources/Kit/Page.swift:9  | tested, unsure |
        | Sources/Kit/Page.swift:15 | tested, unsure |
        | Sources/Kit/Page.swift:23 | tested, unsure |
        | Sources/Kit/Page.swift:29 | untested       |

  Rule: Code the compiler counts nowhere has no coverage data

    Scenario: A default argument
      Given the file Sources/Kit/Pad.swift of module Kit:
        """swift
        func pad(_ count: Int, to width: Int = Int("8")!) -> Int { count + width }
        """
      And SwiftProjectLint finds:
        | rule        | place                   |
        | forceUnwrap | Sources/Kit/Pad.swift:1 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = pad(1, to: 2)
        """
      Then the risk markers are:
        | place                   | verdict          |
        | Sources/Kit/Pad.swift:1 | no coverage data |

  Rule: A race marker on a type is untested until one of its functions, lazy properties or stored closures runs

    Scenario: Building an instance isn't using it, but reading a lazy property is
      Given the file Sources/Kit/Cache.swift of module Kit:
        """swift
        final class Read: @unchecked Sendable {
            lazy var table = [1: "one"]
        }
        final class Unread: @unchecked Sendable {
            lazy var table = [1: "one"]
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                     |
        | uncheckedSendable | Sources/Kit/Cache.swift:1 |
        | uncheckedSendable | Sources/Kit/Cache.swift:4 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Read().table
        _ = Unread()
        """
      Then the risk markers are:
        | place                     | verdict  |
        | Sources/Kit/Cache.swift:1 | tested   |
        | Sources/Kit/Cache.swift:4 | untested |

    Scenario: One of the closures a type stores
      Given the file Sources/Kit/Client.swift of module Kit:
        """swift
        struct Used: @unchecked Sendable {
            var fetch: (Int) -> Int
            var save: (Int) -> Int
            static let live = Used(fetch: { $0 + 1 }, save: { $0 + 2 })
        }
        struct Built: @unchecked Sendable {
            var table = { [1: "one"] }()
            var save: (Int) -> Int = { $0 + 2 }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                      |
        | uncheckedSendable | Sources/Kit/Client.swift:1 |
        | uncheckedSendable | Sources/Kit/Client.swift:6 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Used.live.fetch(1)
        _ = Built()
        """
      # Building a Built runs its table's closure, which is called where it is written.
      Then the risk markers are:
        | place                      | verdict  |
        | Sources/Kit/Client.swift:1 | tested   |
        | Sources/Kit/Client.swift:6 | untested |

    Scenario: A function that ran only in part
      Given the file Sources/Kit/Partial.swift of module Kit:
        """swift
        final class Partial: @unchecked Sendable {
            func work(_ isOn: Bool) -> Int {
                if isOn { return 1 }
                return 2
            }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                       |
        | uncheckedSendable | Sources/Kit/Partial.swift:1 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Partial().work(true)
        """
      Then the risk markers are:
        | place                       | verdict |
        | Sources/Kit/Partial.swift:1 | tested  |

    Scenario: A type with nothing but a deinitialiser
      Given the file Sources/Kit/Handle.swift of module Kit:
        """swift
        final class Released: @unchecked Sendable {
            deinit { print("released") }
        }
        final class Unbuilt: @unchecked Sendable {
            deinit { print("released") }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                      |
        | uncheckedSendable | Sources/Kit/Handle.swift:1 |
        | uncheckedSendable | Sources/Kit/Handle.swift:4 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Released()
        """
      Then the risk markers are:
        | place                      | verdict  |
        | Sources/Kit/Handle.swift:1 | tested   |
        | Sources/Kit/Handle.swift:4 | untested |

    # Reading or setting a stored property runs no code of the type's own, so building one is all coverage can see.
    Scenario: Building an instance is enough when the type has nothing else to run
      Given the file Sources/Kit/Box.swift of module Kit:
        """swift
        final class Built: @unchecked Sendable {
            var value = 0
        }
        final class Unbuilt: @unchecked Sendable {
            var value = 0
        }
        struct Client: @unchecked Sendable {
            var fetch: (Int) -> Int = { $0 + 1 }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                   |
        | uncheckedSendable | Sources/Kit/Box.swift:1 |
        | uncheckedSendable | Sources/Kit/Box.swift:4 |
        | uncheckedSendable | Sources/Kit/Box.swift:7 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        Built().value = 1
        _ = Client()
        """
      # The client's closure is something else to run, and nothing called it.
      Then the risk markers are:
        | place                   | verdict  |
        | Sources/Kit/Box.swift:1 | tested   |
        | Sources/Kit/Box.swift:4 | untested |
        | Sources/Kit/Box.swift:7 | untested |
