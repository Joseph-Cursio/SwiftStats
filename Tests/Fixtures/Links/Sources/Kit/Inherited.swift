public protocol Solid {
    func volume() -> Int
    var label: String { get }
}

public protocol Box: Solid {}

extension Box {
    public func volume() -> Int { 8 }
    public var label: String { "box" }
}

public struct Crate: Box {
    public init() {}
}

public struct Vase: Box {
    public init() {}
    public func volume() -> Int { 2 }
}

open class Talker {
    public init(name: String) {}
    public func speak() -> String { "hello" }
}

public final class Host: Talker, Speaker {}

open class Engine {
    public init() {}
    open func start() -> Int { 1 }
}

open class Diesel: Engine {
    override open func start() -> Int { 2 }
}

public final class Truck: Diesel {}

public final class Boat: Diesel {
    override public func start() -> Int { 3 }
}

public func depth() -> Int { 1 }
public func warmUp() -> Int { 1 }
public func coolDown() -> Int { 1 }
public func prepare() -> Int { 1 }
public func arrange() -> Int { 1 }
public func unfold() -> Int { 1 }
public func stow() -> Int { 1 }

public protocol Loader {
    func load() -> Int
}

open class NetLoader: Loader {
    public init() {}
    open func load() -> Int { 1 }
    open func save() -> Int { 2 }
}

open class CachedLoader: NetLoader {
    override open func load() -> Int { 2 }
}

public final class QuickLoader: CachedLoader {}

public final class SlowLoader: NetLoader {
    override public func load() -> Int { 3 }
}

public protocol Sized {
    func size() -> Int
}

extension Sized {
    public func size() -> Int { 1 }
}

public struct Small: Sized {
    public init() {}
}

public struct Large: Sized {
    public init() {}
    public func size() -> Int { 9 }
}

public protocol Makeable {
    init(length: Int)
}

open class Frame {
    public init(length: Int) {}
}

open class Panel {
    public init(length: Int) {}
}

public final class Window: Frame, Makeable {}
public final class Door: Panel, Makeable {}

open class Dial {
    public init() {}
    open var turn: Int { get { 1 } set { _ = newValue } }
}

public final class Watched: Dial {
    override public var turn: Int { didSet {} }
}
