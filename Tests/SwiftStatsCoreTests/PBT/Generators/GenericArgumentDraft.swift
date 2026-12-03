//
//  GenericArgumentDraft.swift
//  SwiftStatsCoreTests
//
//  A generic argument of a drafted type path (`GenericPathDraft`), from a
//  closed grammar: an identifier, `[A]`, `A?`, `(A, B)`, `() -> A`,
//  `(A) throws -> B`, or a nested `Box<...>`, written with Swift's usual
//  spaces or with none.
//

/// A generic argument of a drafted type path.
indirect enum GenericArgumentDraft: Hashable, Sendable {
    /// `[A]`.
    case array(Self)
    /// `Box<A, ...>`, a generic nested in an argument.
    case box([Self])
    /// An identifier.
    case name(String)
    /// `A?`.
    case optional(Self)
    /// `(A, B)`.
    case pair(Self, Self)
    /// `(A) throws -> B`.
    case throwing(Self, Self)
    /// `() -> A`.
    case thunk(Self)

    /// Whether the argument holds a `->`.
    var hasArrow: Bool {
        switch self {
        case .name:
            return false

        case .array(let inner), .optional(let inner):
            return inner.hasArrow

        case let .pair(first, second):
            return first.hasArrow || second.hasArrow

        case .thunk, .throwing:
            return true

        case .box(let arguments):
            return arguments.contains(where: \.hasArrow)
        }
    }

    /// Whether the argument holds a nested generic, `Box<...>`.
    var hasNestedGeneric: Bool {
        switch self {
        case .name:
            return false

        case .array(let inner), .optional(let inner), .thunk(let inner):
            return inner.hasNestedGeneric

        case let .pair(first, second), let .throwing(first, second):
            return first.hasNestedGeneric || second.hasNestedGeneric

        case .box:
            return true
        }
    }

    /// The argument written out, with Swift's usual spaces when `spaced`
    /// is set, else with none.
    func text(spaced: Bool) -> String {
        let comma = spaced ? ", " : ","
        let arrow = spaced ? " -> " : "->"
        switch self {
        case .name(let name):
            return name

        case .array(let inner):
            return "[" + inner.text(spaced: spaced) + "]"

        case .optional(let inner):
            return inner.text(spaced: spaced) + "?"

        case let .pair(first, second):
            return "(" + first.text(spaced: spaced) + comma + second.text(spaced: spaced) + ")"

        case .thunk(let result):
            return "()" + arrow + result.text(spaced: spaced)

        case let .throwing(argument, result):
            let effect = spaced ? " throws" : "throws"
            return "(" + argument.text(spaced: spaced) + ")" + effect + arrow + result.text(spaced: spaced)

        case .box(let arguments):
            return "Box<" + arguments.map { $0.text(spaced: spaced) }.joined(separator: comma) + ">"
        }
    }
}
