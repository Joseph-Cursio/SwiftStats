public protocol Speaker {
    func speak() -> String
}

extension Speaker {
    public func loud() -> String { speak() + "!" }
}

public struct Dog: Speaker {
    public init() {}
    public func speak() -> String { "woof" }
}

public struct Cat: Speaker {
    public init() {}
    public func speak() -> String { "meow" }
}

open class Shape {
    public init() {}
    open func area() -> Int { 0 }
}

public final class Square: Shape {
    override public func area() -> Int { 4 }
}

public final class Circle: Shape {
    override public func area() -> Int { 3 }
}
