//
//  TypeDraft.swift
//  SwiftStatsCoreTests
//
//  A type `RecordGen.placements` declares, as decisions: the root it is
//  drawn for and its shape (around that root, from the line above it to the
//  line below; around it with a twin of the same range named before or
//  after it, listed after or before it so the array's order and the names'
//  disagree; around it with a twin of its start ending earlier, named after
//  it, so the ends' order and the names' disagree; or over the root's whole
//  file, as an extension holding everything would be).
//

/// A generated type, as decisions.
struct TypeDraft: Sendable, Hashable {
    /// Where a type lies.
    enum Shape: Sendable, Hashable, CaseIterable {
        /// Around its root, from the line above to the line below.
        case around
        /// Around its root, with a twin of its start that ends one column
        /// past the root's end, named after it and listed after it.
        case startTwin
        /// Around its root, with a twin of the same range named after it
        /// and listed before it.
        case twinAfter
        /// Around its root, with a twin of the same range named before it
        /// and listed after it.
        case twinBefore
        /// Over its root's whole file.
        case wholeFile
    }

    /// The index of the root it is drawn for, taken modulo the root count.
    let root: Int
    /// Where it lies.
    let shape: Shape
}
