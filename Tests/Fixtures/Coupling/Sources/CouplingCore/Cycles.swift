/// One of two types naming each other.
struct Ping {
    /// Its partners.
    var pongs: [Pong] = []
}

/// The other.
struct Pong {
    /// Its partners.
    var pings: [Ping] = []
}

/// One of a second pair naming each other.
struct Tick {
    /// Its partners.
    var tocks: [Tock] = []
}

/// The other.
struct Tock {
    /// Its partners.
    var ticks: [Tick] = []
}

/// The first of three types in a cycle that an extension member closes.
struct Lead {
    /// What follows.
    var middles: [Middle] = []
}

/// The second.
struct Middle {
    /// What follows.
    var trails: [Trail] = []
}

/// The third.
struct Trail {}

extension Trail {
    /// Back to the first.
    func back() -> Lead {
        Lead()
    }
}
