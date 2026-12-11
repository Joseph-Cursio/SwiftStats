/// LCOM4 2: two groups of members over two properties.
struct Split {
    /// The left group's property.
    var left = 0
    /// The right group's property.
    var right = 0

    /// Moves left.
    mutating func moveLeft() { left += 1 }
    /// Reads left.
    func readLeft() -> Int { left }
    /// Moves right.
    mutating func moveRight() { right += 1 }
    /// Reads right.
    func readRight() -> Int { right }
}

/// LCOM4 1: one member joins both properties.
struct Joined {
    /// The head.
    var head = 0
    /// The tail.
    var tail = 0

    /// Both.
    func sum() -> Int { head + tail }
    /// The head alone.
    func headOnly() -> Int { head }
}

/// No LCOM4: a protocol.
protocol Measuring {
    /// A measure.
    func measure() -> Int
}

/// No LCOM4: no stored properties.
struct Stateless {
    /// One.
    func one() -> Int { 1 }
    /// Two.
    func two() -> Int { 2 }
}

/// No LCOM4: a single member.
struct Lonely {
    /// The value.
    var value = 0

    /// Reads it.
    func read() -> Int { value }
}

/// No LCOM4: members that touch no state.
struct Detached {
    /// The value, untouched.
    var value = 0

    /// One.
    func one() -> Int { 1 }
    /// Two.
    func two() -> Int { 2 }
}

/// An enum of three cases.
enum Phase {
    case start, middle, end
}
