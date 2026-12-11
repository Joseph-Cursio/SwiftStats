//
//  ParameterKinds.swift
//  SwiftStatsCore
//
//  The five parameter kinds SwiftCodeMetrics counts and SwiftStats
//  doesn't (M7b, design §2.1–§2.2). SwiftCodeMetrics' total isn't kept:
//  it equals SwiftStats' own `parameterCount`. The JSON spells `inout`.
//

/// The parameter kinds SwiftStats doesn't count itself (design §2.2).
/// They overlap: an escaping closure is a closure, and one parameter
/// can be defaulted and a closure.
public struct ParameterKinds: Codable, Hashable, Sendable {
    /// JSON names, `inout` spelled out.
    enum CodingKeys: String, CodingKey {
        case closure
        case defaulted
        case escapingClosure
        case inOut = "inout"
        case variadic
    }

    /// Parameters with a default value.
    public let defaulted: Int
    /// Variadic parameters.
    public let variadic: Int
    /// `inout` parameters (JSON `inout`).
    public let inOut: Int
    /// Parameters of function type, module typealiases expanded.
    public let closure: Int
    /// Closure parameters marked `@escaping`, or optional.
    public let escapingClosure: Int

    /// Creates the counts. Fields are documented on their properties.
    public init(defaulted: Int, variadic: Int, inOut: Int, closure: Int, escapingClosure: Int) {
        self.defaulted = defaulted
        self.variadic = variadic
        self.inOut = inOut
        self.closure = closure
        self.escapingClosure = escapingClosure
    }
}
