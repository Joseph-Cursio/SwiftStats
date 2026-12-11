/// A subscript with explicit accessors, a shorthand subscript, and a stored
/// closure whose initialiser SwiftCodeMetrics records apart.
struct Grid {
    /// The cells.
    private var cells = [0, 0, 0, 0]

    /// A closure property with an initialiser.
    let render: () -> Int = { 3 }

    /// A cell, through `get` and `set`.
    subscript(index: Int) -> Int {
        get { cells[index] }
        set { cells[index] = newValue }
    }

    /// A cell by row and column, shorthand.
    subscript(row row: Int, column column: Int) -> Int {
        cells[row * 2 + column]
    }
}
