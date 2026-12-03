//
//  GenericPathDraft.swift
//  SwiftStatsCoreTests
//
//  A type path an extension may name, with generic arguments, as
//  `TypeAccessIndex.unspecialized` reads it: one to three identifier
//  components, each maybe with a list of one to three generic arguments
//  from a closed grammar (an identifier, `[A]`, `A?`, `(A, B)`,
//  `() -> A`, `(A) throws -> B`, or a nested `Box<...>`), written with
//  the spaces Swift's formatter puts in or with none. Its expected form
//  is the components' names joined by `.`: the `>` of a `->` closes no
//  bracket (decided 2026-12-01).
//

import Testing

/// A type path with generic arguments, as an extension may name it.
struct GenericPathDraft: Sendable, CustomTestStringConvertible {
    /// One component of the path.
    struct Component: Sendable {
        /// Its identifier.
        let name: String
        /// Its generic arguments; empty for none.
        let arguments: [GenericArgumentDraft]
    }

    /// The components, outermost first.
    let components: [Component]
    /// Whether the path is written with Swift's usual spaces.
    let spaced: Bool

    /// The path written out.
    var rendered: String {
        components.map { component in
            guard component.arguments.isEmpty == false else {
                return component.name
            }
            let list = component.arguments.map { $0.text(spaced: spaced) }.joined(separator: spaced ? ", " : ",")
            return component.name + "<" + list + ">"
        }
        .joined(separator: ".")
    }

    /// The path without generic arguments: the names joined by `.`.
    var expected: String {
        components.map(\.name).joined(separator: ".")
    }

    /// Every generic argument drafted, at the top of each list.
    var arguments: [GenericArgumentDraft] {
        components.flatMap(\.arguments)
    }

    /// The path as written, in ASCII.
    var testDescription: String {
        PBTTrace.ascii("type path \(rendered.debugDescription)")
    }
}
