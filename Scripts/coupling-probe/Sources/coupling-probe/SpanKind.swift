//
//  SpanKind.swift
//  coupling-probe
//
//  What a span of the spans mode is. Each is plain syntax: which of them
//  the compiler counts apart is the checker's business
//  (`Scripts/coverage-check.py`).
//

/// The kind of a `Span`, and what its `name`, `label`, `partner`, `flag`
/// and `modifiers` hold. The `flag` of a `case` and of the braces a
/// statement runs is whether their last statement leaves them.
enum SpanKind: String, Encodable {
    /// Where a name an `async let` binds can be read: `name` is that name.
    case asyncLet = "async let"
    /// What a `try` covers: `name` is `?`, `!` or empty. Or the value of an
    /// `async let`, which needs no `try`: `name` is `async`.
    case attempt
    /// What an `await` covers, or the value of an `async let`, which needs
    /// none.
    case awaited
    /// The braces of a function, initialiser, deinitialiser or accessor.
    case body
    /// A function or subscript call, or a macro's use.
    case call
    /// The name or member a function call calls: `name` is its name, `flag`
    /// whether it is a member, `label` what of when that is a name,
    /// `partner` where the call ends, `arguments` what it is given.
    case called
    /// A `case`'s label, its `where` included: `partner` is the `switch`.
    case caseLabel = "case label"
    /// The braces of a `catch`: `partner` is the `do`.
    case catchBody = "catch body"
    /// One pattern of a `catch`, its `where` included.
    case catchItem = "catch item"
    /// A closure: `flag` when it is a variable's whole initial value,
    /// `name` the function it is an argument of, as written, `label` that
    /// argument's label: `_` for none, nil for a first trailing closure's,
    /// `arguments` and `inputs` all the call is given, and `count` how many
    /// come before.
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
    /// A `fallthrough`.
    case fallsThrough = "fallthrough"
    /// A `for`'s `where` clause, or its pattern when that is a `case`'s.
    case forFilter = "for filter"
    /// A function, which is its `name`. One in another function has the
    /// `flag`, and its span is the block whose code can call it. `arguments`
    /// are its parameters' labels, each with a `=` when a call may leave it
    /// out and a `*` when it takes any number, then a `/` and its type in
    /// `short` (`WrittenType`), and `modifiers` is `throws` when it can.
    case function
    /// The braces of a `guard`'s `else`.
    case guardElse = "guard else"
    /// An `import`: `name` is the module, `label` the one declaration of it
    /// that is imported, nil for all, `modifiers` is `testable` for a
    /// `@testable` one, and `flag` whether what imports this file's module
    /// gets it too (`@_exported`).
    case importedModule = "import"
    /// An initialiser: `label` is its labels (`get:_:`), and `modifiers` its
    /// modifiers, with those of the extension it is in when none of its own
    /// says who can use it; `flag` whether it is in an `#if`.
    case initialiser
    /// A type's stored property's initial value: `flag` when the property
    /// is lazy, `name` its written type.
    case initialValue = "initial value"
    /// A statement with a label, which is its `label`.
    case labelled = "labelled statement"
    /// A condition after the first of an `if`, `guard` or `while`, or the
    /// pattern of a first `case` condition.
    case laterCondition = "later condition"
    /// A `return`, `throw`, `break` or `continue`: `name` is the word, and
    /// `label` the one after it.
    case leave
    /// A type alias in a function or closure, from there to its block's end:
    /// it has what a `typeAlias` has.
    case localAlias = "local alias"
    /// Where a name can be read that a function or closure binds: a
    /// variable, parameter or capture, or part of a pattern. `name` is it.
    case localName = "local name"
    /// The braces of a `for` or `while`.
    case loopBody = "loop body"
    /// The `!` of a force unwrap, `try!` or `as!`: `name` is
    /// SwiftProjectLint's rule, `partner` where the expression starts.
    case mark
    /// A member read and not called (`reading.value`): `name` is its name.
    case member
    /// A name read and not called (`count`), which is its `name`.
    case name
    /// An operator, with its operand when it has only one: `name` is it.
    case operation = "operator"
    /// What follows an `if`'s `else`: `partner` is the `then`.
    case otherwise
    /// An initialiser's parameter: `partner` is the initialiser, `label` its
    /// label, `flag` whether its type is a closure's that isn't `@escaping`,
    /// `name` that type when it is a name, which can stand for one, and
    /// `modifiers` the `words` of its `WrittenType`, with `default` when it
    /// has a default value and `variadic` when it takes any number,
    /// `count` that type's `inputs` and `arguments` its `onlyInput`.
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
    /// A stored property that a struct's own initialiser can set: `label` is
    /// its name, `name`, `modifiers`, `count` and `arguments` what a
    /// `parameter`'s are, with `builder` for one with a result builder's
    /// attribute, by its name.
    case storedProperty = "stored property"
    /// A class: `label` is its name, and `name` the first type it inherits.
    case subclass = "class"
    /// A `case` or `default` of a `switch`, its label included: `partner`
    /// is the `switch`.
    case switchCase = "switch case"
    /// The second side of a `?:`: `partner` is the first.
    case ternaryElse = "ternary else"
    /// The first side of a `?:`.
    case ternaryThen = "ternary then"
    /// What a loop tests on each turn, a `while`'s conditions or a `for`'s
    /// pattern or `where` clause, or a `catch` of an error: `partner` is the
    /// loop or `do`.
    case tested
    /// The braces an `if` runs.
    case then
    /// A property's `get throws`: `name` is the property, `label` its type
    /// when that is a name, `modifiers` the `words` of its `WrittenType`, and
    /// `count` how many parameters a function type has.
    case throwingGetter = "throwing getter"
    /// A whole `for try await` loop.
    case throwingLoop = "throwing loop"
    /// A type alias: `label` is what it is called, `name`, `flag`, `count`
    /// and `arguments` say of the type it stands for what a `parameter`'s say
    /// of its, and `modifiers` are as an `initialiser`'s, with those words.
    /// Or a generic type of a type, or an associated one, which can stand for
    /// any: `modifiers` is `generic`.
    case typeAlias = "type alias"
    /// The braces of a type, extension or protocol.
    case typeBody = "type body"
}
