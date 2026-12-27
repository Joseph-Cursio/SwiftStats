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
        func either(_ isOn: Bool, _ result: Int?) -> Int {
            repeat {
                if isOn { break }
            } while isOn
            if isOn {
                return 1
            } else {
                let found: Int! = result
                return found
            }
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
        _ = either(true, nil)
        """
      # Line 7 ran, but the compiler counts it one time too few for each break that did. That leaves line 25 below 0,
      # though it didn't run.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Retry.swift:7  | tested, unsure |
        | Sources/Kit/Retry.swift:16 | untested       |
        | Sources/Kit/Retry.swift:25 | tested, unsure |

    Scenario: A case that another falls into
      Given the file Sources/Kit/Kinds.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Probe {
            var fails = true
            var value: Int { get throws { if fails { throw Failure() }; return 1 } }
        }
        func catches(_ kind: Int, _ probe: Probe, _ stops: Bool, _ one: Int?) -> Int {
            switch kind {
            case 1:
                do { _ = try probe.value } catch { print(error) }
                fallthrough
            default:
                if stops { return 0 }
                return one!
            }
        }
        func throwsOn(_ kind: Int, _ probe: Probe, _ one: Int?) throws -> Int {
            switch kind {
            case 1:
                _ = try probe.value
                fallthrough
            default:
                return one!
            }
        }
        func repeats(_ kind: Int, _ picks: Bool, _ one: Int?) -> Int {
            switch kind {
            case 1:
                repeat { if picks { break } } while false
                fallthrough
            default:
                return picks ? 1 : one!
            }
        }
        func inIf(_ kind: Int, _ probe: Probe, _ stops: Bool, _ one: Int?) -> Int {
            switch kind {
            #if !KIT_OLD
            case 1:
                do { _ = try probe.value } catch { print(error) }
                fallthrough
            #endif
            default:
                if stops { return 0 }
                return one!
            }
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                      |
        | forceUnwrap | Sources/Kit/Kinds.swift:13 |
        | forceUnwrap | Sources/Kit/Kinds.swift:22 |
        | forceUnwrap | Sources/Kit/Kinds.swift:31 |
        | forceUnwrap | Sources/Kit/Kinds.swift:43 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = catches(1, Probe(), true, nil)
        _ = try? throwsOn(1, Probe(), nil)
        _ = repeats(1, true, nil)
        _ = inIf(1, Probe(), true, nil)
        """
      # The compiler adds the count it gave the fallthrough to that of the case after it. In catches, throwsOn and inIf
      # that is one too many, for the error of a getter, and in repeats one too few, which leaves the second side below
      # 0. What is below 0 settles nothing, whichever rule says why.
      Then the risk markers are:
        | place                      | verdict        |
        | Sources/Kit/Kinds.swift:13 | tested, unsure |
        | Sources/Kit/Kinds.swift:22 | tested, unsure |
        | Sources/Kit/Kinds.swift:31 | tested, unsure |
        | Sources/Kit/Kinds.swift:43 | tested, unsure |

    Scenario: A getter that threw and gives a closure that can throw too
      Given the file Sources/Kit/Machine.swift of module Kit:
        """swift
        struct Failure: Error {}
        struct Machine {
            var fails = true
            var step: () throws -> Int { get throws { if fails { throw Failure() }; return { 1 } } }
            func load() throws -> Int { 1 }
        }
        struct Stairs {
            func step(at index: Int) throws -> Int { index }
            func step() throws -> Int { 1 }
            func climbs(_ one: Int?) throws -> Int { try step() + one! }
        }
        func steps(_ machine: Machine, _ one: Int?) throws -> Int {
            try machine.step() + one!
        }
        func loads(_ machine: Machine, _ one: Int?) throws -> Int {
            try machine.load() + one!
        }
        func climbs(_ stairs: Stairs, _ one: Int?) throws -> Int {
            try stairs.step(at: 1) + one!
        }
        struct Action {
            func callAsFunction() throws -> Int { 1 }
        }
        class Base {
            var act: Action { get throws { throw Failure() } }
        }
        final class Actor: Base {
            func act(_ times: Int) -> Int { times }
            func acts(_ one: Int?) throws -> Int { try act() + one! }
        }
        struct Store {
            var items: [Int] { get throws { [1] } }
        }
        struct Client {
            func items() throws -> [Int] { [1] }
        }
        func counts(_ client: Client, _ one: Int?) throws -> Int {
            try client.items().count + one!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                        |
        | forceUnwrap | Sources/Kit/Machine.swift:10 |
        | forceUnwrap | Sources/Kit/Machine.swift:13 |
        | forceUnwrap | Sources/Kit/Machine.swift:16 |
        | forceUnwrap | Sources/Kit/Machine.swift:19 |
        | forceUnwrap | Sources/Kit/Machine.swift:29 |
        | forceUnwrap | Sources/Kit/Machine.swift:38 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? steps(Machine(), nil)
        _ = try loads(Machine(), 1)
        _ = try climbs(Stairs(), 1)
        _ = try Stairs().climbs(1)
        _ = try? Actor().acts(nil)
        _ = try counts(Client(), 1)
        """
      # The compiler counts an error of the closure, not of the getter. A closure takes no labels, so line 19 calls a
      # function, and line 10 calls the one its own type declares. Line 29 can't call Actor's function, which takes a
      # number, so it calls Base's property, whose type has a throwing callAsFunction. An array has none, so line 38
      # calls a function.
      Then the risk markers are:
        | place                        | verdict        |
        | Sources/Kit/Machine.swift:10 | tested         |
        | Sources/Kit/Machine.swift:13 | tested, unsure |
        | Sources/Kit/Machine.swift:16 | tested         |
        | Sources/Kit/Machine.swift:19 | tested         |
        | Sources/Kit/Machine.swift:29 | tested, unsure |
        | Sources/Kit/Machine.swift:38 | tested         |

    Scenario: The second side of a condition that a loop tests on each turn, or a catch
      Given the file Sources/Kit/Search.swift of module Kit:
        """swift
        func finds(_ list: [Int], _ least: Int?) -> Int {
            var index = 0
            while (index > 1 ? 9 : list[index]) < least! {
                index += 1
            }
            return index
        }
        func skips(_ list: [Int], _ other: Int?) -> Int {
            var index = 0
            while (index == 0 ? 0 : other!) < 1 {
                index += 1
            }
            return index
        }
        func counts(_ list: [Int], _ least: Int?) -> Int {
            var count = 0
            for one in list where one > (count == 0 ? 0 : least!) {
                count += 1
            }
            return count
        }
        func never(_ list: [Int], _ isOn: Bool, _ least: Int?) {
            if isOn {
                while list.count < (list.isEmpty ? 1 : least!) { }
            }
        }
        struct Failure: Error { var code = 1 }
        func load(_ fails: Bool) throws -> Int { if fails { throw Failure() }; return 1 }
        func catches(_ code: Int?) {
            do {
                _ = try load(true)
            } catch let failure as Failure where failure.code == ((try? load(false) * code!) ?? 0) {
                print("caught")
            } catch { }
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                       |
        | forceUnwrap | Sources/Kit/Search.swift:3  |
        | forceUnwrap | Sources/Kit/Search.swift:10 |
        | forceUnwrap | Sources/Kit/Search.swift:17 |
        | forceUnwrap | Sources/Kit/Search.swift:24 |
        | forceUnwrap | Sources/Kit/Search.swift:32 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = skips([1, 2], 3)
        _ = finds([1, 2], 2)
        _ = counts([1, 2], 1)
        never([], false, nil)
        catches(2)
        """
      # Lines 10 and 17 ran on the second turn, but the compiler counts only as many turns there as the loop began. It
      # counts what comes after a call in a catch's where clause as often as the catch's body, which didn't run.
      Then the risk markers are:
        | place                       | verdict        |
        | Sources/Kit/Search.swift:3  | tested         |
        | Sources/Kit/Search.swift:10 | tested, unsure |
        | Sources/Kit/Search.swift:17 | tested, unsure |
        | Sources/Kit/Search.swift:24 | untested       |
        | Sources/Kit/Search.swift:32 | tested, unsure |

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

    Scenario: A result builder in which something threw
      Given the file Sources/Kit/Letter.swift of module Kit:
        """swift
        @resultBuilder enum Report {
            static func buildBlock(_ parts: String...) -> String { parts.joined() }
            static func buildOptional(_ part: String?) -> String { part ?? "" }
            static func buildEither(first part: String) -> String { part }
            static func buildEither(second part: String) -> String { part }
        }
        struct Failure: Error {}
        func load(_ fails: Bool) throws -> String { if fails { throw Failure() }; return "body" }
        @Report func below(_ badge: String?, _ title: String?) throws -> String {
            if let badge {
                badge
            }
            try load(true)
            title!
        }
        @Report func twice(_ isLong: Bool, _ fails: Bool, _ title: String?) throws -> String {
            if isLong {
                if fails {
                    try load(fails)
                } else {
                    "short"
                }
            }
            try load(true)
            title!
        }
        @Report func otherSide(_ isLong: Bool, _ fails: Bool, _ title: String?) throws -> String {
            if isLong {
                let part = if fails { try load(fails) } else { "short" }
                part
            }
            if isLong {
                "long"
            } else {
                title!
            }
        }
        @Report func named(_ stops: Bool, _ title: String?) throws -> String {
            if stops {
                throw Failure()
            }
            let part = title!
            part
        }
        @Report func whole(_ badge: String?, _ title: String?) throws -> String {
            if let badge {
                badge
            }
            try load(false)
            title!
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                       |
        | forceUnwrap | Sources/Kit/Letter.swift:14 |
        | forceUnwrap | Sources/Kit/Letter.swift:25 |
        | forceUnwrap | Sources/Kit/Letter.swift:35 |
        | forceUnwrap | Sources/Kit/Letter.swift:42 |
        | forceUnwrap | Sources/Kit/Letter.swift:50 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = try? below(nil, nil)
        _ = try? twice(true, true, nil)
        _ = try? twice(true, false, nil)
        _ = try? otherSide(true, true, nil)
        _ = try? otherSide(true, false, nil)
        _ = try? named(true, nil)
        _ = try? named(false, "title")
        _ = try? whole("badge", "title")
        """
      # A call threw before the first three, which the compiler counts from the wrong count of the if above them: below
      # 0, which reads as the largest, or too high. It takes the throw in named off twice.
      Then the risk markers are:
        | place                       | verdict        |
        | Sources/Kit/Letter.swift:14 | tested, unsure |
        | Sources/Kit/Letter.swift:25 | tested, unsure |
        | Sources/Kit/Letter.swift:35 | tested, unsure |
        | Sources/Kit/Letter.swift:42 | tested, unsure |
        | Sources/Kit/Letter.swift:50 | tested         |

    Scenario: A do in a defer, and a closure that nothing can reach
      Given the file Sources/Kit/Closing.swift of module Kit:
        """swift
        struct Failure: Error {}
        func load(_ fails: Bool) throws { if fails { throw Failure() } }
        func first(_ one: Int?) {
            defer {
                do {
                    _ = one!
                    try load(false)
                } catch { print(error) }
            }
            print("first")
        }
        func later(_ one: Int?) {
            defer {
                do {
                    try load(true)
                    _ = one!
                } catch { print(error) }
            }
            print("later")
        }
        func never(_ one: Int?) {
            defer {
                do {
                    throw Failure()
                    [1].forEach { _ = $0 + one! }
                } catch { print(error) }
            }
            print("never")
        }
        func either(_ isOn: Bool, _ one: Int?) {
            defer {
                if isOn {
                    print("on")
                } else if one! > 0 {
                    print("off")
                }
            }
            print("either")
        }
        """
      And SwiftProjectLint finds:
        | rule        | place                        |
        | forceUnwrap | Sources/Kit/Closing.swift:6  |
        | forceUnwrap | Sources/Kit/Closing.swift:16 |
        | forceUnwrap | Sources/Kit/Closing.swift:25 |
        | forceUnwrap | Sources/Kit/Closing.swift:34 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        first(1)
        later(nil)
        never(nil)
        either(true, nil)
        """
      # A do is entered whenever the defer is, but what follows a call there may have been skipped, and so may the
      # condition of an else if. The compiler leaves out the closure after the throw.
      Then the risk markers are:
        | place                        | verdict          |
        | Sources/Kit/Closing.swift:6  | tested           |
        | Sources/Kit/Closing.swift:16 | tested, unsure   |
        | Sources/Kit/Closing.swift:25 | no coverage data |
        | Sources/Kit/Closing.swift:34 | tested, unsure   |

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
        class Keeper {
            var make: () -> Int
            init(make: @escaping () -> Int) { self.make = make }
        }
        final class Beside: Keeper, @unchecked Sendable {
            convenience init(make: () -> Int) {
                let made = make()
                self.init(make: { made })
            }
            func use() -> Int { make() }
            static let shared = Beside(make: { 1 })
        }
        class Hidden {
            var total = 0
            init(total: Int) { self.total = total }
            private convenience init(make: @escaping () -> Int) { self.init(total: make()) }
            static func ready() -> Hidden { Hidden(make: { 1 }) }
        }
        final class Seen: Hidden, @unchecked Sendable {
            convenience init(make: () -> Int) { self.init(total: make()) }
            func use() -> Int { total }
            static let shared = Seen(make: { 1 })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Counter.swift:6  |
        | uncheckedSendable | Sources/Kit/Counter.swift:15 |
        | uncheckedSendable | Sources/Kit/Counter.swift:26 |
        | uncheckedSendable | Sources/Kit/Counter.swift:40 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Again.shared.make()
        _ = Same.shared
        _ = Beside.shared.make()
        func calls(_ make: () -> Int) -> Beside { Beside(make: make) }
        _ = calls { 2 }
        _ = Seen.shared
        _ = Hidden.ready()
        """
      # Again's own initialiser keeps the closure, and Same's can only call it. Beside's overrides nothing, so Swift
      # takes the inherited one, which keeps it. Seen inherits no private one.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Counter.swift:6  | tested   |
        | Sources/Kit/Counter.swift:15 | untested |
        | Sources/Kit/Counter.swift:26 | tested   |
        | Sources/Kit/Counter.swift:40 | untested |

    Scenario: A closure given without a label, beside an initialiser that only calls its own
      Given the file Sources/Kit/Client.swift of module Kit:
        """swift
        struct Client: @unchecked Sendable {
            var fetch: (Int) -> Int
            var name = "client"
            func use() -> String { name }
            static let live = Client { $0 + 1 }
        }
        struct Named: @unchecked Sendable {
            var name = "none"
            var onEnd: (() -> Void)?
            func use() -> String { name }
            static let live = Named { $0.name = "live" }
        }
        final class Pair: @unchecked Sendable {
            let load: () -> Int
            let save: () -> Int
            init(load: @escaping () -> Int, save: @escaping () -> Int) {
                self.load = load
                self.save = save
            }
            func use() -> Int { 1 }
            static let live = Pair { 1 } save: { 2 }
        }
        """
      And the file Sources/Kit/Client+Make.swift of module Kit:
        """swift
        extension Client {
            init(make: () -> Client) { self = make() }
        }
        extension Named {
            init(build: (inout Named) -> Void) {
                self.init()
                build(&self)
            }
        }
        extension Pair {
            convenience init(both: () -> Int) {
                let value = both()
                self.init { value } save: { value }
            }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                       |
        | uncheckedSendable | Sources/Kit/Client.swift:1  |
        | uncheckedSendable | Sources/Kit/Client.swift:7  |
        | uncheckedSendable | Sources/Kit/Client.swift:13 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Client.live.fetch(1)
        _ = Client { Client.live }
        _ = Named.live
        _ = Pair.live.load()
        _ = Pair { 3 }
        """
      # Only a property takes the closure of a Client, which has an input. That of a Named has one too, so it isn't
      # for onEnd, and building the Named called it. Only one initialiser of Pair has a save.
      Then the risk markers are:
        | place                       | verdict  |
        | Sources/Kit/Client.swift:1  | tested   |
        | Sources/Kit/Client.swift:7  | untested |
        | Sources/Kit/Client.swift:13 | tested   |

    Scenario: A closure given beside an initialiser that can't be the one meant
      Given the file Sources/Kit/Counter.swift of module Kit:
        """swift
        class Base {
            var total = 0
            init(total: Int) { self.total = total }
            convenience init(make: () -> Int) { self.init(total: make()) }
        }
        final class Private: Base, @unchecked Sendable {
            func use() -> Int { total }
            static let shared = Private(make: { 1 })
        }
        final class Uncompiled: Base, @unchecked Sendable {
            func use() -> Int { total }
            static let shared = Uncompiled(make: { 1 })
        }
        final class Unused: @unchecked Sendable {
            var make: () -> Int
            init(calling make: () -> String) {
                let count = make().count
                self.make = { count }
            }
            func use() -> Int { 1 }
            static let shared = Unused { "made" }
        }
        """
      And the file Sources/Kit/Counter+Make.swift of module Kit:
        """swift
        extension Private {
            private convenience init(make: @escaping () -> Int) { self.init(total: make()) }
        }
        #if KIT_KEEPS
        extension Uncompiled {
            convenience init(make: @escaping () -> Int) { self.init(total: make()) }
        }
        #endif
        extension Unused {
            convenience init(keeping make: @escaping () -> Int) {
                self.init(calling: { "" })
                self.make = make
            }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Counter.swift:6  |
        | uncheckedSendable | Sources/Kit/Counter.swift:10 |
        | uncheckedSendable | Sources/Kit/Counter.swift:14 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Private.shared
        _ = Uncompiled.shared
        _ = Unused.shared.make()
        """
      # Base's initialiser called the first two. Nothing ran the one of Unused that keeps its closure.
      Then the risk markers are:
        | place                        | verdict  |
        | Sources/Kit/Counter.swift:6  | untested |
        | Sources/Kit/Counter.swift:10 | untested |
        | Sources/Kit/Counter.swift:14 | untested |

    Scenario: A closure given for a type that the package doesn't declare, or whose input is Void
      Given the file Sources/Kit/Ranking.swift of module Kit:
        """swift
        import Foundation

        final class Ranking: @unchecked Sendable {
            var order: Comparator?
            init(order: Comparator?) { self.order = order }
            init(descending: () -> Bool) {
                let result: ComparisonResult = descending() ? .orderedDescending : .orderedAscending
                self.order = { _, _ in result }
            }
            func use() -> Int { 1 }
            static let shared = Ranking(order: { _, _ in .orderedSame })
        }
        final class Button: @unchecked Sendable {
            typealias Tap = Void
            let onTap: (Tap) -> Void
            init(onTap: @escaping (Tap) -> Void) { self.onTap = onTap }
            init(onTap: () -> Int) {
                let value = onTap()
                self.onTap = { _ in print(value) }
            }
            func use() -> Int { 1 }
            static let shared = Button(onTap: { print("tap") })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                        |
        | uncheckedSendable | Sources/Kit/Ranking.swift:3  |
        | uncheckedSendable | Sources/Kit/Ranking.swift:13 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Ranking.shared.order?(1, 2)
        _ = Ranking(descending: { true })
        Button.shared.onTap(())
        _ = Button(onTap: { 1 })
        """
      # Nothing in the package says what a Comparator is, so it may be a function's type, and no other initialiser
      # takes a closure for an order. A Tap is Void, so a closure
      # for onTap can be written with no input.
      Then the risk markers are:
        | place                        | verdict |
        | Sources/Kit/Ranking.swift:3  | tested  |
        | Sources/Kit/Ranking.swift:13 | tested  |

    Scenario: A closure given to an initialiser that calls it, beside one that takes the value it gives
      Given the file Sources/Kit/Card.swift of module Kit:
        """swift
        import Foundation

        final class Card: @unchecked Sendable {
            let text: AttributedString
            init(text: AttributedString) { self.text = text }
            convenience init(text: () -> AttributedString) { self.init(text: text()) }
            func use() -> Int { 1 }
            static let sample = Card { AttributedString("hello") }
        }
        final class Label: @unchecked Sendable {
            let title: String
            init<Title: StringProtocol>(title: Title) { self.title = String(title) }
            convenience init(title: () -> String) { self.init(title: title()) }
            func use() -> Int { 1 }
            static let sample = Label(title: { "hello" })
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                     |
        | uncheckedSendable | Sources/Kit/Card.swift:3  |
        | uncheckedSendable | Sources/Kit/Card.swift:11 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Card.sample
        _ = Label.sample
        """
      # Nothing in the package says that an AttributedString or a Title is no function, but the other initialiser
      # surely takes one, and that only calls it.
      Then the risk markers are:
        | place                     | verdict  |
        | Sources/Kit/Card.swift:3  | untested |
        | Sources/Kit/Card.swift:11 | untested |

    Scenario: A superclass that a typealias names with a protocol
      Given the file Sources/Kit/Store.swift of module Kit:
        """swift
        class Base {
            var total = 0
            init(make: () -> Int) { total = make() }
        }
        typealias Named = Base & CustomStringConvertible
        final class Store: Named, @unchecked Sendable {
            var description: String { "store" }
            static let shared = Store { 1 }
        }
        """
      And SwiftProjectLint finds:
        | rule              | place                     |
        | uncheckedSendable | Sources/Kit/Store.swift:6 |
      When SwiftStats judges the risk markers once tests have run:
        """swift
        _ = Store.shared
        """
      # Base's initialiser, which Store inherits, only calls the closure.
      Then the risk markers are:
        | place                     | verdict  |
        | Sources/Kit/Store.swift:6 | untested |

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
