//
//  GenericPathGen.swift
//  SwiftStatsCoreTests
//
//  Type paths for `TypeAccessPBT` (`GenericPathDraft`): one to three
//  components from a small pool, each with generic arguments half the
//  time, one to three of them, each built from the closed grammar to a
//  depth of two (an argument of an argument), written spaced or not.
//  Without the engine's `flatMap`, a level draws a shape and three
//  arguments of the level below, and the shape takes the ones it needs.
//  Every choice shrinks toward the first: one component, no arguments,
//  an identifier, spaces.
//

import PropertyBased

/// Generators of type paths with generic arguments.
enum GenericPathGen {
    /// The components' names.
    static let componentNames = ["Box", "Outer", "Inner", "Dictionary", "Pair"]
    /// The identifiers an argument may be.
    static let argumentNames = ["T", "Void", "Int", "U"]
    /// How many components a path has.
    static let componentCount = 1...3
    /// How many generic arguments a list holds (assumed: three).
    static let argumentCount = 1...3
    /// The shapes a level draws: the argument below as it is, `[A]`,
    /// `A?`, `(A, B)`, `() -> A`, `(A) throws -> B`, `Box<...>`.
    static let shapes = 0...boxShape
    /// The shape `[A]`.
    static let arrayShape = 1
    /// The shape `A?`.
    static let optionalShape = 2
    /// The shape `(A, B)`.
    static let pairShape = 3
    /// The shape `() -> A`.
    static let thunkShape = 4
    /// The shape `(A) throws -> B`.
    static let throwingShape = 5
    /// The shape `Box<...>`.
    static let boxShape = 6
    /// The share of components with generic arguments.
    static let genericRate: Float = 0.5

    /// An argument of depth zero: an identifier.
    static let leaf = Pick.element(of: argumentNames).map(GenericArgumentDraft.name).eraseToAny()

    /// An argument of depth up to two.
    static let argument = level(above: level(above: leaf))

    /// One component: a name, and generic arguments half the time.
    static let component = zip(
        Pick.element(of: componentNames),
        argument.array(of: argumentCount).optional(valueRate: genericRate)
    )
    .map { name, arguments in GenericPathDraft.Component(name: name, arguments: arguments ?? []) }

    /// A type path.
    static let paths = zip(component.array(of: componentCount), Gen<Int>.value(in: 0...1))
        .map { components, unspaced in GenericPathDraft(components: components, spaced: unspaced == 0) }

    /// An argument one level above `inner`'s.
    static func level(
        above inner: Generator<GenericArgumentDraft, AnySequence<Any>>
    ) -> Generator<GenericArgumentDraft, AnySequence<Any>> {
        zip(Gen<Int>.value(in: shapes), inner.array(of: argumentCount))
            .map { shape, arguments in built(shape: shape, from: arguments) }
            .eraseToAny()
    }

    /// The argument of shape `shape` (as `shapes` lists them) made from
    /// `arguments`, which holds at least one.
    static func built(shape: Int, from arguments: [GenericArgumentDraft]) -> GenericArgumentDraft {
        let first = arguments[0]
        let last = arguments[arguments.count - 1]
        switch shape {
        case arrayShape:
            return .array(first)

        case optionalShape:
            return .optional(first)

        case pairShape:
            return .pair(first, last)

        case thunkShape:
            return .thunk(first)

        case throwingShape:
            return .throwing(first, last)

        case boxShape:
            return .box(arguments)

        default:
            return first
        }
    }
}
