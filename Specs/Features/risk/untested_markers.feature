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

    Scenario: A getter that threw under the same try, or in a do whose catch leaves
      Given the file Sources/Kit/Meter.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Meter {
            var value: Int { get throws { throw Failure() } }
        }
        func sum(_ one: Int, _ two: Int) -> Int { one + two }
        func beside(_ meter: Meter, _ one: Int?) throws -> Int {
            return try sum(meter.value, one!)
        }
        func optional(_ meter: Meter, _ one: Int?) -> Int {
            (try? meter.value + one!) ?? 1
        }
        func caught(_ meter: Meter, _ one: Int?) -> Int {
            do { _ = try meter.value } catch { return 0 }
            return one!
        }
        func passed(_ meter: Meter, _ one: Int?) -> Int {
            do { _ = try meter.value } catch { print(error) }
            return one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Meter.swift:7  |
        | forceUnwrap | Sources/Kit/Meter.swift:10 |
        | forceUnwrap | Sources/Kit/Meter.swift:14 |
        | forceUnwrap | Sources/Kit/Meter.swift:18 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? beside(Meter(), nil)
        _ = optional(Meter(), nil)
        _ = caught(Meter(), nil)
        _ = passed(Meter(), 1)
        """
      # The error skipped all but the last, which runs whether or not there was one.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Meter.swift:7  | tested, unsure |
        | Sources/Kit/Meter.swift:10 | tested, unsure |
        | Sources/Kit/Meter.swift:14 | tested, unsure |
        | Sources/Kit/Meter.swift:18 | tested         |

    Scenario: Code with a counter of its own after such an error
      Given the file Sources/Kit/Limit.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Limit {
            var fails = false
            var value: Int { get throws { if fails { throw Failure() }; return 1 } }
        }
        func first(_ limit: Limit, _ one: Int?) throws -> Int {
            let value = try limit.value
            return value > 0 ? one! : 0
        }
        func right(_ limit: Limit, _ one: Int?) throws -> Bool {
            let value = try limit.value
            return value > 0 && one! > 0
        }
        func second(_ limit: Limit, _ one: Int?) throws -> Int {
            let value = try limit.value
            return value < 0 ? 0 : one!
        }
        func outside(_ limit: Limit, _ one: Int?, _ two: Int?) throws -> Bool {
            let value = try limit.value
            return one ?? value == two!
        }
        func inside(_ limit: Limit, _ one: Int?) throws -> Int {
            try limit.fails ? limit.value + one! : 0
        }
        func checked(_ limit: Limit, _ one: Int?) throws {
            let value = try limit.value
            precondition(value > 0, "\(one!)")
            precondition(one! > 0)
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Limit.swift:8  |
        | forceUnwrap | Sources/Kit/Limit.swift:12 |
        | forceUnwrap | Sources/Kit/Limit.swift:16 |
        | forceUnwrap | Sources/Kit/Limit.swift:20 |
        | forceUnwrap | Sources/Kit/Limit.swift:23 |
        | forceUnwrap | Sources/Kit/Limit.swift:27 |
        | forceUnwrap | Sources/Kit/Limit.swift:28 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try first(Limit(), 1)
        _ = try right(Limit(), 1)
        _ = try second(Limit(), 1)
        _ = try outside(Limit(), 1, 1)
        _ = try? inside(Limit(fails: true), nil)
        try checked(Limit(), 1)
        """
      # The first side of a ?:, the right side of && and what precondition is given are counted when they are entered,
      # so no error before them can have skipped what they hold. The second side's count is worked out, and == isn't on
      # the right side of ??.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Limit.swift:8  | tested         |
        | Sources/Kit/Limit.swift:12 | tested         |
        | Sources/Kit/Limit.swift:16 | tested, unsure |
        | Sources/Kit/Limit.swift:20 | tested, unsure |
        | Sources/Kit/Limit.swift:23 | tested, unsure |
        | Sources/Kit/Limit.swift:27 | untested       |
        | Sources/Kit/Limit.swift:28 | tested         |

    Scenario: A getter that threw, read by its bare name beside a call
      Given the file Sources/Kit/Gauge.swift of module Kit:
        """swift
        struct Failure: Error {}
        func checked(_ one: Int) throws -> Int { one }
        struct Gauge {
            var level: Int { get throws { throw Failure() } }
            func property(_ one: Int?) throws -> Int {
                let now = try checked(level)
                return now + one!
            }
            func parameter(_ level: Int, _ one: Int?) throws -> Int {
                let now = try checked(level)
                return now + one!
            }
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Gauge.swift:7  |
        | forceUnwrap | Sources/Kit/Gauge.swift:11 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? Gauge().property(nil)
        _ = try Gauge().parameter(1, 1)
        """
      # A parameter of the same name hides the property.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Gauge.swift:7  | tested, unsure |
        | Sources/Kit/Gauge.swift:11 | tested         |

    Scenario: A return after a do that caught an error, in the same statement
      Given the file Sources/Kit/Probe.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Probe {
            var value: Int { get throws { throw Failure() } }
        }
        func leaves(_ probe: Probe, _ stops: Bool, _ one: Int?) -> Int {
            for _ in 0..<1 {
                do { _ = try probe.value } catch { print(error) }
                if stops { return 0 }
            }
            return one!
        }
        func stays(_ probe: Probe, _ stops: Bool, _ one: Int?) -> Int {
            for _ in 0..<1 {
                if stops { return 0 }
            }
            do { _ = try probe.value } catch { print(error) }
            return one!
        }
        func tries(_ probe: Probe, _ one: Int?) -> Int? {
            do { _ = try probe.value } catch { print(error) }
            return try? one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Probe.swift:10 |
        | forceUnwrap | Sources/Kit/Probe.swift:17 |
        | forceUnwrap | Sources/Kit/Probe.swift:21 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = leaves(Probe(), true, nil)
        _ = stays(Probe(), false, 1)
        _ = tries(Probe(), 1)
        """
      # The compiler counts the error twice after the do, so the return leaves a count above 0.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Probe.swift:10 | tested, unsure |
        | Sources/Kit/Probe.swift:17 | tested         |
        | Sources/Kit/Probe.swift:21 | tested         |

    Scenario: Where else an error can skip code that is counted
      Given the file Sources/Kit/Source.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Source {
            var fails = true
            func load(_ one: Int) throws -> Int { if fails { throw Failure() }; return one }
            var step: () -> Int { get throws { if fails { throw Failure() }; return { 1 } } }
            var level: Int { get throws { if fails { throw Failure() }; return 1 } }
        }
        func cleans(_ source: Source, _ one: Int?) {
            defer { _ = try? source.load(1) + one! }
        }
        func calls(_ source: Source, _ one: Int?) throws -> Int {
            let now = try source.step()
            return now + one!
        }
        func waits(_ source: Source, _ one: Int?) async throws -> Int {
            async let sum = source.level + one!
            return try await sum
        }
        func picks(_ source: Source, _ takes: Bool, _ one: Int?) throws -> Int {
            try takes ? source.level : one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                       |
        | forceUnwrap | Sources/Kit/Source.swift:9  |
        | forceUnwrap | Sources/Kit/Source.swift:13 |
        | forceUnwrap | Sources/Kit/Source.swift:16 |
        | forceUnwrap | Sources/Kit/Source.swift:20 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        cleans(Source(), nil)
        _ = try? calls(Source(), nil)
        _ = try? await waits(Source(), nil)
        _ = try picks(Source(), false, 1)
        """
      # Each of the first three threw before its marker, and is counted as if it hadn't. Only one side of a ?: runs, so
      # the getter in the first can't have skipped the second.
      Then the risk markers are:
        | place                       | verdict        |
        | Sources/Kit/Source.swift:9  | tested, unsure |
        | Sources/Kit/Source.swift:13 | tested, unsure |
        | Sources/Kit/Source.swift:16 | tested, unsure |
        | Sources/Kit/Source.swift:20 | tested         |

    Scenario: A loop whose turn ended by an error that a do caught
      Given the file Sources/Kit/Retry.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Probe {
            var fails = true
            var value: Int { get throws { if fails { throw Failure() }; return 1 } }
        }
        func skips(_ probe: Probe, _ one: Int?) -> Int {
            for _ in 0..<1 {
                do { _ = try probe.value; continue } catch { print(error) }
                return 0
            }
            return one!
        }
        func retries(_ probe: Probe, _ one: Int?) -> Int {
            for _ in 0..<2 {
                do { return try probe.value } catch { print(error) }
            }
            return one!
        }
        func passes(_ probe: Probe, _ stops: Bool, _ one: Int?) -> Int {
            for _ in 0..<1 {
                do { _ = try probe.value } catch { return 0 }
                if stops { return 0 }
            }
            return one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Retry.swift:11 |
        | forceUnwrap | Sources/Kit/Retry.swift:17 |
        | forceUnwrap | Sources/Kit/Retry.swift:24 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = skips(Probe(), nil)
        _ = retries(Probe(), 1)
        _ = passes(Probe(fails: false), false, 1)
        """
      # The compiler counts the continue that the error skipped, so the loop seems to have ended. In retries nothing is
      # counted after the return that threw, and in passes nothing was caught.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Retry.swift:11 | tested, unsure |
        | Sources/Kit/Retry.swift:17 | tested         |
        | Sources/Kit/Retry.swift:24 | tested         |

    Scenario: A call that ends a try?
      Given the file Sources/Kit/Load.swift of module Kit:
        """swift
        struct Failure: Error {}
        func load(_ one: Int) throws -> Int {
            if one < 0 { throw Failure() }
            return one
        }
        func plain(_ one: Int?) -> Int {
            let value = try? load(one!)
            return value ?? 0
        }
        func added(_ one: Int?) -> Int {
            let value = try? load(one!) + 1
            return value ?? 0
        }
        func skipped(_ one: Int?) -> Int {
            let value = try? load(load(-1) + one!)
            return value ?? 0
        }
        func waited(_ one: Int?) async -> Int {
            async let first = load(-1)
            return (try? await load(first + one!)) ?? 0
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/Load.swift:7  |
        | forceUnwrap | Sources/Kit/Load.swift:11 |
        | forceUnwrap | Sources/Kit/Load.swift:15 |
        | forceUnwrap | Sources/Kit/Load.swift:20 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = plain(1)
        _ = added(1)
        _ = skipped(nil)
        _ = await waited(nil)
        """
      Then the risk markers are:
        | place                     | verdict        |
        | Sources/Kit/Load.swift:7  | tested         |
        | Sources/Kit/Load.swift:11 | tested         |
        | Sources/Kit/Load.swift:15 | untested       |
        | Sources/Kit/Load.swift:20 | tested, unsure |

    Scenario: A pattern that is compared only in part
      Given the file Sources/Kit/Shape.swift of module Kit:
        """swift
        enum Shape { case square(Int), round(Int) }
        func isSquare(_ shape: Shape, _ side: Int?) -> Bool {
            if case .square(side!) = shape { return true }
            return false
        }
        func squares(_ shapes: [Shape], _ side: Int?) -> Int {
            var count = 0
            for case .square(side!) in shapes { count += 1 }
            return count
        }
        func isSide(_ size: Int, _ side: Int?) -> Bool {
            if case side! = size { return true }
            return false
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Shape.swift:3  |
        | forceUnwrap | Sources/Kit/Shape.swift:8  |
        | forceUnwrap | Sources/Kit/Shape.swift:12 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = isSquare(.round(1), nil)
        _ = squares([], nil)
        _ = isSide(1, 2)
        """
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Shape.swift:3  | tested, unsure |
        | Sources/Kit/Shape.swift:8  | tested, unsure |
        | Sources/Kit/Shape.swift:12 | tested         |

    Scenario: Code after a repeat that a break ended
      Given the file Sources/Kit/Retry.swift of module Kit:
        """swift
        func retry(_ limit: Int, _ result: Int?) -> Int {
            var count = 0
            repeat {
                count += 1
                if count == limit { break }
            } while count < 5
            return result!
        }
        func never(_ limit: Int, _ result: Int?) -> Int {
            var count = 0
            repeat {
                count += 1
                if count == limit { return 0 }
                if count == 10 { break }
            } while count < 5
            return result!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Retry.swift:7  |
        | forceUnwrap | Sources/Kit/Retry.swift:16 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = retry(2, 1)
        _ = never(2, nil)
        """
      # Line 7 ran, but the compiler counts it one time too few for each break that did.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Retry.swift:7  | tested, unsure |
        | Sources/Kit/Retry.swift:16 | untested       |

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

    Scenario: A result builder with a try
      Given the file Sources/Kit/Report.swift of module Kit:
        """swift
        @resultBuilder enum Report {
            static func buildBlock(_ parts: String...) -> String { parts.joined() }
            static func buildOptional(_ part: String?) -> String { part ?? "" }
        }
        func load() throws -> String { "body" }
        @Report func tryLast(_ badge: String?, _ title: String?) throws -> String {
            if let badge {
                badge
            }
            title!
            try load()
        }
        @Report func tryFirst(_ badge: String?, _ title: String?) throws -> String {
            try load()
            if let badge {
                badge
            }
            title!
        }
        @Report func tryInside(_ badge: String?, _ title: String?) throws -> String {
            if let badge {
                badge
                try load()
            }
            title!
        }
        func plain(_ isDone: Bool, _ title: String?) throws -> String {
            _ = try load()
            if isDone {
                return "done"
            }
            return title!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                       |
        | forceUnwrap | Sources/Kit/Report.swift:10 |
        | forceUnwrap | Sources/Kit/Report.swift:18 |
        | forceUnwrap | Sources/Kit/Report.swift:25 |
        | forceUnwrap | Sources/Kit/Report.swift:32 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? tryLast(nil, "title")
        _ = try? tryFirst(nil, "title")
        _ = try? tryInside(nil, "title")
        _ = try? plain(true, nil)
        """
      Then the risk markers are:
        | place                       | verdict        |
        | Sources/Kit/Report.swift:10 | tested, unsure |
        | Sources/Kit/Report.swift:18 | tested, unsure |
        | Sources/Kit/Report.swift:25 | tested, unsure |
        | Sources/Kit/Report.swift:32 | untested       |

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

    Scenario: A default argument of a local function and a static value of a local type
      Given the file Sources/Kit/Local.swift of module Kit:
        """swift
        func widths() -> Int {
            func pad(_ count: Int, to width: Int = Int("8")!) -> Int { count + width }
            enum Limit {
                static let most = Int("9")!
                static let least = { Int("1")! }()
            }
            return pad(1, to: Limit.least)
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                     |
        | forceUnwrap | Sources/Kit/Local.swift:2 |
        | forceUnwrap | Sources/Kit/Local.swift:4 |
        | forceUnwrap | Sources/Kit/Local.swift:5 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = widths()
        """
      # The function around them ran, but that says nothing of these two. A closure is counted wherever it is.
      Then the risk markers are:
        | place                     | verdict          |
        | Sources/Kit/Local.swift:2 | no coverage data |
        | Sources/Kit/Local.swift:4 | no coverage data |
        | Sources/Kit/Local.swift:5 | tested           |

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

    Scenario: A closure that building the type may have called, by an initialiser in another file
      Given the file Sources/Kit/Counter.swift of module Kit:
        """swift
        final class Counter: @unchecked Sendable {
            let total: Int
            init(total: Int) { self.total = total }
            func use() -> Int { total }
            static let shared = Counter { 1 }
        }
        final class Kept: @unchecked Sendable {
            let make: () -> Int
            init(make: @escaping () -> Int) { self.make = make }
            func use() -> Int { make() }
            static let shared = Kept { 1 }
        }
        """
      And the file Sources/Kit/Counter+Make.swift of module Kit:
        """swift
        typealias Make = () -> Int
        extension Counter {
            convenience init(make: Make) { self.init(total: make()) }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                       |
        | uncheckedSendable | Sources/Kit/Counter.swift:1 |
        | uncheckedSendable | Sources/Kit/Counter.swift:7 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Counter.shared
        _ = Kept.shared.make()
        """
      Then the risk markers are:
        | place                       | verdict  |
        | Sources/Kit/Counter.swift:1 | untested |
        | Sources/Kit/Counter.swift:7 | tested   |

    Scenario: A closure the type keeps, beside an initialiser in another file that takes one for another label
      Given the file Sources/Kit/Service.swift of module Kit:
        """swift
        final class Service: @unchecked Sendable {
            let fetch: (Int) -> Int
            let save: (Int) -> Int
            init(fetch: @escaping (Int) -> Int, save: @escaping (Int) -> Int) {
                self.fetch = fetch
                self.save = save
            }
            static let live = Service(fetch: { $0 + 1 }, save: { $0 + 2 })
        }
        final class Eager: @unchecked Sendable {
            let total: Int
            init(total: Int) { self.total = total }
            func use() -> Int { total }
            static let live = Eager(make: { 1 })
        }
        """
      And the file Sources/Kit/Service+Configure.swift of module Kit:
        """swift
        extension Service {
            convenience init(configure: (inout Int) -> Void) {
                var step = 0
                configure(&step)
                self.init(fetch: { [step] in $0 + step }, save: { $0 })
            }
            convenience init(step: @autoclosure () -> Int) {
                self.init { $0 += step() }
            }
        }
        extension Eager {
            convenience init(make: () -> Int) { self.init(total: make()) }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Service.swift:1  |
        | uncheckedSendable | Sources/Kit/Service.swift:10 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Service.live.fetch(1)
        _ = Eager.live
        """
      # A Service can only have kept its fetch, but building an Eager called its make.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Service.swift:1  | tested   |
        | Sources/Kit/Service.swift:10 | untested |

    Scenario: A closure given to an initialiser that names its type by another typealias
      Given the file Sources/Kit/Counter.swift of module Kit:
        """swift
        typealias Make = () -> Int
        typealias Build = Make
        final class Renamed: @unchecked Sendable {
            let total: Int
            init(make: Build) { total = make() }
            func use() -> Int { total }
            static let shared = Renamed(make: { 1 })
        }
        final class Bracketed: @unchecked Sendable {
            let total: Int
            init(make: (Make)) { total = make() }
            func use() -> Int { total }
            static let shared = Bracketed(make: { 1 })
        }
        final class Kept: @unchecked Sendable {
            let make: () -> Int
            init(make: @escaping (Build)) { self.make = make }
            func use() -> Int { make() }
            static let shared = Kept(make: { 1 })
        }
        final class Hidden: @unchecked Sendable {
            struct Make { let step: () -> Int }
            let make: () -> Int
            init(make: Make) { self.make = make.step }
            init(make: @escaping () -> Int) { self.make = make }
            func use() -> Int { make() }
            static let shared = Hidden(make: { 1 })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Counter.swift:3  |
        | uncheckedSendable | Sources/Kit/Counter.swift:9  |
        | uncheckedSendable | Sources/Kit/Counter.swift:15 |
        | uncheckedSendable | Sources/Kit/Counter.swift:21 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Renamed.shared
        _ = Bracketed.shared
        _ = Kept.shared.make()
        _ = Hidden.shared.make()
        """
      # Building the first two called their closures. In Hidden, Make isn't the typealias but a struct.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Counter.swift:3  | untested |
        | Sources/Kit/Counter.swift:9  | untested |
        | Sources/Kit/Counter.swift:15 | tested   |
        | Sources/Kit/Counter.swift:21 | tested   |

    Scenario: A closure given to an initialiser whose typealias or superclass another module declares
      Given the file Sources/Core/Core.swift of module Core:
        """swift
        public typealias Make = () -> Int
        open class Base {
            public let total: Int
            public init(total: Int) { self.total = total }
            public init(make: Make) { total = make() }
        }
        """
      And the file Sources/Kit/Counter.swift of module Kit:
        """swift
        import Core
        final class Plain: @unchecked Sendable {
            let total: Int
            init(make: Make) { total = make() }
            func use() -> Int { total }
            static let shared = Plain(make: { 1 })
        }
        final class Qualified: @unchecked Sendable {
            let total: Int
            init(make: Core.Make) { total = make() }
            func use() -> Int { total }
            static let shared = Qualified(make: { 1 })
        }
        class Middle: Base { }
        final class Inheriting: Middle, @unchecked Sendable {
            func use() -> Int { total }
            static let shared = Inheriting(make: { 1 })
        }
        final class Own: Middle, @unchecked Sendable {
            let make: () -> Int
            init(make: @escaping Make) {
                self.make = make
                super.init(total: 0)
            }
            func use() -> Int { make() }
            static let shared = Own(make: { 1 })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Counter.swift:2  |
        | uncheckedSendable | Sources/Kit/Counter.swift:8  |
        | uncheckedSendable | Sources/Kit/Counter.swift:15 |
        | uncheckedSendable | Sources/Kit/Counter.swift:19 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Plain.shared
        _ = Qualified.shared
        _ = Inheriting.shared
        _ = Own.shared.make()
        """
      # An Own has an initialiser of its own, so it inherits none, and its own keeps the closure.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Counter.swift:2  | untested |
        | Sources/Kit/Counter.swift:8  | untested |
        | Sources/Kit/Counter.swift:15 | untested |
        | Sources/Kit/Counter.swift:19 | tested   |

    Scenario: A closure given to an initialiser that a class declares again
      Given the file Sources/Kit/Counter.swift of module Kit:
        """swift
        class Base {
            var total = 0
            init(total: Int) { self.total = total }
            convenience init(make: () -> Int) { self.init(total: make()) }
        }
        final class Again: Base, @unchecked Sendable {
            var make: () -> Int = { 0 }
            convenience init(make: @escaping () -> Int) {
                self.init(total: 0)
                self.make = make
            }
            func use() -> Int { make() }
            static let shared = Again(make: { 1 })
        }
        struct Same: @unchecked Sendable {
            typealias Make = () -> Int
            let total: Int
            init(run: Self.Make) { total = run() }
            func use() -> Int { total }
            static let shared = Same(run: { 1 })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Counter.swift:6  |
        | uncheckedSendable | Sources/Kit/Counter.swift:15 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Again.shared.make()
        _ = Same.shared
        """
      # Again's own initialiser takes the place of the inherited one, and keeps the closure. Same's can only call it.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Counter.swift:6  | tested   |
        | Sources/Kit/Counter.swift:15 | untested |

    Scenario: A typealias in a type named like its module
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        struct Kit {
            typealias Make = () -> Int
            final class Inner: @unchecked Sendable {
                let total: Int
                init(make: Make) { total = make() }
                func use() -> Int { total }
                static let shared = Inner(make: { 1 })
            }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                   |
        | uncheckedSendable | Sources/Kit/Kit.swift:3 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Kit.Inner.shared
        """
      Then the risk markers are:
        | place                   | verdict  |
        | Sources/Kit/Kit.swift:3 | untested |

    Scenario: The ways to write a type's own initialiser
      Given the file Sources/Kit/Outer.swift of module Kit:
        """swift
        enum Outer {
            struct Named: @unchecked Sendable {
                var fetch: (Int) -> Int
                static let live = Outer.Named(fetch: { $0 + 1 })
            }
            struct Implicit: @unchecked Sendable {
                var fetch: (Int) -> Int
                static let live: Implicit? = .init(fetch: { $0 + 1 })
            }
            struct Bracketed: @unchecked Sendable {
                var fetch: (Int) -> Int = ({ $0 + 1 })
            }
            struct Called: @unchecked Sendable {
                var total: Int
                init(make: (() -> Int)) { total = make() }
                static let live = Called(make: { 1 })
                func use() -> Int { total }
            }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                      |
        | uncheckedSendable | Sources/Kit/Outer.swift:2  |
        | uncheckedSendable | Sources/Kit/Outer.swift:6  |
        | uncheckedSendable | Sources/Kit/Outer.swift:10 |
        | uncheckedSendable | Sources/Kit/Outer.swift:13 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Outer.Named.live.fetch(1)
        _ = Outer.Implicit.live?.fetch(1)
        _ = Outer.Bracketed().fetch(1)
        _ = Outer.Called.live
        """
      # An initialiser can only call a closure that isn't @escaping, so building a Called ran the last one.
      Then the risk markers are:
        | place                      | verdict  |
        | Sources/Kit/Outer.swift:2  | tested   |
        | Sources/Kit/Outer.swift:6  | tested   |
        | Sources/Kit/Outer.swift:10 | tested   |
        | Sources/Kit/Outer.swift:13 | untested |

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
