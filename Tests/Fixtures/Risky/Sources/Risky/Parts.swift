/// Crash markers in part of a line: code of a region of its own, on a line
/// the tests ran.
public enum Parts {
    /// Run with nil only: nothing unwrapped the list.
    public static func firstElement(_ list: [Int]?) -> Int {
        list == nil ? 0 : list![0]
    }

    /// Run with `flag` true: one of its two force unwraps ran.
    public static func either(_ first: Int?, _ second: Int?, _ flag: Bool) -> Int {
        flag ? first! : second!
    }

    /// Run with a first value: the right side of its `??` didn't run.
    public static func fallback(_ first: Int?, _ second: Int?) -> Int {
        first ?? second!
    }

    /// Run with nil: its force cast didn't run.
    public static func cast(_ value: Any?) -> Int {
        value == nil ? 0 : value as! Int
    }

    /// Run with a number: its `try!` didn't run, though its `!` did.
    public static func parsed(_ text: String?, _ number: Int?) -> Int {
        text == nil ? number! : try! Settings.parse(text ?? "")
    }

    /// Run with nil: a later condition has no region of its own, so its
    /// force unwrap reads as tested.
    public static func laterCondition(_ first: Int?, _ second: Int?) -> Int {
        if let first, first > second! { return first }
        return 0
    }

    /// Run with an empty list: its closure ran for no element.
    public static func total(_ values: [Int?]) -> Int {
        values.reduce(0) { $0 + $1! }
    }
}
