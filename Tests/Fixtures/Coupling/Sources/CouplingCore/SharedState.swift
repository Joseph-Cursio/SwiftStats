import Foundation

/// An immutable global.
let fixedLimit = 1

/// A mutable global.
nonisolated(unsafe) var counterOne = 0

/// Another mutable global.
nonisolated(unsafe) var counterTwo = 0

/// Static properties: three immutable, four mutable.
enum Config {
    /// The first immutable static.
    static let alpha = 1
    /// The second.
    static let beta = 2
    /// The third.
    static let gamma = 3
    /// The first mutable static.
    nonisolated(unsafe) static var delta = 4
    /// The second.
    nonisolated(unsafe) static var epsilon = 5
    /// The third.
    nonisolated(unsafe) static var zeta = 6
    /// The fourth.
    nonisolated(unsafe) static var eta = 7
}

/// A singleton.
final class Beacon: Sendable {
    /// The one instance.
    static let shared = Beacon()
}

/// Another singleton.
final class Journal: Sendable {
    /// The one instance.
    static let shared = Journal()
}

/// A third singleton.
final class Vault: Sendable {
    /// The one instance.
    static let shared = Vault()
}

/// Shared state of every kind: one immutable and two mutable globals, three
/// immutable and four mutable statics, three module singletons and two
/// singletons of Foundation's.
struct SharedState {
    /// Reads and writes it all.
    func touch() -> Int {
        counterOne += fixedLimit
        counterTwo += 1
        let statics = Config.alpha + Config.beta + Config.gamma
        Config.delta += Config.epsilon + Config.zeta + Config.eta
        _ = Beacon.shared
        _ = Journal.shared
        _ = Vault.shared
        _ = FileManager.default
        _ = UserDefaults.standard
        return statics
    }
}
