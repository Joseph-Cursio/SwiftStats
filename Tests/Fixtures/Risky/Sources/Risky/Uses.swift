/// A cache whose lazy property the tests read.
public final class ReadCache: @unchecked Sendable {
    /// What it holds.
    public private(set) lazy var table = [1: "one"]

    /// A new cache.
    public init() {}
}

/// A cache the tests built, without reading its lazy property.
public final class UnreadCache: @unchecked Sendable {
    /// What it holds.
    public private(set) lazy var table = [1: "one"]

    /// A new cache.
    public init() {}
}

/// A holder the tests built; nothing else of it is code that could run.
public final class Holder: @unchecked Sendable {
    /// What it holds.
    public let value: Int

    /// A holder of `value`.
    public init(_ value: Int) {
        self.value = value
    }
}

/// A holder no test built.
public final class UnbuiltHolder: @unchecked Sendable {
    /// What it holds.
    public var value = 0
}
