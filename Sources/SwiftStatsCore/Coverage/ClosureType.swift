//
//  ClosureType.swift
//  SwiftStatsCore
//
//  What is known of the type of a parameter that takes a closure (PRD §7.8,
//  issues 65 and 146).
//

/// The type of a parameter that takes a closure.
struct ClosureType {
    /// One of which nothing is known, such as another package's or a generic
    /// parameter: it may be a function's, `@escaping` or an optional too, but
    /// seldom is.
    static let unknown = Self(use: .kept, inputs: nil, isFunction: false)

    /// What it can do with the closure.
    let use: ClosureUse
    /// How many inputs the closure must have; nil when not known.
    let inputs: ClosureInputs?
    /// Whether it is surely a function's or an optional of one.
    let isFunction: Bool

    /// The same type where the closure can be kept.
    var kept: Self {
        Self(use: .kept, inputs: inputs, isFunction: isFunction)
    }

    /// The type of a function that does `use` with a closure of `inputs`.
    init(use: ClosureUse, inputs: ClosureInputs?) {
        self.init(use: use, inputs: inputs, isFunction: true)
    }

    /// A type with these facts.
    private init(use: ClosureUse, inputs: ClosureInputs?, isFunction: Bool) {
        self.use = use
        self.inputs = inputs
        self.isFunction = isFunction
    }

    /// Whether a closure with `given` inputs, nil when not known, can be of
    /// this type.
    func takes(_ given: ClosureInputs?) -> Bool {
        guard let given, let inputs else {
            return true
        }
        return given.fit(inputs)
    }
}
