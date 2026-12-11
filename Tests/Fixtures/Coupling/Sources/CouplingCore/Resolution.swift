/// Reads a ledger's member without ever naming `Ledger`.
struct Report {
    /// The total.
    func total() -> Int {
        let ledger = makeLedger()
        return ledger.total
    }
}

/// A gearbox mode.
enum Mode {
    case fast, slow
}

/// A gearbox.
struct Gearbox {
    /// The current mode.
    var current = Mode.fast

    /// Selects `mode`.
    func select(_ mode: Mode) -> Int {
        mode == .fast ? 1 : 2
    }
}

/// Uses `Mode`'s cases without naming `Mode`.
struct Engine {
    /// The gearbox.
    let gearbox: Gearbox

    /// Runs.
    func run() -> Int {
        let gear = gearbox.current
        switch gear {
        case .slow:
            return gearbox.select(.fast)
        default:
            return 0
        }
    }
}

/// A flag made from a Boolean literal.
struct Flag: ExpressibleByBooleanLiteral {
    /// Its value.
    let value: Bool

    /// A flag of `value`.
    init(booleanLiteral value: Bool) {
        self.value = value
    }
}

/// A toggle taking a flag.
struct Toggle {
    /// Sets `flag`.
    func set(_ flag: Flag) -> Bool {
        flag.value
    }
}

/// Passes a literal where a `Flag` goes, never naming `Flag`.
struct Settings {
    /// The toggle.
    let toggle: Toggle

    /// Enables.
    func enable() -> Bool {
        toggle.set(true)
    }
}
