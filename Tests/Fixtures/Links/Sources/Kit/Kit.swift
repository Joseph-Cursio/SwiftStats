public func pad(by count: Int) {}
public func pad(by text: String) {}
public func emit(_ event: Event) {}
public func isReady() -> Bool { true }
public func greet<Subject: Speaker>(_ subject: Subject) -> String { subject.speak() }

public struct Event: Sendable {
    public var name: String
    public init(name: String) { self.name = name }
    public init(name: String, times: Int) { self.name = String(repeating: name, count: times) }
    public var shout: String { name.uppercased() }
    public subscript(index: Int) -> Int { index }
    public static func + (lhs: Event, rhs: Event) -> Event { lhs }
    public static func - (lhs: Event, rhs: Event) -> Event { lhs }
}

public struct Meter: Sendable {
    public private(set) var level = 0
    public init(level: Int) { self.level = level }
    public init(gauge: Int) { level = gauge }
    public init(first: Int) { level = first }
    public func read() -> Int { level }
}
