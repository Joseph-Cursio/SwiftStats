//
//  CrossCheckWorldDraft.swift
//  SwiftStatsCoreTests
//
//  A `CrossCheckWorld` with no cause planted, as decisions, which
//  `CrossCheckWorldGen.world(_:)` builds. Every decision's plainest value is
//  its least, and any combination of them is a world.
//
//  The production targets are in layers: the base, which imports no other,
//  the middle and maybe a top. `Shape` says which imports which. Which name
//  is which layer is drawn, so the order the targets are listed in and the
//  order they depend in disagree.
//

/// A consistent world, as decisions.
struct CrossCheckWorldDraft: Hashable, Sendable {
    /// The targets and their imports.
    struct Package: Hashable, Sendable {
        /// The production targets and the imports between them.
        let shape: Shape
        /// Which name is which layer, taken modulo the orders there are.
        let order: Int
        /// Which production targets the test target imports, as the bits of
        /// a number from 1, taken over the layers there are.
        let tested: Int
        /// Imports of other packages' modules, each a number that gives the
        /// importer and the module.
        let outside: [Int]
        /// The facts that must give no item, as the bits of a number, in
        /// `CrossCheckWorldGen.Quiet`'s order.
        let quiet: Int
    }

    /// The layers there are, and which imports which. The top imports the base
    /// in each shape that has one.
    enum Shape: CaseIterable, Hashable, Sendable {
        /// The base, and a middle that imports it.
        case pair
        /// A middle and a top that import the base and not each other.
        case fork
        /// A middle that imports the base, and a top that imports both.
        case chain
        /// Two targets that import no other, the second in the middle's place,
        /// and a top that imports both. Only here can a target that another
        /// imports, and that imports none, lack an import it may have. One side
        /// having that import changes the target's own `instability`.
        case twoBases
    }

    /// The base target's types.
    struct Base: Hashable, Sendable {
        /// How many types at its top level have no edge, before the pairs
        /// `Crowd` adds.
        let idleCount: Int
        /// The first of their names in the pool.
        let firstIdle: Int
        /// How many types are nested in `Outer`.
        let nestedCount: Int
        /// How many types the first path goes through. The second goes
        /// through three.
        let pathLength: Int
        /// Whether the first path goes through a nested type.
        let isPathNested: Bool
        /// Its cycle of two types.
        let loop: Loop
    }

    /// What stands close together, or has one name.
    struct Crowd: Hashable, Sendable {
        /// How many of the base's names each other target declares again.
        let twins: Int
        /// How many types the first target that imports the base nests in its
        /// extension of the base's `Outer`.
        let grouped: Int
        /// What stands on one line.
        let line: Line
        /// Whether a private type stands in another type's file.
        let hasHidden: Bool
        /// Whether a type has an extension under an `#if`.
        let hasGuarded: Bool
        /// How many functions have a local type: a method, then a free
        /// function.
        let locals: Int
        /// How the functions of the world are named: those two first, and then
        /// in turn each that an entry adds and says nothing of.
        let namings: [FunctionNaming]
    }

    /// The base's cycle that both sides have.
    enum Loop: CaseIterable, Hashable, Sendable {
        /// None.
        case absent
        /// One that no path leads to.
        case apart
        /// One that the first path leads to.
        case joined
    }

    /// The declarations on one line of the base.
    enum Line: CaseIterable, Hashable, Sendable {
        /// None.
        case absent
        /// A type and an extension of it.
        case extended
        /// Two types.
        case two
    }

    /// Its targets and imports.
    let package: Package
    /// Its base target's types.
    let base: Base
    /// Its crowded places.
    let crowd: Crowd
}
