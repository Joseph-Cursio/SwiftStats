//
//  SpanKind.swift
//  coupling-probe
//
//  What a span of the spans mode is. Each is plain syntax: which of them
//  the compiler counts apart is the checker's business
//  (`Scripts/coverage-check.py`).
//

/// The kind of a `Span`, and what its `name`, `label`, `partner` and `flag`
/// hold. The `flag` of a `case` and of the braces a statement runs is whether
/// their last statement leaves them.
enum SpanKind: String, Encodable {
    /// Where a name an `async let` binds can be read: `name` is that name.
    case asyncLet = "async let"
    /// What a `try` covers: `name` is `?`, `!` or empty.
    case attempt
    /// What an `await` covers.
    case awaited
    /// The braces of a function, initialiser, deinitialiser or accessor.
    case body
    /// A function or subscript call, or a macro's use.
    case call
    /// A `case`'s label, its `where` included: `partner` is the `switch`.
    case caseLabel = "case label"
    /// The braces of a `catch`: `partner` is the `do`.
    case catchBody = "catch body"
    /// One pattern of a `catch`, its `where` included.
    case catchItem = "catch item"
    /// A closure: `flag` when it is a variable's whole initial value,
    /// `name` the function it is an argument of, as written, `label` that
    /// argument's label: `_` for none, nil for a first trailing closure's.
    case closure
    /// A parameter's default value.
    case defaultArgument = "default argument"
    /// The braces of a `defer`.
    case deferBody = "defer body"
    /// The braces of a `do`: `partner` is the `do`.
    case doBody = "do body"
    /// A whole `do` statement with a `catch`: `flag` when one catches
    /// every error.
    case doStatement = "do statement"
    /// A `for`'s `where` clause, or its pattern when that is a `case`'s.
    case forFilter = "for filter"
    /// The braces of a `guard`'s `else`.
    case guardElse = "guard else"
    /// A type's stored property's initial value: `flag` when the property
    /// is lazy, `name` its written type.
    case initialValue = "initial value"
    /// A condition after the first of an `if`, `guard` or `while`, or the
    /// pattern of a first `case` condition.
    case laterCondition = "later condition"
    /// A `return`, `throw`, `break` or `continue`: `name` is the word, and
    /// `flag` whether a label follows it.
    case leave
    /// The braces of a `for` or `while`.
    case loopBody = "loop body"
    /// The `!` of a force unwrap, `try!` or `as!`: `name` is
    /// SwiftProjectLint's rule, `partner` where the expression starts.
    case mark
    /// A member read and not called (`reading.value`): `name` is its name.
    case member
    /// A name read and not called (`count`), which is its `name`.
    case name
    /// What follows an `if`'s `else`: `partner` is the `then`.
    case otherwise
    /// An initialiser's parameter: `label` is its label, `flag` whether its
    /// type is a closure's that isn't `@escaping`, `name` that type when it
    /// is a name, which can stand for one.
    case parameter
    /// The braces of a `repeat`.
    case repeatBody = "repeat body"
    /// The condition of a `repeat`: `partner` is its braces.
    case repeatCondition = "repeat condition"
    /// What a `?.` skips when it finds nil: the rest of its chain, or what
    /// is assigned to the chain.
    case skipped
    /// One statement or declaration of a block.
    case statement
    /// A `case` or `default` of a `switch`, its label included: `partner`
    /// is the `switch`.
    case switchCase = "switch case"
    /// The second side of a `?:`: `partner` is the first.
    case ternaryElse = "ternary else"
    /// The first side of a `?:`.
    case ternaryThen = "ternary then"
    /// The braces an `if` runs.
    case then
    /// A property's `get throws`: `name` is the property.
    case throwingGetter = "throwing getter"
    /// A whole `for try await` loop.
    case throwingLoop = "throwing loop"
    /// A type alias: `label` is what it is called, `name` and `flag` say of
    /// the type it stands for what a `parameter`'s say of its type.
    case typeAlias = "type alias"
}
