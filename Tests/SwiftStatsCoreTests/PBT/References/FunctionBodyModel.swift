//
//  FunctionBodyModel.swift
//  SwiftStatsCoreTests
//
//  The coupling of a drafted function, from the list of statements it was
//  drafted as: its call keys, its shared-state names and its parameter
//  counts, by definition. It never parses a source, so a fault in how one
//  is read can't pass here. Written from SwiftCodeMetrics' Spec 2.7 (its
//  words on macros), 7.5, 8.1, 8.2, 8.3 and 12.4, sections 2.1 and 2.2 of
//  the M7b design, their settled readings and the signatures of the types.
//  Its author had not read SwiftCodeMetrics' sources, SwiftStats'
//  `FunctionCouplingMapper` or any test of either.
//
//  Readings:
//  - `freeA().chainA()` adds `free.freeA()` and `chain.chainA()`. A call
//    left out (`print(…)`, a local's) is still a call result, so a call
//    made on it is chained.
//  - Base names are counted over the headline's keys alone: `T(…)` and
//    `T.init(…)` have the base name `init`, and `run` called on `self` and
//    on `super` is two keys and one base name.
//  - Every count of calls is of distinct keys; macro expansions are
//    counted each time.
//  - A call's arguments and closures, a chain's first call and a macro's
//    arguments are the body's own code. A nested function's body isn't.
//  - "The function's body" leaves out a default value's calls, so a
//    parameter has none to give.
//  - Open: the words leave out the calls in a pattern and say nothing of
//    what else is there. Here a shared-state name or a macro in a pattern
//    counts.
//  - Open: which name is listed for a static the source writes bare, by
//    `Self`, or by a part of its type's path, or for a global written
//    `Module.name`. The settled reading is the name the source writes,
//    `Config.alpha` for a static. Here that is the `type` and `name` of the
//    draft, one state however often it is reached, and a global's `name`.
//  - Names are compared with `==`, so a draft's should be ASCII.
//

@testable import SwiftStatsCore

/// The coupling of a function drafted as statements.
enum FunctionBodyModel {
    /// What a call is made on, as Spec 7.5 tells its receivers apart.
    indirect enum Receiver: Sendable, Hashable {
        /// A call: `make().name(…)`.
        case call(Call)
        /// Any other expression, and what it holds: `a.b.name(…)`.
        case expression([Statement])
        /// Nothing, after a dot: `.name(…)`.
        case implicitMember
        /// The type itself, called: `Config(…)`. The call's name is unused.
        case initializer(type: String)
        /// A function of the module, unqualified or by the module's name.
        case moduleFunction
        /// `self`, or nothing where the name is an own or inherited member.
        case onSelf
        /// `super`.
        case onSuper
        /// A free function the module doesn't declare but is known.
        case platformFunction
        /// A local, a parameter or a nested function is what is called.
        case scoped
        /// A type: `Config.name(…)`, or bare for a static of that type.
        case type(String)
        /// Nothing, where nothing says what the name is.
        case unresolved
    }

    /// How a variable holds its value.
    enum Storage: Sendable, Hashable, CaseIterable {
        /// A getter: `var name: Int { … }`.
        case computed
        /// A stored `let`.
        case constant
        /// A stored `var`.
        case variable
    }

    /// A mention of something that could be shared state.
    enum Reference: Sendable, Hashable {
        /// A case of an enum: `Endpoint.profile`.
        case enumCase(type: String, name: String)
        /// A global of the module.
        case global(name: String, storage: Storage)
        /// A local or a parameter.
        case local(name: String)
        /// A type's metatype: `Config.self`.
        case metatype(type: String)
        /// A static property of a type the module declares. `isInstance` says
        /// that the type is a class or an actor and the initial value is a
        /// call of its initialiser.
        case moduleStatic(type: String, name: String, storage: Storage, isInstance: Bool)
        /// A static member of a type the module doesn't declare.
        case vendorStatic(type: String, name: String)
    }

    /// One statement, or a part of one.
    indirect enum Statement: Sendable, Hashable {
        /// A call.
        case call(Call)
        /// A closure and its statements.
        case closure([Self])
        /// A freestanding macro's expansion and what its arguments hold.
        case macro([Self])
        /// A nested function's declaration and its statements.
        case nestedFunction([Self])
        /// A pattern written as an expression and what it holds.
        case pattern([Self])
        /// A mention outside a call's callee.
        case reference(Reference)
    }

    /// A call.
    struct Call: Sendable, Hashable {
        /// What it is made on.
        let receiver: Receiver
        /// The name called.
        let name: String
        /// Its arguments' labels, "_" where there is none.
        let labels: [String]
        /// Its trailing closures' labels: the first has none to write, and
        /// is "_".
        let trailing: [String]
        /// What its arguments and trailing closures hold.
        let contents: [Statement]
    }

    /// A call key: two calls with one key are one collaborator.
    struct CallKey: Hashable {
        /// The receiver's kind, by its raw value in the Spec.
        let kind: String
        /// The type's path, for the kind `T` alone.
        let type: String?
        /// The name called.
        let baseName: String
        /// Its labels, "_" where there is none.
        let labels: [String]
    }

