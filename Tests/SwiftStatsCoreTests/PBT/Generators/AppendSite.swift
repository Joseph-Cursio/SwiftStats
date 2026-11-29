//
//  AppendSite.swift
//  SwiftStatsCoreTests
//
//  One place in a real file where P4.11 appends a function (design §4.2):
//  the file's end, or the end of a type's or an extension's members,
//  before its closing brace; the offset the function's text goes at, the
//  index of the token it goes before, and where that is.
//

@testable import SwiftStatsCore

/// One place to append a function.
struct AppendSite: Hashable, Sendable {
    /// Where the function goes.
    enum Place: Hashable, Sendable, CaseIterable {
        /// At the end of the file.
        case fileEnd
        /// At the end of a type's or an extension's members.
        case members
    }

    /// Where the function goes.
    let place: Place
    /// The offset, in the file's stored bytes, the function's text goes at.
    let offset: Int
    /// The index, among the file's tokens, of the token it goes before: a
    /// closing brace, or the end of the file.
    let token: Int
    /// Where the offset is, as a record's range counts.
    let position: SourcePosition
}
