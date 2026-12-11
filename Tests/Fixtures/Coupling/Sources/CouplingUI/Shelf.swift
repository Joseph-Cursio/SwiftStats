import CouplingCore

/// Holds a `BaseToken`, which `CouplingCore` re-exports: this module never
/// imports `coupling_base`.
struct TokenShelf {
    /// The token.
    let token: BaseToken
}

/// An extension of `Array` in this module, a second `Array` group.
extension Array where Element == Theme {
    /// The number of themes.
    var themeCount: Int {
        count
    }
}
