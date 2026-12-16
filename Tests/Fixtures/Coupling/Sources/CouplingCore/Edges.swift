/// Two nested siblings naming each other: one nesting family.
struct Outer {
    /// The first sibling.
    struct InnerA {
        /// Its partners.
        var partners: [InnerB] = []
    }

    /// The second.
    struct InnerB {
        /// Its partners.
        var partners: [InnerA] = []
    }
}

/// Names `Shop` only as the qualifier of `Shop.Item`.
struct Checkout {
    /// The item.
    let item: Shop.Item
}

/// Names `Shop` only as a qualifier, and calls a member of a shop it never
/// names.
struct CheckoutTwo {
    /// The item.
    let item: Shop.Item

    /// Opens a shop.
    func opened() -> Int {
        let shop = makeShop()
        return shop.open()
    }
}

/// A policy.
struct Policy {
    /// Whether it is strict.
    let strict: Bool
}

/// Default values.
enum Defaults {
    /// The default policy.
    static let policy = Policy(strict: true)
}

/// Names `Defaults` only in a default argument.
struct Gate {
    /// Opens under `policy`.
    func open(policy: Policy = Defaults.policy) -> Bool {
        policy.strict
    }
}

/// A token.
struct Token {}

/// A generic wrapper.
struct Wrapper<Payload> {
    /// The payload.
    let payload: Payload
}

/// Names `Token` only in the extension's `where` clause.
extension Wrapper where Payload == Token {
    /// Unwraps.
    func unwrap() -> Int {
        0
    }
}

/// A badge.
struct Badge {}

/// A generic holder.
struct Holder<Content> {
    /// The content.
    let content: Content
}

/// Names `Badge` only as the extended type's generic argument.
extension Holder<Badge> {
    /// A label.
    func label() -> Int {
        1
    }
}

/// A namespace holding a typealias.
enum Registry {
    /// A ledger by another name.
    typealias Store = Ledger
}

/// Holds a ledger spelled through the typealias.
struct Archive {
    /// The store.
    let store: Registry.Store
}

/// A result builder.
@resultBuilder
enum LineBuilder {
    /// Joins the lines.
    static func buildBlock(_ lines: String...) -> [String] {
        lines
    }
}

/// Names `LineBuilder` only as an attribute.
struct Receipt {
    /// The lines.
    @LineBuilder var lines: [String] {
        "one"
    }
}

/// A global actor.
@globalActor
actor DeskActor {
    /// The shared desk.
    static let shared = DeskActor()
}

/// Names `DeskActor` only as an attribute.
struct Teller {
    /// Serves.
    @DeskActor
    func serve() {}
}

/// A property wrapper.
@propertyWrapper
struct Clamped {
    /// The value.
    var wrappedValue: Int
}

/// Names `Clamped` on a stored property, which both sides count.
struct Gauge {
    /// The level.
    @Clamped var level = 1
}

/// Names `Clamped` only on a local variable.
struct Dial {
    /// Reads the level.
    func read() -> Int {
        @Clamped var level = 1
        return level
    }
}
