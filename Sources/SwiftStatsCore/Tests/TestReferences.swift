//
//  TestReferences.swift
//  SwiftStatsCore
//
//  What a test, or a test helper, writes (M5): in its body, its parameter
//  clause and its `@Test` arguments, the names a public function's link to
//  its tests is read from, a heuristic labelled as one. The paths of the
//  names it writes tell which types it names, and by what qualifier.
//  The members it reads link accessors. The calls, with their labels, link
//  functions and initialisers. The operators it uses, the functions it
//  names without a call and the names it declares itself serve property
//  tests only (§7.11). Names are kept without the backticks an
//  escaped identifier is written with, and records' names are compared the
//  same way (`unescaped(_:)`).
//

/// The names one test or helper writes, reads as members and calls.
struct TestReferences: Equatable, Sendable {
    /// No references.
    static let empty = Self(paths: [], members: [], calls: [], operators: [], values: [], locals: [])

    /// The paths of the names written, their components joined by `.`:
    /// each identifier written alone (`x`, `f(…)`, `T`), each chain of
    /// names rooted in one (`a.b.c` gives `a.b` and `a.b.c`), and each type
    /// written (`A.B` gives `A` and `A.B`); generic arguments are dropped
    /// and operators are not names. A member of the enclosing type read on
    /// `self`, `Self` or `super` is `Self.name`.
    let paths: Set<String>
    /// The names read as members: `x.name`, `.name`, `T.name`, each
    /// component of a key path (`\.name`, `\T.name`), and a member called
    /// with no argument labels (`x.name()`, `x.name(1)`), which may call the
    /// closure a property holds.
    let members: Set<String>
    /// The calls, and the unapplied references written with labels.
    let calls: Set<CallReference>
    /// The operators used, prefix, infix and postfix.
    let operators: Set<String>
    /// The paths written without a call or labels, which may name a function
    /// (`[Names.bare, fold].map(…)`): those of `paths` that are such an
    /// expression, and `.name` for an implicit member.
    let values: Set<String>
    /// The names declared in it: its variables, its closures' and functions'
    /// parameters, and the functions nested in it. A bare name among them is
    /// theirs.
    let locals: Set<String>

    /// The names `paths` alone.
    static func naming(_ paths: Set<String>) -> Self {
        Self(paths: paths, members: [], calls: [], operators: [], values: [], locals: [])
    }

    /// `name` without the pair of backticks an escaped identifier is
    /// written with (`` `default` `` is `default`), as the references hold
    /// it.
    static func unescaped(_ name: String) -> String {
        let inner = name.dropFirst().dropLast()
        guard name.hasPrefix("`"), name.hasSuffix("`"), inner.isEmpty == false else {
            return name
        }
        return String(inner)
    }

    /// These references with each call of the enclosing type resolved to
    /// the type at `typePath`, its components (`CallReference.resolvingSelf(as:)`).
    func resolvingSelf(as typePath: [String]) -> Self {
        guard typePath.isEmpty == false else {
            return self
        }
        return Self(
            paths: paths,
            members: members,
            calls: Set(calls.map { $0.resolvingSelf(as: typePath) }),
            operators: operators,
            values: values,
            locals: locals
        )
    }

    /// These references and `other`'s.
    func union(_ other: Self) -> Self {
        Self(
            paths: paths.union(other.paths),
            members: members.union(other.members),
            calls: calls.union(other.calls),
            operators: operators.union(other.operators),
            values: values.union(other.values),
            locals: locals.union(other.locals)
        )
    }
}
