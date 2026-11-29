//
//  RecordDeclaration.swift
//  SwiftStatsCoreTests
//
//  A declaration `RecordGen` can give a record: the text its key holds
//  after the enclosing path, and what the record says of it (name, kind,
//  parameter count, the `#if` condition its text names).
//

@testable import SwiftStatsCore

/// A declaration a generated record can have.
struct RecordDeclaration: Sendable, Hashable {
    /// The declaration as a key holds it, with any type path before it and
    /// any `#if` condition or sibling number after it.
    let text: String
    /// The declared name.
    let name: String
    /// The record's kind.
    let kind: FunctionKind
    /// How many parameters it takes.
    let parameterCount: Int
    /// The `#if` condition its text names; nil when none.
    let condition: String?
}
