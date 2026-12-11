/// The superclass `Receivers` calls through `super`.
class ReceiverBase {
    /// Prepares.
    func prepare() {}

    /// Finishes.
    func finish() {}
}

/// Calls of every receiver kind, each kind with its own number of distinct
/// call keys: self 1, super 2, type 3, free 4, implicit 5, implicit member
/// 6, chain 7, unknown 8; and one macro expansion. A free `tally()` and an
/// unknown-receiver `tally()` share a base name.
final class Receivers: ReceiverBase {
    /// A gadget: the one `self` call, and the base of every chain.
    func assemble() -> Gadget {
        Gadget()
    }

    /// The calls.
    func calls(_ item: Gadget) -> Int {
        let chained = assemble().chainOne() + assemble().chainTwo() + assemble().chainThree()
            + assemble().chainFour() + assemble().chainFive() + assemble().chainSix() + assemble().chainSeven()
        super.prepare()
        super.finish()
        let typed = Counter().value + Counter.make().value + Meter.read()
        let free = freeOne() + freeTwo() + freeThree() + tally()
        let implicit = baseOne() + baseTwo() + baseThree() + baseFour() + baseFive()
        let picks: [Pick] = [.one(), .two(), .three(), .four(), .five(), .six()]
        let unknown = item.partOne() + item.partTwo() + item.partThree() + item.partFour() + item.partFive()
            + item.partSix() + item.partSeven() + item.tally()
        _ = #fileID
        return chained + typed + free + implicit + picks.count + unknown
    }
}

/// The receiver of the unknown and chained calls.
struct Gadget {
    /// The first part.
    func partOne() -> Int { 1 }
    /// The second part.
    func partTwo() -> Int { 2 }
    /// The third part.
    func partThree() -> Int { 3 }
    /// The fourth part.
    func partFour() -> Int { 4 }
    /// The fifth part.
    func partFive() -> Int { 5 }
    /// The sixth part.
    func partSix() -> Int { 6 }
    /// The seventh part.
    func partSeven() -> Int { 7 }
    /// A tally, named as the free `tally()` is.
    func tally() -> Int { 8 }
    /// The first chained call.
    func chainOne() -> Int { 1 }
    /// The second.
    func chainTwo() -> Int { 2 }
    /// The third.
    func chainThree() -> Int { 3 }
    /// The fourth.
    func chainFour() -> Int { 4 }
    /// The fifth.
    func chainFive() -> Int { 5 }
    /// The sixth.
    func chainSix() -> Int { 6 }
    /// The seventh.
    func chainSeven() -> Int { 7 }
}

/// A counter, made by its initialiser and by a static factory.
struct Counter {
    /// Its value.
    var value = 0

    /// A counter.
    static func make() -> Counter {
        Counter()
    }
}

/// A meter read through a static function.
enum Meter {
    /// A reading.
    static func read() -> Int { 1 }
}

/// Values made by implicit-member calls.
struct Pick {
    /// The first.
    static func one() -> Pick { Pick() }
    /// The second.
    static func two() -> Pick { Pick() }
    /// The third.
    static func three() -> Pick { Pick() }
    /// The fourth.
    static func four() -> Pick { Pick() }
    /// The fifth.
    static func five() -> Pick { Pick() }
    /// The sixth.
    static func six() -> Pick { Pick() }
}

/// A module free function.
func freeOne() -> Int { 1 }

/// The second.
func freeTwo() -> Int { 2 }

/// The third.
func freeThree() -> Int { 3 }

/// A free tally.
func tally() -> Int { 4 }
