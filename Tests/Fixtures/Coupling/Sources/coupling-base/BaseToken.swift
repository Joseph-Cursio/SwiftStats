/// The token `CouplingUI` names through `CouplingCore`'s re-export, without
/// importing this module.
public struct BaseToken {
    /// The token's value.
    public let value: Int

    /// A token of `value`.
    public init(value: Int) {
        self.value = value
    }
}