    /// What a body holds, before anything is counted.
    struct Findings {
        /// Its call keys.
        var keys: Set<CallKey> = []
        /// How many macros it expands.
        var macroExpansions = 0
        /// The mentions it makes.
        var references: Set<Reference> = []
    }

    /// The functions that only diagnose, which add no key unless the module
    /// declares them (Spec 8.1).
    static let diagnosticFunctions: Set<String> = [
        "assert", "assertionFailure", "debugPrint", "dump", "fatalError", "precondition", "preconditionFailure",
        "print"
    ]
    /// The names that make a singleton of an outside type's static (Spec 8.2).
    static let singletonNames: Set<String> = ["current", "default", "main", "shared", "standard"]
    /// The base name of a type's initialiser.
    static let initializerName = "init"
    /// The kinds counted apart from the headline.
    static let apartKinds: Set<String> = [".", "chain"]

    /// The coupling of a function with a body of its own: a `func`, an
    /// `init`, a `deinit`, an accessor or a shorthand subscript.
    static func coupling(of body: [Statement], parameters: ParameterClause) -> FunctionCoupling {
        let found = findings(in: body)
        return FunctionCoupling(
            status: .computed,
            fanOut: fanOut(of: found),
            parameters: counts(of: parameters),
            common: common(of: found.references)
        )
    }

    /// The coupling of a subscript with explicit accessors, on its own
    /// record: its accessors hold the rest and have no counts.
    static func couplingThroughAccessors(parameters: ParameterClause) -> FunctionCoupling {
        FunctionCoupling(status: .placed, fanOut: nil, parameters: counts(of: parameters), common: nil)
    }

    /// What `body` holds.
    static func findings(in body: [Statement]) -> Findings {
        var found = Findings()
        collect(body, inPattern: false, into: &found)
        return found
    }

    /// The key of `call`, nil when it has none.
    static func key(of call: Call) -> CallKey? {
        guard let kind = kind(of: call.receiver) else {
            return nil
        }
        let labels = call.labels + call.trailing
        switch call.receiver {
        case .platformFunction where diagnosticFunctions.contains(call.name):
            return nil

        case .initializer(let type):
            return CallKey(kind: kind, type: type, baseName: initializerName, labels: labels)

        case .type(let type):
            return CallKey(kind: kind, type: type, baseName: call.name, labels: labels)

        default:
            return CallKey(kind: kind, type: nil, baseName: call.name, labels: labels)
        }
    }

    /// The raw value of a receiver's kind, nil when a call on it has no key.
    private static func kind(of receiver: Receiver) -> String? {
        switch receiver {
        case .call:
            "chain"

        case .expression:
            "?"

        case .implicitMember:
            "."

        case .initializer, .type:
            "T"

        case .moduleFunction, .platformFunction:
            "free"

        case .onSelf:
            "self"

        case .onSuper:
            "super"

        case .scoped:
            nil

        case .unresolved:
            "implicit"
        }
    }

    /// Adds what `statements` hold to `found`. `inPattern` says that they
    /// are in a pattern, where a call tests a value and calls nothing.
    private static func collect(_ statements: [Statement], inPattern: Bool, into found: inout Findings) {
        for statement in statements {
            switch statement {
            case .call(let call):
                collect(call, inPattern: inPattern, into: &found)

            case .closure(let body):
                collect(body, inPattern: inPattern, into: &found)

            case .macro(let arguments):
                found.macroExpansions += 1
                collect(arguments, inPattern: inPattern, into: &found)

            case .nestedFunction:
                continue

            case .pattern(let contents):
                collect(contents, inPattern: true, into: &found)

            case .reference(let reference):
                found.references.insert(reference)
            }
        }
    }

    /// Adds `call`, what it is made on and what it holds to `found`.
    private static func collect(_ call: Call, inPattern: Bool, into found: inout Findings) {
        if inPattern == false, let key = key(of: call) {
            found.keys.insert(key)
        }
        if case .call(let first) = call.receiver {
            collect(first, inPattern: inPattern, into: &found)
        }
        if case .expression(let contents) = call.receiver {
            collect(contents, inPattern: inPattern, into: &found)
        }
        collect(call.contents, inPattern: inPattern, into: &found)
    }

    /// The fan-out columns of what was found.
    private static func fanOut(of found: Findings) -> FunctionCoupling.FanOut {
        let headline = found.keys.filter { apartKinds.contains($0.kind) == false }
        func count(_ kind: String) -> Int {
            found.keys.count { $0.kind == kind }
        }
        return FunctionCoupling.FanOut(
            headline: headline.count,
            implicitMember: count("."),
            chained: count("chain"),
            distinctBaseNames: Set(headline.map(\.baseName)).count,
            macroExpansions: found.macroExpansions,
            byReceiver: CallReceivers(
                onSelf: count("self"),
                onSuper: count("super"),
                type: count("T"),
                free: count("free"),
                implicit: count("implicit"),
                implicitMember: count("."),
                chain: count("chain"),
                unknown: count("?")
            )
        )
    }
}
