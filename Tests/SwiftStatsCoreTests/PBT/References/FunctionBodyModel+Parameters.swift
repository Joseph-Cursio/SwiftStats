//
//  FunctionBodyModel+Parameters.swift
//  SwiftStatsCoreTests
//
//  The parameter counts of a drafted function, by the definitions of
//  SwiftCodeMetrics' Spec 8.3. Its author had read what
//  `FunctionBodyModel.swift` lists, and no source or test of the product.
//
//  Readings:
//  - The counts overlap: an escaping closure is a closure, and any
//    parameter can have a default value. `func name()` has a list, so its
//    counts are 0 and not nil.
//  - A closure is what is left when attributes, optionals, one pair of
//    parentheses at a time and the module's own typealiases are taken off,
//    in any order and as often as they come. A closure in an array or a
//    tuple of two is none, nor is one behind an outside typealias.
//  - It escapes when an `@escaping` or an optional was taken off, an
//    optional inside a typealias too.
//  - Open: a variadic closure (`(() -> Void)...`) escapes in Swift, but the
//    words name only `@escaping` and optionals. Here it is a closure that
//    doesn't escape.
//  - Open: the words take off `OptionalTypeSyntax`, which `T!` and
//    `Optional<T>` aren't, so neither is in `ParameterType`.
//

@testable import SwiftStatsCore

extension FunctionBodyModel {
    /// A parameter's type, as it is written.
    indirect enum ParameterType: Sendable, Hashable {
        /// A typealias the module declares, and what it stands for.
        case alias(Self)
        /// A type under `@autoclosure`, `@Sendable` or the like.
        case attributed(Self)
        /// A type under `@escaping`.
        case escaping(Self)
        /// A function type: `(Int) -> Int?`.
        case function
        /// An optional: `T?`.
        case optional(Self)
        /// A type in parentheses, a tuple of one.
        case parenthesised(Self)
        /// Any other type: a name, an array, a tuple of two, an outside
        /// typealias.
        case plain
    }

    /// A parameter.
    struct Parameter: Sendable, Hashable {
        /// Whether it has a default value.
        let isDefaulted: Bool
        /// Whether it ends in `...`.
        let isVariadic: Bool
        /// Whether its type is written after `inout`.
        let isInOut: Bool
        /// Its type, without the `inout` and the `...`.
        let type: ParameterType
    }

    /// Whether a declaration has a parameter list, and what is in it.
    enum ParameterClause: Sendable, Hashable {
        /// No list: an accessor, a `deinit`.
        case absent
        /// A list, which may be empty.
        case listed([Parameter])
    }

    /// The counts of `clause`, nil when there is no list.
    static func counts(of clause: ParameterClause) -> ParameterKinds? {
        guard case .listed(let parameters) = clause else {
            return nil
        }
        return ParameterKinds(
            defaulted: parameters.count(where: \.isDefaulted),
            variadic: parameters.count(where: \.isVariadic),
            inOut: parameters.count(where: \.isInOut),
            closure: parameters.count { isClosure($0.type) },
            escapingClosure: parameters.count { isClosure($0.type) && isEscaping($0.type) }
        )
    }

    /// Whether a function type is left of `type`.
    private static func isClosure(_ type: ParameterType) -> Bool {
        switch type {
        case .function:
            true

        case .plain:
            false

        case .alias(let inner), .attributed(let inner), .escaping(let inner), .optional(let inner),
            .parenthesised(let inner):
            isClosure(inner)
        }
    }

    /// Whether an `@escaping` or an optional is taken off `type`.
    private static func isEscaping(_ type: ParameterType) -> Bool {
        switch type {
        case .escaping, .optional:
            true

        case .function, .plain:
            false

        case .alias(let inner), .attributed(let inner), .parenthesised(let inner):
            isEscaping(inner)
        }
    }
}
