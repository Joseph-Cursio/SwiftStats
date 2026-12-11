/// A generic box.
struct Box<Element> {
    /// Its items.
    var items: [Element] = []
}

// A constrained extension whose `where` clause ends in a comma. The
// compiler rejects that comma, so the extension sits in a block no compiler
// builds, whose text the compiler doesn't parse; SwiftSyntax parses it.
#if compiler(>=99.0)
/// Whether the box holds an element.
extension Box where Element: Equatable, {
    /// Whether the box holds `element`.
    func holds(_ element: Element) -> Bool {
        items.contains(element)
    }
}
#endif

/// An extension of `String`.
extension String {
    /// Shouted.
    var shouted: String {
        uppercased()
    }
}

/// The same extended type, qualified, with a nested type.
extension Swift.String {
    /// A tag.
    struct Tag {}
}

/// An extension of `Array` naming `Ledger` in its `where` clause.
extension Array where Element == Ledger {
    /// The ledgers' totals.
    func totals() -> Int {
        reduce(0) { $0 + $1.total }
    }
}

/// A file-scoped type.
private struct Hidden {
    /// Its size.
    let size = 1
}

/// Reads the file-scoped type.
func hiddenSize() -> Int {
    Hidden().size
}
