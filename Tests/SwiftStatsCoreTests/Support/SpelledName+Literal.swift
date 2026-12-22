//
//  SpelledName+Literal.swift
//  SwiftStatsCoreTests
//
//  A USR written in a test as text, and shown as text in what a test says.
//

@testable import SwiftStatsCore

extension SpelledName: ExpressibleByStringLiteral {
    /// The name the literal holds.
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

extension SpelledName: CustomStringConvertible {
    /// The name.
    public var description: String {
        text
    }
}
